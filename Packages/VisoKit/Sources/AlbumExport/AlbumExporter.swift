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
  package var export:
    @Sendable (
      _ id: Album.ID, _ options: ExportOptions,
      _ report: @escaping @Sendable (ExportProgress) async -> Void
    ) async throws -> ExportedFile
  /// Removes the archives of a deleted album.
  package var removeArchives: @Sendable (Album.ID) async throws -> Void

  /// Removes every archive. Meant for the start of the app, when nothing is being shared.
  package static func removeAllArchives(in directory: URL = defaultDirectory) throws {
    guard FileManager.default.fileExists(atPath: directory.path) else { return }
    try FileManager.default.removeItem(at: directory)
  }

  package static let defaultDirectory = URL.temporaryDirectory.appending(path: "Export")
}

package struct ExportOptions: Hashable, Sendable {
  /// The longest side of a cut-out photo, in pixels. A photo is never enlarged.
  package enum PhotoSize: Int, CaseIterable, Sendable {
    case full = 6000
    case small = 2000
  }

  package var photoSize = PhotoSize.full
  package var includesPages = true

  package init() {}
}

/// How far an export has come.
package struct ExportProgress: Hashable, Sendable {
  /// The photo being cut out, or `nil` while the archive is packed.
  package let photo: Print.ID?
  package let finishedPhotos: Int
  package let photoCount: Int

  package init(photo: Print.ID?, finishedPhotos: Int, photoCount: Int) {
    self.photo = photo
    self.finishedPhotos = finishedPhotos
    self.photoCount = photoCount
  }

  /// Packing counts as one more photo, so the bar isn't full before the file exists.
  package var fraction: Double { Double(finishedPhotos) / Double(photoCount + 1) }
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

package enum AlbumExportError: LocalizedError {
  case albumNotFound
  case archiveNotWritten
  case photoNotWritten

  package var errorDescription: String? {
    switch self {
    case .albumNotFound: "The album has been deleted."
    case .archiveNotWritten: "The zip file couldn't be written."
    case .photoNotWritten: "One of the photos couldn't be written."
    }
  }
}

extension AlbumExporter: DependencyKey {
  package static let liveValue = AlbumExporter(
    export: { id, options, report in
      try await write(id, options: options, in: defaultDirectory, report: report)
    },
    removeArchives: { id in try removeAllArchives(in: folder(of: id, in: defaultDirectory)) })

  static func folder(of album: Album.ID, in directory: URL) -> URL {
    directory.appending(path: album.uuidString)
  }

  /// Every export has a folder of its own, because a cancelled one can still be zipping when the
  /// next one starts, and another window may be sharing an earlier archive.
  static func write(
    _ id: Album.ID, options: ExportOptions = ExportOptions(), in directory: URL,
    report: @Sendable (ExportProgress) async -> Void = { _ in }
  ) async throws -> ExportedFile {
    try removeOldExports(in: directory)
    @Dependency(\.uuid) var uuid
    let ownFolder = folder(of: id, in: directory).appending(path: uuid().uuidString)
    do {
      return try await writeArchive(id, options: options, in: ownFolder, report: report)
    } catch {
      if FileManager.default.fileExists(atPath: ownFolder.path) {
        try FileManager.default.removeItem(at: ownFolder)
      }
      throw error
    }
  }

  /// An archive holds a family's memories, so it doesn't pile up. The rest goes when the album is
  /// deleted or the app starts.
  private static func removeOldExports(in directory: URL) throws {
    @Dependency(\.date.now) var now
    let files = FileManager.default
    guard files.fileExists(atPath: directory.path) else { return }
    for album in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
      for export in try files.contentsOfDirectory(
        at: album, includingPropertiesForKeys: [.creationDateKey])
      {
        let created = try export.resourceValues(forKeys: [.creationDateKey]).creationDate
        if let created, now.timeIntervalSince(created) > 3600 { try files.removeItem(at: export) }
      }
    }
  }

  private static func writeArchive(
    _ id: Album.ID, options: ExportOptions, in directory: URL,
    report: @Sendable (ExportProgress) async -> Void
  ) async throws -> ExportedFile {
    @Dependency(\.defaultDatabase) var database
    let rows = try await database.read { db in try AlbumRows(id, in: db) }

    let files = FileManager.default
    let folder = directory.appending(path: asciiName(rows.album.title) ?? "Album")
    if options.includesPages {
      try files.createDirectory(
        at: folder.appending(path: "pages"), withIntermediateDirectories: true)
    }
    try files.createDirectory(
      at: folder.appending(path: "photos"), withIntermediateDirectories: true)
    try await writeContents(rows, options: options, to: folder, report: report)
    await report(
      ExportProgress(
        photo: nil, finishedPhotos: rows.prints.count, photoCount: rows.prints.count))
    let archive = directory.appending(path: "\(fileName(rows.album.title)).zip")
    try Task.checkCancellation()
    try zip(folder, to: archive)
    try Task.checkCancellation()
    try files.removeItem(at: folder)
    return ExportedFile(
      url: archive, pageCount: options.includesPages ? rows.pages.count : 0,
      photoCount: rows.prints.count,
      accountCount: rows.accounts.values.map(\.count).reduce(0, +),
      byteCount: try archive.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
  }

  private static func writeContents(
    _ rows: AlbumRows, options: ExportOptions, to folder: URL,
    report: @Sendable (ExportProgress) async -> Void
  ) async throws {
    @Dependency(\.pageScanner) var scanner
    @Dependency(\.photoStore) var photoStore

    var pages: [(page: Page, image: String?, photos: [PhotoToExport])] = []
    var number = 0
    for (index, page) in rows.pages.enumerated() {
      let original = photoStore.url(page.imageName)
      var image: String?
      if options.includesPages {
        // The page goes along exactly as it was imported.
        let name = "pages/\(index + 1).\(try fileExtension(of: original))"
        try FileManager.default.copyItem(at: original, to: folder.appending(path: name))
        image = name
      }

      var photos: [PhotoToExport] = []
      for print in rows.prints where print.pageID == page.id {
        try Task.checkCancellation()
        await report(
          ExportProgress(photo: print.id, finishedPhotos: number, photoCount: rows.prints.count))
        number += 1
        let name = [String(format: "%02d", number), asciiName(print.title)].compactMap(\.self)
          .joined(separator: " ")
        let photo = PhotoToExport(
          page: page, print: print, accounts: rows.accounts[print.id] ?? [],
          image: "photos/\(name).jpg")
        photos.append(photo)
        let cutOut = try await scanner.straighten(
          original, print.outline, options.photoSize.rawValue)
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
    var copy: Result<Void, any Error> = .failure(AlbumExportError.archiveNotWritten)
    NSFileCoordinator().coordinate(
      readingItemAt: folder, options: .forUploading, error: &coordinationError
    ) { temporary in
      copy = Result { try FileManager.default.copyItem(at: temporary, to: archive) }
    }
    if let coordinationError { throw coordinationError }
    try copy.get()
  }

  /// The name of the archive itself, in any script.
  static func fileName(_ title: String) -> String {
    let name = words(title).joined(separator: " ").prefix(60)
    return name.isEmpty ? "Album" : String(name)
  }

  /// The title for a file inside the archive, or `nil` if it needs more than ASCII. The system's zip
  /// doesn't say how names are encoded and splits letters such as "й" in two, so a link from the web
  /// page would break outside Apple's systems. The full title is in the page, the JSON file and the
  /// photo's metadata.
  static func asciiName(_ title: String) -> String? {
    let words = words(title.folding(options: .diacriticInsensitive, locale: nil))
    guard !words.isEmpty, words.allSatisfy({ $0.allSatisfy(\.isASCII) }) else { return nil }
    return String(words.joined(separator: " ").prefix(60)).trimmingCharacters(in: .whitespaces)
  }

  private static func words(_ title: String) -> [String] {
    title.components(separatedBy: CharacterSet.alphanumerics.union(.nonBaseCharacters).inverted)
      .filter { !$0.isEmpty }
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
