import Dependencies
import DependenciesMacros
import Foundation
import ImageIO
import PageScanner
import Persistence
import SQLiteData
import Timeline
import UniformTypeIdentifiers

/// Writes an album as a zip that needs no app to read: a web page, the photos, the original pages
/// and a JSON file with every account.
@DependencyClient
package struct AlbumExporter: Sendable {
  package var export: @Sendable (Album.ID) async throws -> ExportedFile
}

package struct ExportedFile: Hashable, Sendable {
  package let url: URL
  package let pageCount: Int
  package let photoCount: Int
  package let accountCount: Int
  package let byteCount: Int

  package init(url: URL, pageCount: Int, photoCount: Int, accountCount: Int, byteCount: Int) {
    self.url = url
    self.pageCount = pageCount
    self.photoCount = photoCount
    self.accountCount = accountCount
    self.byteCount = byteCount
  }
}

package enum AlbumExportError: Error {
  case albumNotFound
  case photoNotWritten
}

extension AlbumExporter: DependencyKey {
  package static let liveValue = AlbumExporter(
    export: { id in
      try await write(id, in: .temporaryDirectory.appending(path: "Export"))
    })

  /// Replaces whatever an earlier export left in `directory`.
  static func write(_ id: Album.ID, in directory: URL) async throws -> ExportedFile {
    @Dependency(\.defaultDatabase) var database
    let rows = try await database.read { db in try AlbumRows(id, in: db) }

    let files = FileManager.default
    if files.fileExists(atPath: directory.path) { try files.removeItem(at: directory) }
    let folder = directory.appending(path: fileName(rows.album.title, fallback: "Album"))
    try files.createDirectory(
      at: folder.appending(path: "pages"), withIntermediateDirectories: true)
    try files.createDirectory(
      at: folder.appending(path: "photos"), withIntermediateDirectories: true)
    try await writeContents(rows, to: folder)
    let archive = folder.appendingPathExtension("zip")
    try zip(folder, to: archive)
    try files.removeItem(at: folder)
    return ExportedFile(
      url: archive, pageCount: rows.pages.count, photoCount: rows.prints.count,
      accountCount: rows.accounts.values.map(\.count).reduce(0, +),
      byteCount: try archive.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
  }

  private static func writeContents(_ rows: AlbumRows, to folder: URL) async throws {
    @Dependency(\.pageScanner) var scanner
    @Dependency(\.photoStore) var photoStore

    var pages: [(page: Page, image: String, photos: [PhotoToExport])] = []
    var number = 0
    for (index, page) in rows.pages.enumerated() {
      let original = photoStore.url(page.imageName)
      let image = "pages/\(index + 1).\(try fileExtension(of: original))"
      // The page goes along exactly as it was imported.
      try FileManager.default.copyItem(at: original, to: folder.appending(path: image))

      var photos: [PhotoToExport] = []
      for print in rows.prints where print.pageID == page.id {
        try Task.checkCancellation()
        number += 1
        let name = fileName(print.title, fallback: "Untitled")
        let photo = PhotoToExport(
          page: page, print: print, accounts: rows.accounts[print.id] ?? [],
          image: "photos/\(String(format: "%02d", number)) \(name).jpg")
        photos.append(photo)
        let cutOut = try await scanner.straighten(original, print.outline, 6000)
        try PhotoFile(photo).write(cutOut, to: folder.appending(path: photo.image))
      }
      pages.append((page, image, photos))
    }

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let album = ExportedAlbum(album: rows.album, pages: pages)
    try encoder.encode(album).write(to: folder.appending(path: "album.json"))
    let html = AlbumWebPage(
      title: album.title, note: album.note, photos: pages.flatMap(\.photos),
      pages: pages.map { ($0.page, $0.image) }
    ).html
    try Data(html.utf8).write(to: folder.appending(path: "index.html"))
  }

  private static func fileExtension(of image: URL) throws -> String {
    guard
      let source = CGImageSourceCreateWithURL(image as CFURL, nil),
      let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
      let fileExtension = type.preferredFilenameExtension
    else { throw PhotoStoreError.notAnImage }
    return fileExtension
  }

  /// The system makes the zip when it prepares a folder for upload.
  private static func zip(_ folder: URL, to archive: URL) throws {
    var coordinationError: NSError?
    var copy: Result<Void, any Error> = .failure(AlbumExportError.photoNotWritten)
    NSFileCoordinator().coordinate(
      readingItemAt: folder, options: .forUploading, error: &coordinationError
    ) { temporary in
      copy = Result { try FileManager.default.copyItem(at: temporary, to: archive) }
    }
    if let coordinationError { throw coordinationError }
    try copy.get()
  }

  /// A title that is safe as a file name on every system the archive may be opened on.
  static func fileName(_ title: String, fallback: String) -> String {
    let words = title.components(
      separatedBy: CharacterSet.alphanumerics.union(.nonBaseCharacters).inverted)
    let name = words.filter { !$0.isEmpty }.joined(separator: " ").prefix(60)
    return name.isEmpty ? fallback : name.trimmingCharacters(in: .whitespaces)
  }
}

/// An album read in one transaction, so its parts always match.
private struct AlbumRows {
  let album: Album
  let pages: [Page]
  let prints: [Print]
  let accounts: [Print.ID: [Account]]

  init(_ id: Album.ID, in db: Database) throws {
    guard let album = try Album.find(id).fetchOne(db) else { throw AlbumExportError.albumNotFound }
    let pages = try Page.where { $0.albumID.eq(id) }.order(by: \.position).fetchAll(db)
    let prints = try Print.where { $0.pageID.in(pages.map(\.id)) }.order(by: \.position)
      .fetchAll(db)
    let accounts = try Account.where { $0.printID.in(prints.map(\.id)) }.order(by: \.createdAt)
      .fetchAll(db)
    self.album = album
    self.pages = pages
    self.prints = prints
    self.accounts = Dictionary(grouping: accounts, by: \.printID)
  }
}

extension AlbumExporter: TestDependencyKey {
  package static let testValue = AlbumExporter()
}

extension DependencyValues {
  package var albumExporter: AlbumExporter {
    get { self[AlbumExporter.self] }
    set { self[AlbumExporter.self] = newValue }
  }
}
