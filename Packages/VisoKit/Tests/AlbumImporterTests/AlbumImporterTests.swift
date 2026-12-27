import Dependencies
import DependenciesTestSupport
import Foundation
import PageScanner
import Persistence
import SQLiteData
import SampleAlbum
import Testing
import VisoCore

@testable import AlbumImporter

private struct ScanFailed: Error {}

@Suite(
  .dependencies {
    $0.date.now = Date(timeIntervalSince1970: 0)
    $0.defaultDatabase = try .inMemory()
    $0.photoStore.save = { StoredPhoto(name: "photo-\($0.count)", aspectRatio: 1.5) }
    $0.photoStore.url = { URL(filePath: "/photos/\($0)") }
    $0.uuid = .incrementing
  }
) struct AlbumImporterTests {
  @Dependency(\.defaultDatabase) private var database
  private let importer = AlbumImporter.liveValue

  @Test func sampleNotesGoToThePrintsThatCoverTheirPlaces() async throws {
    let bill = SampleAlbum.pages[0].notes[0]
    let aroundBill = Quad(
      x: bill.place.x - 0.05, y: bill.place.y - 0.05, width: 0.1, height: 0.1)
    let nowhere = Quad(x: 0.98, y: 0.98, width: 0.01, height: 0.01)

    try await withDependencies {
      $0.pageScanner.findPrints = { _ in [aroundBill, nowhere] }
    } operation: {
      _ = try await importer.importSample()
    }

    let album = try #require(try await database.read { db in try Album.fetchOne(db) })
    #expect(album.isSample)
    let pages = try await database.read { db in try Page.order(by: \.position).fetchAll(db) }
    #expect(pages.map(\.title) == SampleAlbum.pages.map(\.title))
    #expect(pages.allSatisfy { !$0.credit.isEmpty })
    let prints = try await database.read { db in
      try Print.where { $0.pageID.eq(pages[0].id) }.order(by: \.position).fetchAll(db)
    }
    #expect(prints.map(\.title) == ["Bill", ""])
    let accounts = try await database.read { db in
      try Account.where { $0.printID.eq(prints[0].id) }.order(by: \.createdAt).fetchAll(db)
    }
    #expect(accounts.map(\.author) == ["Anna", "George"])
    #expect(DateComparison(accounts.compactMap(\.date)).isConflict)
  }

  @Test func sampleIsCreatedOnce() async throws {
    try await withDependencies {
      $0.pageScanner.findPrints = { _ in [] }
    } operation: {
      let first = try await importer.importSample()
      let second = try await importer.importSample()
      #expect(first == second)
    }
    #expect(try await database.read { db in try Album.fetchCount(db) } == 1)
  }

  @Test func ownPagesKeepTheirOrder() async throws {
    let id = try await withDependencies {
      $0.pageScanner.findPrints = { _ in [] }
    } operation: {
      try await importer.importPages([Data(count: 1), Data(count: 2)])
    }
    let pages = try await database.read { db in
      try Page.where { $0.albumID.eq(id) }.order(by: \.position).fetchAll(db)
    }
    #expect(pages.map(\.imageName) == ["photo-1", "photo-2"])
    #expect(pages.map(\.title) == ["Page 1", "Page 2"])
  }

  @Test func failedImportLeavesNothingInTheDatabase() async throws {
    await #expect(throws: ScanFailed.self) {
      try await withDependencies {
        $0.pageScanner.findPrints = { page in
          if page.lastPathComponent == "photo-2" { throw ScanFailed() }
          return []
        }
      } operation: {
        try await importer.importPages([Data(count: 1), Data(count: 2)])
      }
    }
    #expect(try await database.read { db in try Album.fetchCount(db) } == 0)
    #expect(try await database.read { db in try Page.fetchCount(db) } == 0)
  }

  /// Every date in the sample can be read, and every place is on its page.
  @Test func sampleDataIsValid() {
    for note in SampleAlbum.pages.flatMap(\.notes) {
      #expect(Quad(x: 0, y: 0, width: 1, height: 1).contains(note.place))
      for account in note.accounts {
        #expect(account.date.map { HistoricalDate(edtf: $0) != nil } ?? true, "\(account)")
      }
    }
  }
}
