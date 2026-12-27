import Dependencies
import DependenciesMacros
import Foundation
import PageScanner
import Persistence
import SQLiteData
import SampleAlbum
import VisoCore

/// Turns page images into an album with its prints found.
@DependencyClient
package struct AlbumImporter: Sendable {
  /// Creates the sample album, or returns the one that is already there.
  package var importSample: @Sendable () async throws -> Album.ID
  /// Creates an album from page images, in order.
  package var importPages: @Sendable (_ images: [Data]) async throws -> Album.ID
}

extension AlbumImporter: DependencyKey {
  package static let liveValue = AlbumImporter(
    importSample: {
      @Dependency(\.defaultDatabase) var database
      let existing = try await database.read { db in
        try Album.where(\.isSample).fetchOne(db)
      }
      if let existing { return existing.id }
      return try await AlbumBuilder(title: SampleAlbum.title, isSample: true)
        .build(
          from: SampleAlbum.pages.map { page in
            .init(
              title: page.title, credit: page.credit, notes: page.notes,
              data: { try Data(contentsOf: page.image) })
          })
    },
    importPages: { images in
      try await AlbumBuilder(title: "Untitled album", isSample: false)
        .build(
          from: images.enumerated().map { index, data in
            .init(title: "Page \(index + 1)", credit: "", notes: [], data: { data })
          })
    }
  )
}

extension AlbumImporter: TestDependencyKey {
  package static let testValue = AlbumImporter()
}

extension DependencyValues {
  package var albumImporter: AlbumImporter {
    get { self[AlbumImporter.self] }
    set { self[AlbumImporter.self] = newValue }
  }
}

/// Which page stopped an import. Nothing was added to the library.
package struct AlbumImportError: LocalizedError {
  package let pageNumber: Int
  package let underlying: any Error

  package var errorDescription: String? {
    underlying as? PhotoStoreError == .notAnImage
      ? "Page \(pageNumber) isn't an image Viso can read. No pages were added."
      : "Page \(pageNumber) couldn't be added, so none were. \(underlying.localizedDescription)"
  }
}

/// Collects all rows first and writes them in one transaction, so a failed import leaves no album.
private struct AlbumBuilder {
  struct Source {
    let title: String
    let credit: String
    let notes: [SampleAlbum.Note]
    let data: () throws -> Data
  }

  let title: String
  let isSample: Bool

  @Dependency(\.date.now) private var now
  @Dependency(\.defaultDatabase) private var database
  @Dependency(\.pageScanner) private var scanner
  @Dependency(\.photoStore) private var photoStore
  @Dependency(\.uuid) private var uuid

  func build(from sources: [Source]) async throws -> Album.ID {
    let album = Album(id: uuid(), title: title, isSample: isSample, createdAt: now)
    var pages: [Page] = []
    var prints: [Print] = []
    var accounts: [Account] = []

    for (position, source) in sources.enumerated() {
      try Task.checkCancellation()
      let page: Page
      var outlines: [Quad]
      do {
        let photo = try await photoStore.save(source.data())
        page = Page(
          id: uuid(), albumID: album.id, position: position, title: source.title,
          credit: source.credit, imageName: photo.name, aspectRatio: photo.aspectRatio)
        outlines = try await scanner.findPrints(photoStore.url(photo.name))
      } catch is CancellationError {
        throw CancellationError()
      } catch {
        throw AlbumImportError(pageNumber: position + 1, underlying: error)
      }
      pages.append(page)
      outlines += source.notes.compactMap { note in
        outlines.contains { $0.contains(note.place) } ? nil : note.outline
      }

      for (index, outline) in outlines.enumerated() {
        let note = source.notes.first { outline.contains($0.place) }
        let print = Print(
          id: uuid(), pageID: page.id, position: index, title: note?.title ?? "",
          caption: note?.caption ?? "", outline: outline)
        prints.append(print)
        for account in note?.accounts ?? [] {
          accounts.append(
            Account(
              id: uuid(), printID: print.id, author: account.author, relation: account.relation,
              statement: account.statement,
              date: account.date.flatMap(HistoricalDate.init(edtf:)),
              // Accounts are shown in the order they were added.
              createdAt: now.addingTimeInterval(Double(accounts.count) / 1000)))
        }
      }
    }

    return try await database.write { [pages, prints, accounts] db in
      // Someone may have tapped twice while the first import was still looking for prints.
      if isSample, let existing = try Album.where(\.isSample).fetchOne(db) { return existing.id }
      try Album.insert { album }.execute(db)
      try Page.insert { pages }.execute(db)
      try Print.insert { prints }.execute(db)
      try Account.insert { accounts }.execute(db)
      return album.id
    }
  }
}
