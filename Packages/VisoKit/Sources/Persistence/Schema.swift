import Foundation
import SQLiteData
import VisoCore

@Table
package struct Album: Identifiable, Hashable, Sendable {
  package let id: UUID
  package var title = ""
  /// A sample is labelled as one and can be removed in one step.
  package var isSample = false
  package var createdAt: Date

  package init(id: UUID, title: String = "", isSample: Bool = false, createdAt: Date) {
    self.id = id
    self.title = title
    self.isSample = isSample
    self.createdAt = createdAt
  }
}

/// A photographed album page. The image file is never changed.
@Table
package struct Page: Identifiable, Hashable, Sendable {
  package let id: UUID
  package let albumID: Album.ID
  package var position = 0
  package var title = ""
  /// Where the page comes from and who allows its use.
  package var credit = ""
  /// The file's name in `PhotoStore`.
  package let imageName: String
  /// The upright image's width divided by its height, so a page has its shape before it loads.
  package var aspectRatio: Double

  package init(
    id: UUID, albumID: Album.ID, position: Int = 0, title: String = "", credit: String = "",
    imageName: String, aspectRatio: Double
  ) {
    self.id = id
    self.albumID = albumID
    self.position = position
    self.title = title
    self.credit = credit
    self.imageName = imageName
    self.aspectRatio = aspectRatio
  }
}

/// One photo on a page.
@Table
package struct Print: Identifiable, Hashable, Sendable {
  package let id: UUID
  package let pageID: Page.ID
  package var position = 0
  package var title = ""
  /// What is written next to the photo, word for word.
  package var caption = ""
  @Column(as: Quad.JSONRepresentation.self)
  package var outline: Quad
  /// The account whose date was chosen after comparing them. The others stay.
  package var settledAccountID: Account.ID?

  package init(
    id: UUID, pageID: Page.ID, position: Int = 0, title: String = "", caption: String = "",
    outline: Quad, settledAccountID: Account.ID? = nil
  ) {
    self.id = id
    self.pageID = pageID
    self.position = position
    self.title = title
    self.caption = caption
    self.outline = outline
    self.settledAccountID = settledAccountID
  }
}

extension Print {
  package var displayTitle: String { title.isEmpty ? "Untitled photo" : title }
}

/// What one person remembers about a photo. Accounts are added next to each other and never
/// replace one another.
@Table
package struct Account: Identifiable, Hashable, Sendable {
  package let id: UUID
  package let printID: Print.ID
  package var author = ""
  /// How the author knows the photo, such as "granddaughter".
  package var relation = ""
  package var statement = ""
  package var date: HistoricalDate?
  package var createdAt: Date

  package init(
    id: UUID, printID: Print.ID, author: String = "", relation: String = "",
    statement: String = "", date: HistoricalDate? = nil, createdAt: Date
  ) {
    self.id = id
    self.printID = printID
    self.author = author
    self.relation = relation
    self.statement = statement
    self.date = date
    self.createdAt = createdAt
  }
}

/// Dates are stored as EDTF text, so the database stays readable without the app.
extension HistoricalDate: QueryBindable {
  package var queryBinding: QueryBinding { .text(edtf) }

  package init(decoder: inout some QueryDecoder) throws {
    let text = try String(decoder: &decoder)
    guard let date = HistoricalDate(edtf: text) else { throw InvalidDate(text: text) }
    self = date
  }

  package struct InvalidDate: Error {
    let text: String
  }
}

extension DatabaseWriter where Self == DatabaseQueue {
  /// An empty in-memory database for tests and previews.
  package static func inMemory() throws -> DatabaseQueue {
    let database = try DatabaseQueue()
    try migrator.migrate(database)
    return database
  }
}

/// Opens the app's database and brings its schema up to date.
///
/// - Parameter path: Another place than the app's own, for UI tests.
package func appDatabase(path: String? = nil) throws -> any DatabaseWriter {
  let database = try defaultDatabase(path: path)
  try migrator.migrate(database)
  return database
}

let migrator: DatabaseMigrator = {
  var migrator = DatabaseMigrator()
  migrator.registerMigration("Create albums, pages, prints and accounts") { db in
    try #sql(
      """
      CREATE TABLE "albums" (
        "id" TEXT PRIMARY KEY NOT NULL,
        "title" TEXT NOT NULL,
        "isSample" INTEGER NOT NULL,
        "createdAt" TEXT NOT NULL
      ) STRICT
      """
    ).execute(db)
    try #sql(
      """
      CREATE TABLE "pages" (
        "id" TEXT PRIMARY KEY NOT NULL,
        "albumID" TEXT NOT NULL REFERENCES "albums"("id") ON DELETE CASCADE,
        "position" INTEGER NOT NULL,
        "title" TEXT NOT NULL,
        "credit" TEXT NOT NULL,
        "imageName" TEXT NOT NULL,
        "aspectRatio" REAL NOT NULL
      ) STRICT
      """
    ).execute(db)
    try #sql(
      """
      CREATE TABLE "prints" (
        "id" TEXT PRIMARY KEY NOT NULL,
        "pageID" TEXT NOT NULL REFERENCES "pages"("id") ON DELETE CASCADE,
        "position" INTEGER NOT NULL,
        "title" TEXT NOT NULL,
        "caption" TEXT NOT NULL,
        "outline" TEXT NOT NULL,
        "settledAccountID" TEXT REFERENCES "accounts"("id") ON DELETE SET NULL
      ) STRICT
      """
    ).execute(db)
    try #sql(
      """
      CREATE TABLE "accounts" (
        "id" TEXT PRIMARY KEY NOT NULL,
        "printID" TEXT NOT NULL REFERENCES "prints"("id") ON DELETE CASCADE,
        "author" TEXT NOT NULL,
        "relation" TEXT NOT NULL,
        "statement" TEXT NOT NULL,
        "date" TEXT,
        "createdAt" TEXT NOT NULL
      ) STRICT
      """
    ).execute(db)
    for (table, column) in [("pages", "albumID"), ("prints", "pageID"), ("accounts", "printID")] {
      try db.execute(sql: #"CREATE INDEX "\#(table)_\#(column)" ON "\#(table)"("\#(column)")"#)
    }
  }
  return migrator
}()
