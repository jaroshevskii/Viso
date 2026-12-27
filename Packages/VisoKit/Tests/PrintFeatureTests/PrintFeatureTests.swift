import ComposableArchitecture
import DependenciesTestSupport
import Foundation
import Persistence
import SQLiteData
import Testing
import VisoCore

@testable import PrintFeature

private let printID = UUID(100)
private let anna = Account(
  id: UUID(101), printID: printID, author: "Anna", date: HistoricalDate(edtf: "1908-22"),
  createdAt: Date(timeIntervalSince1970: 0))
private let george = Account(
  id: UUID(102), printID: printID, author: "George", date: HistoricalDate(edtf: "1914"),
  createdAt: Date(timeIntervalSince1970: 1))

@MainActor
@Suite(
  .dependencies {
    let database = try DatabaseQueue.inMemory()
    try database.write { db in
      try Album.insert { Album(id: UUID(1), createdAt: .distantPast) }.execute(db)
      try Page.insert {
        Page(id: UUID(2), albumID: UUID(1), imageName: "page", aspectRatio: 1.5)
      }.execute(db)
      try Print.insert {
        Print(
          id: printID, pageID: UUID(2), title: "Bill",
          outline: Quad(x: 0, y: 0, width: 0.5, height: 0.5))
      }.execute(db)
      try Account.insert { anna }.execute(db)
    }
    $0.defaultDatabase = database
    $0.date.now = Date(timeIntervalSince1970: 60)
    $0.uuid = .incrementing
  }
) struct PrintFeatureTests {
  @Dependency(\.defaultDatabase) private var database

  @Test func secondMemoryJoinsTheFirst() async throws {
    let store = makeStore()
    await store.send(.addMemoryTapped) { $0.newAccount = AccountForm.State() }
    await store.send(.newAccount(.presented(.binding(.set(\.author, " George "))))) {
      $0.newAccount?.author = " George "
    }
    await store.send(.newAccount(.presented(.binding(.set(\.date.isKnown, true))))) {
      $0.newAccount?.date.isKnown = true
    }
    await store.send(.newAccount(.presented(.binding(.set(\.date.year, 1914))))) {
      $0.newAccount?.date.year = 1914
    }
    await store.send(.newAccount(.presented(.saveTapped)))
    await store.receive(\.newAccount.presented.delegate.save)
    #expect(store.state.newAccount == nil)
    await store.finish()

    let details = try await details()
    #expect(details.accounts.map(\.author) == ["Anna", "George"])
    #expect(details.accounts.map { $0.date?.edtf } == ["1908-22", "1914"])
    #expect(details.timelineItem.comparison.isConflict)
  }

  @Test func settlingKeepsEveryAccount() async throws {
    try await database.write { db in try Account.insert { george }.execute(db) }
    let store = makeStore()
    await store.send(.settleTapped(anna.id))
    await store.finish()
    #expect(try await details().print.settledAccountID == anna.id)
    #expect(try await details().accounts == [anna, george])

    await store.send(.settleTapped(nil))
    await store.finish()
    #expect(try await details().print.settledAccountID == nil)
  }

  @Test func renamingStartsFromTheCurrentName() async throws {
    let store = makeStore()
    try await store.state.$details.load()
    await store.send(.renameTapped) {
      $0.isRenaming = true
      $0.title = "Bill"
    }
    await store.send(.binding(.set(\.title, " Bill at the creek "))) {
      $0.title = " Bill at the creek "
    }
    await store.send(.renameConfirmed)
    await store.finish()
    #expect(try await details().print.title == "Bill at the creek")
  }

  @Test func accountIsDeletedOnlyAfterTheAnswer() async throws {
    let store = makeStore()
    await store.send(.deleteAccountTapped(anna)) { $0.alert = .confirmDelete(anna) }
    #expect(try await details().accounts == [anna])
    await store.send(.alert(.presented(.confirmDeleteAccount(anna.id)))) { $0.alert = nil }
    await store.finish()
    #expect(try await details().accounts.isEmpty)
  }

  @Test func removedPhotoTellsItsParent() async throws {
    let store = makeStore()
    await store.send(.deletePhotoTapped) { $0.alert = .confirmDeletePhoto }
    await store.send(.alert(.presented(.confirmDeletePhoto))) { $0.alert = nil }
    await store.receive(\.delegate.deleted)
    #expect(try await database.read { db in try Print.fetchCount(db) } == 0)
  }

  @Test func failedWriteIsShown() async throws {
    let store = makeStore()
    // The account isn't in the database, so the foreign key refuses it.
    await store.send(.settleTapped(UUID(999)))
    await store.receive(\.failed)
    #expect(store.state.alert != nil)
  }

  private func makeStore() -> TestStoreOf<PrintFeature> {
    let store = TestStore(initialState: PrintFeature.State(printID: printID)) { PrintFeature() }
    // What reaches the database is checked there.
    store.exhaustivity = .off
    return store
  }

  private func details() async throws -> PrintDetails {
    try #require(
      try await database.read { db in try PrintDetailsRequest(printID: printID).fetch(db) })
  }
}

@Suite struct DateEntryTests {
  @Test(arguments: [
    (DateEntry.Precision.decade, "191X"), (.year, "1914"), (.season, "1914-22"),
    (.month, "1914-02"), (.day, "1914-02-03"),
  ])
  func keepsTheChosenPrecision(precision: DateEntry.Precision, edtf: String) {
    var entry = DateEntry()
    entry.isKnown = true
    (entry.precision, entry.year, entry.month, entry.day) = (precision, 1914, 2, 3)
    #expect(entry.date?.edtf == edtf)
    entry.isApproximate = true
    #expect(entry.date?.edtf == "\(edtf)~")
  }

  @Test(arguments: [
    ("1914", 1914), ("19a14", 1914), ("19145", 1914), ("١٩١٤", 1914), ("", nil), ("x", nil),
  ])
  func yearTakesDigitsOnly(typed: String, year: Int?) {
    var entry = DateEntry()
    entry.yearText = typed
    #expect(entry.year == year)
  }

  @Test func dayThatDoesNotExistCannotBeSaved() {
    var form = AccountForm.State()
    form.author = "Anna"
    form.date.isKnown = true
    form.date.year = 1914
    (form.date.precision, form.date.month, form.date.day) = (.day, 2, 30)
    #expect(form.entry == nil)
    form.date.day = 28
    #expect(form.entry != nil)
  }

  @Test func dateIsNeverFilledInByItself() {
    var form = AccountForm.State()
    form.author = "Anna"
    form.statement = "He fished here."
    #expect(form.entry != nil && form.entry?.date == nil)
    form.date.isKnown = true
    #expect(form.entry == nil, "a date without a year")
    form.date.year = 1914
    #expect(form.entry?.date?.edtf == "1914")
  }

  @Test func memoryNeedsAnAuthorAndSomethingToSay() {
    var form = AccountForm.State()
    #expect(form.entry == nil, "no author")
    form.author = "Anna"
    #expect(form.entry == nil, "neither a date nor a story")
    form.statement = "He fished here."
    #expect(form.entry?.date == nil)
    #expect(form.entry?.statement == "He fished here.")
  }
}
