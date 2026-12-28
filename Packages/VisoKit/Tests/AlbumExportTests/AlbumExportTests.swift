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
    let id = try await AlbumImporter.liveValue.importSample { _ in }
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
      let pageImage = try #require(page.image)
      let copy = try Data(contentsOf: folder.appending(path: pageImage))
      let original = try Data(contentsOf: sample.image)
      #expect(copy == original)
      let pageSize = try size(folder.appending(path: pageImage))
      for photo in page.photos {
        // Each outline in this test covers a tenth of the page in both directions.
        let photoSize = try size(folder.appending(path: photo.image))
        #expect(abs(photoSize.width - pageSize.width / 10) <= 2, "\(photo.title)")
        #expect(abs(photoSize.height - pageSize.height / 10) <= 2, "\(photo.title)")
      }
    }

    let html = try String(contentsOf: folder.appending(path: "index.html"), encoding: .utf8)
    #expect(html.contains("They disagree by at least 5 years"))
    #expect(html.contains("Summer 1908") && html.contains("He only fished the McCloud"))
    #expect(html.contains("src=\"photos/01%20Bill.jpg\""))
  }

  @Test func onlyAnExactDayBecomesTheDateOfAFile() async throws {
    let id = try await AlbumImporter.liveValue.importSample { _ in }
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
    #expect(description.contains("Anna, granddaughter (Summer 1908): Same hat"))
    #expect(description.contains("George, nephew (1914): He only"))
  }

  @Test func settledDateIsMarkedAndTheOthersStay() async throws {
    let id = try await AlbumImporter.liveValue.importSample { _ in }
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
    ("Bill", "Bill"), ("../../etc: passwd?", "etc passwd"), ("", "Album"), ("🙂", "Album"),
    ("Київ, 1914", "Київ 1914"),
  ])
  func archiveNameIsSafe(title: String, name: String) {
    #expect(AlbumExporter.fileName(title) == name)
  }

  @Test(arguments: [
    ("Bill", "Bill"), ("../../etc: passwd?", "etc passwd"), ("", nil), ("🙂", nil),
    ("Café in Žilina", "Cafe in Zilina"), ("Київ, 1914", nil),
  ])
  func namesInsideTheArchiveAreASCII(title: String, name: String?) {
    #expect(AlbumExporter.asciiName(title) == name)
  }

  /// The system's zip stores "й" as two characters, so a link to it would be a different name.
  @Test func linksMatchTheNamesInTheArchive() async throws {
    let id = try await AlbumImporter.liveValue.importSample { _ in }
    try await database.write { db in
      try Album.find(id).update { $0.title = "Альбом" }.execute(db)
      try Print.where { $0.title.eq("Bill") }.update { $0.title = "Київський міст" }.execute(db)
    }
    let file = try await AlbumExporter.write(id, in: directory)
    #expect(file.url.lastPathComponent == "Альбом.zip")
    let archive = try Data(contentsOf: file.url)
    let folder = try unzip(file.url, folder: "Album")
    let html = try String(contentsOf: folder.appending(path: "index.html"), encoding: .utf8)
    let links = html.matches(of: /src="([^"]+)"/).map { String($0.1) }
    #expect(links.count == 11)
    for link in links {
      let name = "Album/" + (try #require(link.removingPercentEncoding))
      #expect(archive.range(of: Data(name.utf8)) != nil, "\(name)")
    }
    #expect(html.contains("Київський міст"))
  }

  @Test func exportsDontTouchEachOther() async throws {
    let id = try await AlbumImporter.liveValue.importSample { _ in }
    let first = try await AlbumExporter.write(id, in: directory)
    let second = try await AlbumExporter.write(id, in: directory)
    #expect(first.url != second.url)
    #expect(FileManager.default.fileExists(atPath: first.url.path))
    // An export that fails halfway takes its files along.
    let straightened = LockIsolated(0)
    await withDependencies {
      $0.pageScanner.straighten = { image, outline, size in
        straightened.withValue { $0 += 1 }
        if straightened.value == 3 { throw CancellationError() }
        return try await PageScanner.liveValue.straighten(image, outline, size)
      }
    } operation: {
      await #expect(throws: CancellationError.self) {
        try await AlbumExporter.write(id, in: directory)
      }
    }
    #expect(straightened.value == 3)
    #expect(try exports().count == 2)
    // Much later the old archives go.
    try await withDependencies {
      $0.date.now = Date.now.addingTimeInterval(7200)
    } operation: {
      let third = try await AlbumExporter.write(id, in: directory)
      #expect(FileManager.default.fileExists(atPath: third.url.path))
    }
    #expect(try exports().count == 1)
  }

  @Test func smallExportLeavesOutThePagesButNotTheirSource() async throws {
    let id = try await AlbumImporter.liveValue.importSample { _ in }
    var options = ExportOptions()
    options.photoSize = .small
    options.includesPages = false
    let sizes = LockIsolated<Set<Int>>([])
    let file = try await withDependencies {
      $0.pageScanner.straighten = { image, outline, size in
        sizes.withValue { _ = $0.insert(size) }
        return try await PageScanner.liveValue.straighten(image, outline, size)
      }
    } operation: {
      try await AlbumExporter.write(id, options: options, in: directory)
    }
    #expect(sizes.value == [2000])
    #expect(file.pageCount == 0)
    #expect(file.photoCount == 9)
    let folder = try unzip(file.url)
    #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "pages").path))
    let album = try JSONDecoder().decode(
      ExportedAlbum.self, from: Data(contentsOf: folder.appending(path: "album.json")))
    #expect(album.pages.map(\.image) == [nil, nil])
    #expect(album.pages.map(\.credit) == SampleAlbum.pages.map(\.credit))
    let html = try String(contentsOf: folder.appending(path: "index.html"), encoding: .utf8)
    #expect(html.contains("Glenn Loring Allen"))
    #expect(!html.contains("src=\"pages/"))
  }

  @Test func everyPhotoIsReportedBeforeItIsCutOut() async throws {
    let id = try await AlbumImporter.liveValue.importSample { _ in }
    let reports = LockIsolated<[ExportProgress]>([])
    let isReportedFirst = LockIsolated<[Bool]>([])
    _ = try await withDependencies {
      $0.pageScanner.straighten = { page, outline, size in
        let cutOut = isReportedFirst.withValue { $0.count }
        isReportedFirst.withValue { $0.append(reports.value.last?.finishedPhotos == cutOut) }
        return try await PageScanner.liveValue.straighten(page, outline, size)
      }
    } operation: {
      try await AlbumExporter.write(id, in: directory) { report in
        reports.withValue { $0.append(report) }
      }
    }
    #expect(isReportedFirst.value == Array(repeating: true, count: 9))
    let pages = try await database.read { db in try Page.order(by: \.position).fetchAll(db) }
    let prints = try await database.read { db in try Print.order(by: \.position).fetchAll(db) }
    let inOrder = pages.flatMap { page in prints.filter { $0.pageID == page.id } }
    #expect(reports.value.map(\.photo) == inOrder.map(\.id) + [nil])
    #expect(reports.value.map(\.finishedPhotos) == Array(0...9))
    #expect(reports.value.allSatisfy { $0.photoCount == 9 && $0.fraction < 1 })
  }

  @Test func cancelledExportStopsAtTheNextPhotoAndLeavesNothing() async throws {
    let id = try await AlbumImporter.liveValue.importSample { _ in }
    let reports = LockIsolated(0)
    let export = Task {
      try await AlbumExporter.write(id, in: directory) { _ in
        reports.withValue { $0 += 1 }
        withUnsafeCurrentTask { $0?.cancel() }
      }
    }
    await #expect(throws: CancellationError.self) { try await export.value }
    #expect(reports.value == 1)
    #expect(try exports().isEmpty)
  }

  @Test func archivesGoWithTheirAlbum() async throws {
    let deleted = try await AlbumImporter.liveValue.importSample { _ in }
    let kept = UUID()
    try await database.write { db in
      try Album.insert { Album(id: kept, title: "Kept", createdAt: .distantPast) }.execute(db)
    }
    _ = try await AlbumExporter.write(deleted, in: directory)
    let other = try await AlbumExporter.write(kept, in: directory)
    try AlbumExporter.removeAllArchives(in: AlbumExporter.folder(of: deleted, in: directory))
    #expect(try exports().count == 1)
    #expect(FileManager.default.fileExists(atPath: other.url.path))
    try AlbumExporter.removeAllArchives(in: directory)
    #expect(!FileManager.default.fileExists(atPath: directory.path))
    // The next start finds nothing to remove.
    try AlbumExporter.removeAllArchives(in: directory)
  }

  /// One photo with every field filled, two exact days that disagree and characters that mean
  /// something in HTML.
  @Test func nothingIsLostOnTheWay() async throws {
    let (page, print, accounts) = disputedPhoto
    let photo = PhotoToExport(page: page, print: print, accounts: accounts, image: "photos/01.jpg")

    let json = ExportedAlbum(
      album: Album(id: page.albumID, title: "Album", createdAt: .distantPast),
      pages: [(page, "pages/1.jpg", [photo])])
    let expected = ExportedAlbum(
      title: "Album", note: "",
      pages: [
        .init(
          title: "Page <1>", credit: "Archive & \"Co\"", image: "pages/1.jpg",
          photos: [
            .init(
              title: "Tom <&\">", caption: "Tom <&\"> '08", image: "photos/01.jpg",
              outline: print.outline,
              accounts: [
                .init(
                  author: "Ann <&\">", relation: "aunt <&\">", statement: "First\nsecond <&\">",
                  date: "1908-07-05", isSettled: false),
                .init(
                  author: "Bob", relation: "nephew", statement: "Later", date: "1914-02-03",
                  isSettled: false),
              ])
          ])
      ])
    #expect(json == expected)

    let html = AlbumWebPage(
      title: "Album", note: "", photos: [photo], pages: [(page, "pages/1.jpg")]
    )
    .html
    let special = "&lt;&amp;&quot;&gt;"
    for text in [
      "Tom \(special)</h2>", "Written in the album: Tom \(special) '08",
      "Ann \(special), aunt \(special)",
      "First\nsecond \(special)", "5 July 1908", "Bob, nephew", "Later", "3 February 1914",
      "Page &lt;1&gt;<br>Archive &amp; &quot;Co&quot;",
    ] {
      #expect(html.contains(text), "\(text)")
    }
    #expect(!html.contains("<&") && !html.contains("(settled)"))

    let file = PhotoFile(photo)
    #expect(file.title == "Tom <&\">")
    #expect(file.exactDay == nil, "two days, and nobody agreed on one")
    for text in [
      "Tom <&\"> '08", "Ann <&\">, aunt <&\"> (5 July 1908): First\nsecond", "Bob, nephew",
    ] {
      #expect(file.description.contains(text), "\(text)")
    }
  }

  @Test func settledDayGoesIntoTheFile() {
    let (page, original, accounts) = disputedPhoto
    var print = original
    print.settledAccountID = accounts[1].id
    let photo = PhotoToExport(page: page, print: print, accounts: accounts, image: "photos/01.jpg")
    #expect(PhotoFile(photo).exactDay == CalendarDay(year: 1914, month: 2, day: 3))
    let html = AlbumWebPage(title: "Album", note: "", photos: [photo], pages: []).html
    #expect(html.contains("3 February 1914 (settled)"))
    #expect(!html.contains("5 July 1908 (settled)"))
  }

  private var disputedPhoto: (Page, Print, [Account]) {
    let page = Page(
      id: UUID(1), albumID: UUID(2), title: "Page <1>", credit: "Archive & \"Co\"",
      imageName: "page",
      aspectRatio: 1)
    let print = Print(
      id: UUID(3), pageID: page.id, title: "Tom <&\">", caption: "Tom <&\"> '08",
      outline: Quad(x: 0.1, y: 0.2, width: 0.3, height: 0.4))
    return (
      page, print,
      [
        Account(
          id: UUID(4), printID: print.id, author: "Ann <&\">", relation: "aunt <&\">",
          statement: "First\nsecond <&\">", date: HistoricalDate(edtf: "1908-07-05"),
          createdAt: .distantPast),
        Account(
          id: UUID(5), printID: print.id, author: "Bob", relation: "nephew", statement: "Later",
          date: HistoricalDate(edtf: "1914-02-03"), createdAt: .distantPast),
      ]
    )
  }

  private func exports() throws -> [URL] {
    let files = FileManager.default
    return try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
      .flatMap { try files.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) }
  }

  private func size(_ image: URL) throws -> (width: Int, height: Int) {
    let source = try #require(CGImageSourceCreateWithURL(image as CFURL, nil))
    let picture = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    return (picture.width, picture.height)
  }

  private func unzip(_ archive: URL, folder name: String? = nil) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let ditto = Process()
    ditto.executableURL = URL(filePath: "/usr/bin/ditto")
    ditto.arguments = ["-x", "-k", archive.path, folder.path]
    try ditto.run()
    ditto.waitUntilExit()
    #expect(ditto.terminationStatus == 0)
    return folder.appending(
      path: name ?? archive.deletingPathExtension().lastPathComponent)
  }

  private func iptc(_ photo: URL) throws -> [CFString: Any] {
    let source = try #require(CGImageSourceCreateWithURL(photo as CFURL, nil))
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    return try #require(properties?[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
  }
}
