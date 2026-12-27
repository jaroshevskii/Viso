import AlbumExport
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
      let testFolder = try Self.testFolder()
      let database = try appDatabase(path: testFolder?.appending(path: "albums.sqlite").path)
      prepareDependencies {
        $0.defaultDatabase = database
        if let testFolder {
          $0.photoStore = .files(in: testFolder.appending(path: "Photos"))
        }
      }
      store = Store(initialState: AppFeature.State()) { AppFeature() }
      failure = ""
      // A leftover archive is no reason to keep the person out of their albums.
      withErrorReporting { try AlbumExporter.removeAllArchives() }
    } catch {
      store = nil
      failure = error.localizedDescription
    }
  }

  /// UI tests start empty and never touch the albums of the person who runs them.
  private static func testFolder() throws -> URL? {
    #if DEBUG
      guard let name = ProcessInfo.processInfo.environment["VISO_TEST_FOLDER"] else { return nil }
      let folder = URL.temporaryDirectory.appending(path: name)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      return folder
    #else
      return nil
    #endif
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
