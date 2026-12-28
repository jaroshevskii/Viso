import AlbumExport
import ComposableArchitecture
import Persistence
import Timeline

/// Lets the person look through what goes into the archive, writes it and hands it to the share
/// sheet.
@Reducer
package struct ExportFeature: Sendable {
  @ObservableState
  package struct State: Equatable {
    package enum Status: Equatable {
      case choosing
      /// `nil` until the first photo is reported.
      case exporting(ExportProgress?)
      case ready(ExportedFile)
      case failed(String)
    }

    package let albumID: Album.ID
    package let items: [TimelineItem]
    package let pageCount: Int
    package var options = ExportOptions()
    /// The photo in the viewer. While exporting it is the one being cut out.
    package var shownID: TimelineItem.ID?
    package var status = Status.choosing

    package init(albumID: Album.ID, items: [TimelineItem], pageCount: Int) {
      self.albumID = albumID
      self.items = items
      self.pageCount = pageCount
      shownID = items.first?.id
    }

    package var shownIndex: Int? { items.firstIndex { $0.id == shownID } }

    package var isExporting: Bool {
      if case .exporting = status { true } else { false }
    }
  }

  package enum Action: BindableAction {
    case binding(BindingAction<State>)
    case cancelTapped
    case closeTapped
    case exportTapped
    case failed(String)
    case prepared(ExportedFile)
    case progressed(ExportProgress)
    case skimmed(to: TimelineItem.ID)
  }

  private enum CancelID { case export }

  @Dependency(\.albumExporter) private var exporter
  @Dependency(\.dismiss) private var dismiss

  package init() {}

  package var body: some ReducerOf<Self> {
    BindingReducer()
    Reduce { state, action in
      switch action {
      case .binding(\.options):
        // The finished archive was made with other settings.
        state.status = .choosing
        return .cancel(id: CancelID.export)

      case .cancelTapped:
        state.status = .choosing
        return .cancel(id: CancelID.export)

      case .closeTapped:
        guard !state.isExporting else { return .none }
        return .run { _ in await dismiss() }

      case .exportTapped:
        guard !state.isExporting else { return .none }
        state.status = .exporting(nil)
        return .run { [id = state.albumID, options = state.options] send in
          let file = try await exporter.export(id, options) { await send(.progressed($0)) }
          await send(.prepared(file))
        } catch: { error, send in
          await send(.failed(error.localizedDescription))
        }
        .cancellable(id: CancelID.export)

      case .failed(let message):
        state.status = .failed(message)
        return .none

      case .prepared(let file):
        state.status = .ready(file)
        return .none

      case .progressed(let progress):
        state.status = .exporting(progress)
        if let photo = progress.photo { state.shownID = photo }
        return .none

      case .skimmed(let id):
        guard !state.isExporting else { return .none }
        state.shownID = id
        return .none

      case .binding:
        return .none
      }
    }
  }
}
