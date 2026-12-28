import ComposableArchitecture
import DependenciesTestSupport
import ExportFeature
import Foundation
import OutlineFeature
import Persistence
import PrintFeature
import SQLiteData
import Testing
import VisoCore

@testable import AppFeature

private let album = Album(id: UUID(1), title: "Album", createdAt: .distantPast)
private let pages = [2, 3].map {
  Page(
    id: UUID($0), albumID: album.id, position: $0, title: "\($0)", imageName: "\($0)",
    aspectRatio: 1.5)
}
private let prints = [(10, 2, 1), (11, 2, 0), (12, 3, 0)].map { id, page, position in
  Print(
    id: UUID(id), pageID: UUID(page), position: position,
    outline: Quad(x: 0.1, y: 0.1, width: 0.2, height: 0.2))
}

@MainActor
@Suite(
  .dependencies {
    let database = try DatabaseQueue.inMemory()
    try database.write { db in
      try Album.insert { album }.execute(db)
      try Page.insert { pages }.execute(db)
      try Print.insert { prints }.execute(db)
    }
    $0.defaultDatabase = database
    $0.uuid = .incrementing
  }
) struct AlbumFeatureTests {
  @Test func contentsFollowTheAlbumsOrder() async throws {
    let store = try await makeStore()
    #expect(store.state.page == pages[0])
    #expect(store.state.printsOnPage.map(\.id) == [UUID(11), UUID(10)])
    #expect(store.state.contents.timeline.map(\.id) == [UUID(11), UUID(10), UUID(12)])
  }

  @Test func photoFromAnotherPageBringsItsPage() async throws {
    let store = try await makeStore()
    await store.send(.printTapped(UUID(12))) {
      $0.selectedPageID = pages[1].id
      $0.print = PrintFeature.State(printID: UUID(12))
    }
    await store.send(.pageTapped(pages[0].id)) {
      $0.selectedPageID = pages[0].id
      $0.print = nil
    }
  }

  @Test func photoAddedByHandIsSelected() async throws {
    let store = try await makeStore()
    await store.send(.addPhotoTapped) { $0.outline = OutlineFeature.State(addingTo: pages[0]) }
    await store.send(.outline(.presented(.saveTapped)))
    await store.receive(\.outline.presented.delegate.saved) {
      $0.outline = nil
      $0.print = PrintFeature.State(printID: UUID(0))
    }
  }

  @Test func adjustingCornersStartsFromTheStoredOutline() async throws {
    let store = try await makeStore()
    await store.send(.printTapped(UUID(10)))
    await store.send(.print(.presented(.editOutlineTapped)))
    await store.receive(\.print.presented.delegate.editOutline) {
      $0.outline = OutlineFeature.State(editing: prints[0], on: pages[0])
    }
  }

  @Test func arrowKeysGoThroughTheAlbumInOrder() async throws {
    let store = try await makeStore()
    // The page on screen comes first, not the album.
    await store.send(.pageTapped(UUID(3))) { $0.selectedPageID = UUID(3) }
    await store.send(.stepped(by: 1)) { $0.print = PrintFeature.State(printID: UUID(12)) }
    await store.send(.stepped(by: 1))
    await store.send(.stepped(by: -1)) {
      $0.selectedPageID = UUID(2)
      $0.print = PrintFeature.State(printID: UUID(10))
    }
    await store.send(.stepped(by: -1)) { $0.print = PrintFeature.State(printID: UUID(11)) }
    await store.send(.stepped(by: -1))
  }

  @Test func arrowKeysLeaveTheCornerEditorAlone() async throws {
    let store = try await makeStore()
    await store.send(.addPhotoTapped)
    let editor = store.state.outline
    await store.send(.stepped(by: 1))
    #expect(editor != nil && store.state.outline == editor)
  }

  @Test func removedPhotoIsNoLongerSelected() async throws {
    let store = try await makeStore()
    await store.send(.printTapped(UUID(10)))
    await store.send(.print(.presented(.delegate(.deleted)))) { $0.print = nil }
  }

  @Test func exportIsAboutTheOpenAlbum() async throws {
    let store = try await makeStore()
    await store.send(.exportTapped) {
      $0.export = ExportFeature.State(
        albumID: album.id, items: $0.contents.timeline, pageCount: 2)
    }
    #expect(store.state.export?.items.isEmpty == false)
  }

  @Test func editorClosesWithItsPhoto() async throws {
    let store = try await makeStore()
    await store.send(.printTapped(UUID(10)))
    await store.send(.print(.presented(.editOutlineTapped)))
    await store.receive(\.print.presented.delegate.editOutline)
    await store.send(.print(.presented(.delegate(.deleted)))) {
      $0.outline = nil
      $0.print = nil
    }
  }

  @Test func anotherPageClosesTheEditor() async throws {
    let store = try await makeStore()
    await store.send(.addPhotoTapped)
    await store.send(.pageTapped(pages[1].id)) { $0.outline = nil }
  }

  @Test func finishedImportDoesNotReplaceTheOpenAlbum() async {
    var state = AppFeature.State()
    state.album = AlbumFeature.State(albumID: album.id)
    state.album?.selectedPageID = pages[1].id
    let store = TestStore(initialState: state) { AppFeature() }
    await store.send(.library(.delegate(.open(UUID(99)))))
  }

  @Test(arguments: [("  Mill Valley ", "Mill Valley"), ("  ", "Album")])
  func renamedAlbumAlwaysHasAName(typed: String, stored: String) async throws {
    @Dependency(\.defaultDatabase) var database
    try await database.write { db in
      try Album.insert { Album(id: UUID(9), title: "Other", createdAt: .distantPast) }.execute(db)
    }
    let store = try await makeStore()
    await store.send(.renameTapped) {
      $0.title = "Album"
      $0.isRenaming = true
    }
    await store.send(.binding(.set(\.title, typed))) { $0.title = typed }
    #expect(store.state.canRename == (stored != "Album"))
    await store.send(.renameConfirmed).finish()
    let titles = try await database.read { db in try Album.order(by: \.title).fetchAll(db) }
      .map(\.title)
    #expect(titles == [stored, "Other"])
  }

  @Test func renamingADeletedAlbumIsExplained() async throws {
    @Dependency(\.defaultDatabase) var database
    let store = try await makeStore()
    store.exhaustivity = .off
    await store.send(.renameTapped)
    try await database.write { db in try Album.find(album.id).delete().execute(db) }
    await store.send(.binding(.set(\.title, "Mill Valley")))
    await store.send(.renameConfirmed)
    await store.receive(\.failed, "The album has been deleted.")
    #expect(store.state.alert != nil)
  }

  @Test func openedAlbumIsShown() async {
    let store = TestStore(initialState: AppFeature.State()) { AppFeature() }
    await store.send(.library(.delegate(.open(album.id)))) {
      $0.album = AlbumFeature.State(albumID: album.id)
    }
  }

  private func makeStore() async throws -> TestStoreOf<AlbumFeature> {
    let store = TestStore(initialState: AlbumFeature.State(albumID: album.id)) { AlbumFeature() }
    store.exhaustivity = .off
    try await store.state.$contents.load()
    return store
  }
}
