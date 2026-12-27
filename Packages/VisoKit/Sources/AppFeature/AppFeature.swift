import ComposableArchitecture
import LibraryFeature
import Persistence

@Reducer
struct AppFeature: Sendable {
  @ObservableState
  struct State: Equatable {
    @Presents var album: AlbumFeature.State?
    var library = LibraryFeature.State()

    public init() {}
  }

  enum Action {
    case album(PresentationAction<AlbumFeature.Action>)
    case library(LibraryFeature.Action)
  }

  init() {}

  var body: some ReducerOf<Self> {
    Scope(\.library, action: \.library) { LibraryFeature() }
    Reduce { state, action in
      switch action {
      case .library(.delegate(.open(let id))):
        state.album = AlbumFeature.State(albumID: id)
        return .none
      case .album, .library:
        return .none
      }
    }
    .ifLet(\.$album, action: \.album) { AlbumFeature() }
  }
}
