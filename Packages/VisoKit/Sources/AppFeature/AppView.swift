import ComposableArchitecture
import DesignSystem
import LibraryFeature
import Persistence
import PhotoViews
import SwiftUI

struct AppView: View {
  @Bindable private var store: StoreOf<AppFeature>
  private let photoLoader: PhotoLoader

  init(store: StoreOf<AppFeature>) {
    @Dependency(\.photoLoader) var photoLoader
    self.photoLoader = photoLoader
    self.store = store
  }

  var body: some View {
    NavigationStack {
      LibraryView(store: store.scope(\.library, action: \.library))
        .navigationDestination(item: $store.scope(\.album, action: \.album)) { album in
          AlbumView(store: album)
        }
    }
    .tint(Palette.text.color(for: colorScheme))
    .environment(\.photoLoader, photoLoader)
  }

  @Environment(\.colorScheme) private var colorScheme
}

/// Opens the library before anything reads it. If that fails, the person sees why instead of an
/// empty app.
@MainActor
public struct LaunchView: View {
  private let store: StoreOf<AppFeature>?
  private let failure: String

  public init() {
    do {
      let database = try appDatabase()
      prepareDependencies { $0.defaultDatabase = database }
      store = Store(initialState: AppFeature.State()) { AppFeature() }
      failure = ""
    } catch {
      store = nil
      failure = error.localizedDescription
    }
  }

  public var body: some View {
    if let store {
      AppView(store: store)
    } else {
      ContentUnavailableView(
        "Your albums can't be opened", systemImage: "externaldrive.badge.exclamationmark",
        description: Text(failure))
    }
  }
}

#Preview {
  let _ = prepareDependencies { $0.defaultDatabase = try! .inMemory() }
  AppView(store: Store(initialState: AppFeature.State()) { AppFeature() })
}
