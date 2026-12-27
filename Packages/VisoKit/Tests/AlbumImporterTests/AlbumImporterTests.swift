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
      _ = try await importer.importSample { _ in }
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
      let first = try await importer.importSample { _ in }
      let second = try await importer.importSample { _ in }
      #expect(first == second)
    }
    #expect(try await database.read { db in try Album.fetchCount(db) } == 1)
  }

  @Test func ownPagesKeepTheirOrder() async throws {
    let id = try await withDependencies {
      $0.pageScanner.findPrints = { _ in [] }
    } operation: {
      try await importer.importPages([Data(count: 1), Data(count: 2)]) { _ in }
    }
    let pages = try await database.read { db in
      try Page.where { $0.albumID.eq(id) }.order(by: \.position).fetchAll(db)
    }
    #expect(pages.map(\.imageName) == ["photo-1", "photo-2"])
    #expect(pages.map(\.title) == ["Page 1", "Page 2"])
  }

  @Test func everyPageIsReportedBeforeAndAfterTheSearch() async throws {
    let print = Quad(x: 0.1, y: 0.1, width: 0.2, height: 0.2)
    let reports = LockIsolated<[ImportProgress]>([])
    _ = try await withDependencies {
      $0.pageScanner.findPrints = { page in
        page.lastPathComponent == "photo-1" ? [print] : [print, print]
      }
    } operation: {
      try await importer.importPages([Data(count: 1), Data(count: 2)]) { report in
        reports.withValue { $0.append(report) }
      }
    }
    let first = ImportProgress.ScannedPage(imageName: "photo-1", aspectRatio: 1.5)
    let second = ImportProgress.ScannedPage(imageName: "photo-2", aspectRatio: 1.5)
    var (foundFirst, foundSecond) = (first, second)
    foundFirst.outlines = [print]
    foundSecond.outlines = [print, print]
    #expect(
      reports.value.map(\.pages) == [
        [], [first], [foundFirst], [foundFirst, second], [foundFirst, foundSecond],
      ])
    #expect(reports.value.map(\.photoCount) == [0, 0, 1, 1, 3])
    #expect(reports.value.allSatisfy { $0.pageCount == 2 })
  }

  @Test func twoTapsMakeOneSample() async throws {
    let bothAreScanning = LockIsolated(0)
    try await withDependencies {
      $0.pageScanner.findPrints = { _ in
        bothAreScanning.withValue { $0 += 1 }
        while bothAreScanning.value < 2 { await Task.yield() }
        return []
      }
    } operation: {
      async let first = importer.importSample { _ in }
      async let second = importer.importSample { _ in }
      let ids = try await (first, second)
      #expect(ids.0 == ids.1)
    }
    #expect(try await database.read { db in try Album.fetchCount(db) } == 1)
    #expect(try await database.read { db in try Page.fetchCount(db) } == 2)
  }

  @Test func memoriesSurviveADetectorThatFindsNothing() async throws {
    try await withDependencies {
      $0.pageScanner.findPrints = { _ in [] }
    } operation: {
      _ = try await importer.importSample { _ in }
    }
    let prints = try await database.read { db in try Print.fetchAll(db) }
    #expect(prints.map(\.title) == ["Bill"])
    let accounts = try await database.read { db in try Account.fetchAll(db) }
    #expect(Set(accounts.map(\.author)) == ["Anna", "George"])
  }

  @Test func failedImportNamesThePageAndLeavesNothingInTheDatabase() async throws {
    let error = await #expect(throws: AlbumImportError.self) {
      try await withDependencies {
        $0.pageScanner.findPrints = { page in
          if page.lastPathComponent == "photo-2" { throw ScanFailed() }
          return []
        }
      } operation: {
        try await importer.importPages([Data(count: 1), Data(count: 2)]) { _ in }
      }
    }
    #expect(error?.pageNumber == 2)
    #expect(error?.underlying is ScanFailed)
    #expect(try await database.read { db in try Album.fetchCount(db) } == 0)
    #expect(try await database.read { db in try Page.fetchCount(db) } == 0)
  }
}
