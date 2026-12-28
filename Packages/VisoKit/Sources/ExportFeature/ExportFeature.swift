import AlbumExport
import ComposableArchitecture
import Persistence

/// Prepares an album's archive and hands it to the share sheet.
@Reducer
package struct ExportFeature: Sendable {
  @ObservableState
  package struct State: Equatable {
    package enum Status: Equatable {
      case preparing
      case ready(ExportedFile)
      case failed(String)
    }

    package let albumID: Album.ID
    package var status = Status.preparing

    package init(albumID: Album.ID) { self.albumID = albumID }
  }

  package enum Action {
    case closeTapped
    case failed(String)
    case prepared(ExportedFile)
    case retryTapped
    case task
  }

  @Dependency(\.albumExporter) private var exporter
  @Dependency(\.dismiss) private var dismiss

  package init() {}

  package var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .closeTapped:
        return .run { _ in await dismiss() }

      case .failed(let message):
        state.status = .failed(message)
        return .none

      case .prepared(let file):
        state.status = .ready(file)
        return .none

      case .retryTapped, .task:
        state.status = .preparing
        return .run { [id = state.albumID] send in
          await send(.prepared(try await exporter.export(id)))
        } catch: { error, send in
          await send(.failed(error.localizedDescription))
        }
      }
    }
  }
}
