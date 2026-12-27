import AlbumImporter
import Dependencies
import DependenciesTestSupport
import Foundation
import ImageIO
import PageScanner
import Persistence
import SQLiteData
import SampleAlbum
import Testing
import VisoCore

@testable import AlbumExport

/// Exports the real sample album to disk and reads the archive back.
@Suite(
  .dependencies {
    $0.date.now = Date(timeIntervalSince1970: 0)
    $0.defaultDatabase = try .inMemory()
    $0.photoStore = .files(in: .temporaryDirectory.appending(path: UUID().uuidString))
    $0.uuid = .incrementing
    $0.pageScanner = .liveValue
    // One print around every note, so the test doesn't depend on Apple's detector.
    let pages = LockIsolated(SampleAlbum.pages)
    $0.pageScanner.findPrints = { _ in
      pages.withValue { $0.removeFirst() }.notes.map { note in
        Quad(x: note.place.x - 0.05, y: note.place.y - 0.05, width: 0.1, height: 0.1)
      }
    }
  }
) struct AlbumExportTests {
  @Dependency(\.defaultDatabase) private var database
  @Dependency(\.photoStore) private var photoStore
  private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

  @Test func archiveHoldsEveryAccountAndTheOriginalPages() async throws {
    let id = try await AlbumImporter.liveValue.importSample()
    let file = try await AlbumExporter.write(id, in: directory)
    #expect(file.url.lastPathComponent == "Sample album.zip")
    #expect(file.pageCount == 2)
    #expect(file.photoCount == 9)
    #expect(file.accountCount == 10)
    let folder = try unzip(file.url)

    let album = try JSONDecoder().decode(
      ExportedAlbum.self, from: Data(contentsOf: folder.appending(path: "album.json")))
    #expect(album.note == SampleAlbum.note)
    let bill = try #require(album.pages.first?.photos.first)
    #expect(bill.title == "Bill")
    #expect(bill.accounts.map(\.author) == ["Anna", "George"])
    #expect(bill.accounts.map(\.date) == ["1908-22", "1914"])
    #expect(bill.accounts.allSatisfy { !$0.isSettled })
    #expect(album.pages.flatMap(\.photos).flatMap(\.accounts).count == 10)

    for (page, sample) in zip(album.pages, SampleAlbum.pages) {
      let copy = try Data(contentsOf: folder.appending(path: page.image))
      let original = try Data(contentsOf: sample.image)
      #expect(copy == original)
      for photo in page.photos {
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: photo.image).path))
      }
    }

    let html = try String(contentsOf: folder.appending(path: "index.html"), encoding: .utf8)
    #expect(html.contains("They disagree by at least 5 years"))
    #expect(html.contains("Summer 1908") && html.contains("He only fished the McCloud"))
    #expect(html.contains("src=\"photos/01%20Bill.jpg\""))
  }

  @Test func onlyAnExactDayBecomesTheDateOfAFile() async throws {
    let id = try await AlbumImporter.liveValue.importSample()
    let folder = try unzip(try await AlbumExporter.write(id, in: directory).url)
    let photos = try FileManager.default.contentsOfDirectory(
      at: folder.appending(path: "photos"), includingPropertiesForKeys: nil)
    #expect(photos.count == 9)
    for photo in photos {
      let iptc = try iptc(photo)
      let isSermon = photo.lastPathComponent.contains("sermon")
      let date = iptc[kCGImagePropertyIPTCDateCreated] as? String
      let expected: String? = isSermon ? "19080705" : nil
      #expect(date == expected, "\(photo.lastPathComponent)")
    }
    let bill = try #require(photos.first { $0.lastPathComponent == "01 Bill.jpg" })
    let description = try #require(
      try iptc(bill)[kCGImagePropertyIPTCCaptionAbstract] as? String)
    #expect(description.contains("Anna (Summer 1908)"))
    #expect(description.contains("George (1914)"))
  }

  @Test func settledDateIsMarkedAndTheOthersStay() async throws {
    let id = try await AlbumImporter.liveValue.importSample()
    try await database.write { db in
      let george = try #require(try Account.where { $0.author.eq("George") }.fetchOne(db))
      try Print.find(george.printID).update { $0.settledAccountID = #bind(george.id) }.execute(db)
    }
    let folder = try unzip(try await AlbumExporter.write(id, in: directory).url)
    let album = try JSONDecoder().decode(
      ExportedAlbum.self, from: Data(contentsOf: folder.appending(path: "album.json")))
    let bill = try #require(album.pages.first?.photos.first)
    #expect(bill.accounts.map(\.isSettled) == [false, true])
    #expect(bill.accounts.map(\.author) == ["Anna", "George"])
  }

  @Test func typedTextStaysText() throws {
    let page = Page(id: UUID(1), albumID: UUID(2), imageName: "page", aspectRatio: 1)
    let print = Print(
      id: UUID(3), pageID: page.id, title: "<b>Tom & \"Ann\"</b>",
      outline: Quad(x: 0, y: 0, width: 1, height: 1))
    let account = Account(
      id: UUID(4), printID: print.id, author: "A", statement: "<script>alert(1)</script>",
      createdAt: .distantPast)
    let html = AlbumWebPage(
      title: "Album", note: "",
      photos: [PhotoToExport(page: page, print: print, accounts: [account], image: "photos/1.jpg")],
      pages: [(page, "pages/1.jpg")]
    ).html
    #expect(!html.contains("<script") && !html.contains("<b>"))
    #expect(html.contains("&lt;b&gt;Tom &amp; &quot;Ann&quot;&lt;/b&gt;"))
  }

  @Test func overlappingDatesHaveTheirOwnRows() throws {
    let page = Page(id: UUID(1), albumID: UUID(2), imageName: "page", aspectRatio: 1)
    let print = Print(
      id: UUID(3), pageID: page.id, outline: Quad(x: 0, y: 0, width: 1, height: 1))
    let accounts = ["1908", "1908-22?"].enumerated().map { index, date in
      Account(
        id: UUID(4 + index), printID: print.id, author: "A", date: HistoricalDate(edtf: date),
        createdAt: .distantPast)
    }
    let html = AlbumWebPage(
      title: "Album", note: "",
      photos: [PhotoToExport(page: page, print: print, accounts: accounts, image: "photos/1.jpg")],
      pages: []
    ).html
    #expect(html.contains("top:0.35rem") && html.contains("top:1.00rem"))
    #expect(html.contains("class=\"a1 unsure\""))
  }

  @Test(arguments: [
    ("Bill", "Bill"), ("../../etc: passwd?", "etc passwd"), ("", "Untitled"), ("🙂", "Untitled"),
    ("Київ, 1914", "Київ 1914"),
  ])
  func fileNamesAreSafe(title: String, name: String) {
    #expect(AlbumExporter.fileName(title, fallback: "Untitled") == name)
  }

  private func unzip(_ archive: URL) throws -> URL {
    let folder = directory.appending(path: "Unzipped")
    let ditto = Process()
    ditto.executableURL = URL(filePath: "/usr/bin/ditto")
    ditto.arguments = ["-x", "-k", archive.path, folder.path]
    try ditto.run()
    ditto.waitUntilExit()
    #expect(ditto.terminationStatus == 0)
    return folder.appending(path: archive.deletingPathExtension().lastPathComponent)
  }

  private func iptc(_ photo: URL) throws -> [CFString: Any] {
    let source = try #require(CGImageSourceCreateWithURL(photo as CFURL, nil))
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    return try #require(properties?[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
  }
}
