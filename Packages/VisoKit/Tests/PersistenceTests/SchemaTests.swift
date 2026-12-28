import Foundation
import SQLiteData
import Testing
import VisoCore

@testable import Persistence

@Suite struct SchemaTests {
  private let database: DatabaseQueue
  private let album = Album(id: UUID(1), title: "Album", createdAt: Date(timeIntervalSince1970: 0))
  private let page = Page(id: UUID(2), albumID: UUID(1), imageName: "page", aspectRatio: 1.5)
  private let photo = Print(
    id: UUID(3), pageID: UUID(2), title: "Bill",
    outline: Quad(x: 0.1, y: 0.2, width: 0.3, height: 0.4))
  private let anna: Account
  private let george: Account

  init() throws {
    database = try .inMemory()
    func account(_ id: Int, _ author: String, _ edtf: String?) -> Account {
      Account(
        id: UUID(id), printID: UUID(3), author: author,
        date: edtf.flatMap(HistoricalDate.init(edtf:)), createdAt: Date(timeIntervalSince1970: 0))
    }
    anna = account(4, "Anna", "1908-22")
    george = account(5, "George", "1914~")
    try database.write { [album, page, photo, anna, george] db in
      try Album.insert { album }.execute(db)
      try Page.insert { page }.execute(db)
      try Print.insert { photo }.execute(db)
      try Account.insert {
        anna
        george
      }.execute(db)
    }
  }

  @Test func rowsComeBackUnchanged() throws {
    try database.read { db throws in
      #expect(try Album.fetchAll(db) == [album])
      #expect(try Page.fetchAll(db) == [page])
      #expect(try Print.fetchAll(db) == [photo])
      #expect(try Account.order(by: \.author).fetchAll(db) == [anna, george])
    }
  }

  @Test func datesAreReadableTextInTheDatabase() throws {
    let texts = try database.read { db in
      try String.fetchAll(db, sql: #"SELECT "date" FROM "accounts" ORDER BY "author""#)
    }
    #expect(texts == ["1908-22", "1914~"])
  }

  @Test func damagedDateIsAnErrorNotAGuess() throws {
    try database.write { db in
      try db.execute(sql: #"UPDATE "accounts" SET "date" = '1984-13'"#)
    }
    #expect(throws: (any Error).self) {
      try database.read { db in try Account.fetchAll(db) }
    }
  }

  @Test func removingAnAlbumRemovesEverythingInIt() throws {
    try database.write { db in
      try Print.find(photo.id).update { $0.settledAccountID = #bind(anna.id) }.execute(db)
      try Album.find(album.id).delete().execute(db)
    }
    try database.read { db throws in
      #expect(try Page.fetchCount(db) == 0)
      #expect(try Print.fetchCount(db) == 0)
      #expect(try Account.fetchCount(db) == 0)
    }
  }

  @Test func removingTheSettledAccountUnsettlesThePhoto() throws {
    try database.write { db in
      try Print.find(photo.id).update { $0.settledAccountID = #bind(anna.id) }.execute(db)
      try Account.find(anna.id).delete().execute(db)
    }
    try database.read { db throws in
      #expect(try Print.fetchOne(db)?.settledAccountID == nil)
      #expect(try Account.fetchAll(db) == [george])
    }
  }

  @Test func appDatabaseIsReadyToUse() throws {
    let database = try appDatabase()
    try database.write { [album] db in try Album.insert { album }.execute(db) }
    #expect(throws: (any Error).self, "A page needs an album that exists") {
      try database.write { db in
        try Page.insert { Page(id: UUID(8), albumID: UUID(9), imageName: "page", aspectRatio: 1) }
          .execute(db)
      }
    }
  }

  @Test func dataSurvivesReopeningTheFile() throws {
    let file = URL.temporaryDirectory.appending(path: "\(UUID()).sqlite")
    defer { try? FileManager.default.removeItem(at: file) }
    do {
      let first = try DatabaseQueue(path: file.path)
      try migrator.migrate(first)
      try first.write { [album] db in try Album.insert { album }.execute(db) }
      try first.close()
    }
    let second = try DatabaseQueue(path: file.path)
    try migrator.migrate(second)
    #expect(try second.read { db in try Album.fetchAll(db) } == [album])
  }
}

extension UUID {
  init(_ number: Int) {
    self.init(uuidString: String(format: "00000000-0000-0000-0000-%012x", number))!
  }
}
