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

  enum Action {
    case addPhotoTapped
    case export(PresentationAction<ExportFeature.Action>)
    case exportTapped
    case outline(PresentationAction<OutlineFeature.Action>)
    case pageTapped(Page.ID)
    case print(PresentationAction<PrintFeature.Action>)
    case printTapped(Print.ID)
  }

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .addPhotoTapped:
        guard let page = state.page else { return .none }
        state.outline = OutlineFeature.State(addingTo: page)
        return .none

      case .exportTapped:
        state.export = ExportFeature.State(albumID: state.albumID)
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
        // The timeline also shows photos from other pages.
        state.selectedPageID = state.contents.prints.first { $0.id == id }?.pageID
        state.outline = nil
        state.print = PrintFeature.State(printID: id)
        return .none

      case .export, .outline, .print:
        return .none
      }
    }
    .ifLet(\.$export, action: \.export) { ExportFeature() }
    .ifLet(\.$outline, action: \.outline) { OutlineFeature() }
    .ifLet(\.$print, action: \.print) { PrintFeature() }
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
