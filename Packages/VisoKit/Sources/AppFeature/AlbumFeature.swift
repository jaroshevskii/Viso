import ComposableArchitecture
import ExportFeature
import Foundation
import OutlineFeature
import Persistence
import PrintFeature
import SQLiteData
import Timeline
import VisoCore

/// One album: its pages, the photos on them and the timeline. Joins the features that know nothing
/// about each other.
@Reducer
struct AlbumFeature: Sendable {
  @ObservableState
  struct State: Equatable {
    @ObservationStateIgnored
    @Fetch var contents: AlbumContents.Value
    var selectedPageID: Page.ID?
    /// The new name while it is being typed.
    var title = ""
    var canRename: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var isRenaming = false
    @Presents var alert: AlertState<Never>?
    @Presents var export: ExportFeature.State?
    @Presents var outline: OutlineFeature.State?
    /// The selected photo: a pane in a wide window, a screen in a narrow one.
    @Presents var print: PrintFeature.State?

    let albumID: Album.ID

    init(albumID: Album.ID) {
      self.albumID = albumID
      _contents = Fetch(
        wrappedValue: AlbumContents.Value(), AlbumContents(albumID: albumID), animation: .default)
    }

    var page: Page? {
      contents.pages.first { $0.id == selectedPageID } ?? contents.pages.first
    }

    var printsOnPage: [Print] {
      contents.prints.filter { $0.pageID == page?.id }
    }
  }

  enum Action: BindableAction {
    case addPhotoTapped
    case alert(PresentationAction<Never>)
    case binding(BindingAction<State>)
    case export(PresentationAction<ExportFeature.Action>)
    case exportTapped
    case failed(String)
    case outline(PresentationAction<OutlineFeature.Action>)
    case pageTapped(Page.ID)
    case print(PresentationAction<PrintFeature.Action>)
    case printTapped(Print.ID)
    case renameConfirmed
    case renameTapped
    /// To the next or an earlier photo in the album's order.
    case stepped(by: Int)
  }

  @Dependency(\.defaultDatabase) private var database

  var body: some ReducerOf<Self> {
    BindingReducer()
    Reduce { state, action in
      switch action {
      case .addPhotoTapped:
        guard let page = state.page else { return .none }
        state.outline = OutlineFeature.State(addingTo: page)
        return .none

      case .exportTapped:
        state.export = ExportFeature.State(
          albumID: state.albumID, items: state.contents.timeline,
          pageCount: state.contents.pages.count)
        return .none

      case .failed(let message):
        state.alert = AlertState {
          TextState("The album wasn't renamed")
        } message: {
          TextState(message)
        }
        return .none

      case .outline(.presented(.delegate(.saved(let id)))):
        state.outline = nil
        if state.print?.printID != id { state.print = PrintFeature.State(printID: id) }
        return .none

      case .pageTapped(let id):
        state.selectedPageID = id
        state.outline = nil
        state.print = nil
        return .none

      case .print(.presented(.delegate(.deleted))):
        if state.outline?.printID == state.print?.printID { state.outline = nil }
        state.print = nil
        return .none

      case .print(.presented(.delegate(.editOutline(let id)))):
        guard
          let print = state.contents.prints.first(where: { $0.id == id }),
          let page = state.contents.pages.first(where: { $0.id == print.pageID })
        else { return .none }
        state.outline = OutlineFeature.State(editing: print, on: page)
        return .none

      case .printTapped(let id):
        select(id, in: &state)
        return .none

      case .renameConfirmed:
        // Without a name the album would be a blank line in the library and in the export.
        guard state.canRename else { return .none }
        let title = state.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return .run { [id = state.albumID] _ in
          try await database.write { db in
            try Album.find(id).update { $0.title = #bind(title) }.execute(db)
            guard db.changesCount == 1 else { throw AlbumRemoved() }
          }
        } catch: { error, send in
          await send(.failed(error.localizedDescription))
        }

      case .renameTapped:
        state.title = state.contents.album?.title ?? ""
        state.isRenaming = true
        return .none

      case .stepped(let step):
        // The corner editor has its own ways out. A stray key must not throw its work away.
        guard state.outline == nil else { return .none }
        let prints = state.contents.prints
        // Without a selection, the first step goes to the start of the page on screen.
        let current = prints.firstIndex { $0.id == state.print?.printID }
        let start = prints.firstIndex { $0.pageID == state.page?.id }
        guard let next = current.map({ $0 + step }) ?? start, prints.indices.contains(next)
        else { return .none }
        select(prints[next].id, in: &state)
        return .none

      case .alert, .binding, .export, .outline, .print:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
    .ifLet(\.$export, action: \.export) { ExportFeature() }
    .ifLet(\.$outline, action: \.outline) { OutlineFeature() }
    .ifLet(\.$print, action: \.print) { PrintFeature() }
  }

  private func select(_ id: Print.ID, in state: inout State) {
    // The timeline also shows photos from other pages.
    state.selectedPageID = state.contents.prints.first { $0.id == id }?.pageID
    state.outline = nil
    state.print = PrintFeature.State(printID: id)
  }
}

/// Everything an album shows, read in one transaction so its parts always match.
struct AlbumContents: FetchKeyRequest {
  struct Value: Equatable, Sendable {
    var album: Album?
    var pages: [Page] = []
    var prints: [Print] = []
    var timeline: [TimelineItem] = []
  }

  let albumID: Album.ID

  func fetch(_ db: Database) throws -> Value {
    let pages = try Page.where { $0.albumID.eq(albumID) }.order(by: \.position).fetchAll(db)
    let prints = try Print.where { $0.pageID.in(pages.map(\.id)) }.order(by: \.position)
      .fetchAll(db)
    let accounts = Dictionary(
      grouping: try Account.where { $0.printID.in(prints.map(\.id)) }.order(by: \.createdAt)
        .fetchAll(db), by: \.printID)
    let printsByPage = Dictionary(grouping: prints, by: \.pageID)
    let ordered = pages.flatMap { page in (printsByPage[page.id] ?? []).map { (page, $0) } }
    return Value(
      album: try Album.find(albumID).fetchOne(db), pages: pages, prints: ordered.map(\.1),
      timeline: ordered.map { page, print in
        TimelineItem(print: print, page: page, accounts: accounts[print.id] ?? [])
      })
  }
}

private struct AlbumRemoved: LocalizedError {
  var errorDescription: String? { "The album has been deleted." }
}
