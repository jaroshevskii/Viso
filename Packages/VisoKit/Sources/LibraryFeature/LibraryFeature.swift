import AlbumExport
import AlbumImporter
import ComposableArchitecture
import Foundation
import Persistence
import SQLiteData

@Reducer
package struct LibraryFeature: Sendable {
  @ObservableState
  package struct State: Equatable {
    @ObservationStateIgnored
    @Fetch(LibraryAlbums(), animation: .default) package var albums = []
    package var isImporting = false
    /// `nil` until the first page is read.
    package var importProgress: ImportProgress?
    /// Unused page files are deleted together with an album. An import saves its files before the
    /// database mentions them, so the two never run at the same time.
    var isDeleting = false
    @Presents package var alert: AlertState<Action.Alert>?

    package init() {}
  }

  package enum Action {
    case alert(PresentationAction<Alert>)
    case albumTapped(Album.ID)
    case deleteFinished
    case deleteTapped(LibraryAlbum)
    case failed(title: String, message: String)
    case importFinished(Album.ID)
    case importProgressed(ImportProgress)
    case pagesPicked([Data])
    case sampleTapped
    case delegate(Delegate)

    @CasePathable
    package enum Alert: Equatable {
      case confirmDelete(Album.ID)
    }

    @CasePathable
    package enum Delegate: Equatable {
      case open(Album.ID)
    }
  }

  @Dependency(\.albumExporter) private var exporter
  @Dependency(\.albumImporter) private var importer
  @Dependency(\.defaultDatabase) private var database
  @Dependency(\.photoStore) private var photoStore

  package init() {}

  package var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .alert(.presented(.confirmDelete(let id))):
        guard !state.isImporting else {
          state.alert = .wait("Delete the album when the new pages have been added.")
          return .none
        }
        state.isDeleting = true
        return .run { send in
          try await database.write { db in try Album.find(id).delete().execute(db) }
          do {
            try await exporter.removeArchives(id)
            try await deleteUnusedFiles()
          } catch {
            // The album is gone. The files are tried again with the next deletion.
            await send(
              .failed(
                title: "Some files are still on this device",
                message: error.localizedDescription))
            return
          }
          await send(.deleteFinished)
        } catch: { error, send in
          await send(
            .failed(title: "The album wasn't deleted", message: error.localizedDescription))
        }

      case .albumTapped(let id):
        return .send(.delegate(.open(id)))

      case .deleteFinished:
        state.isDeleting = false
        return .none

      case .deleteTapped(let album):
        guard !state.isImporting else {
          state.alert = .wait("Delete the album when the new pages have been added.")
          return .none
        }
        state.alert = .confirmDelete(album)
        return .none

      case .failed(let title, let message):
        state.isImporting = false
        state.importProgress = nil
        state.isDeleting = false
        state.alert = AlertState {
          TextState(title)
        } message: {
          TextState(message)
        }
        return .none

      case .importFinished(let id):
        state.isImporting = false
        state.importProgress = nil
        return .send(.delegate(.open(id)))

      case .importProgressed(let progress):
        state.importProgress = progress
        return .none

      case .pagesPicked(let images):
        return startImport(&state) { try await importer.importPages(images, $0) }

      case .sampleTapped:
        return startImport(&state) { try await importer.importSample($0) }

      case .alert, .delegate:
        return .none
      }
    }
    .ifLet(\.$alert, action: \.alert)
  }

  private func startImport(
    _ state: inout State,
    _ work:
      @escaping @Sendable (_ report: @escaping @Sendable (ImportProgress) async -> Void)
      async throws -> Album.ID
  ) -> Effect<Action> {
    // The button is disabled during an import, so this is only a second tap.
    guard !state.isImporting else { return .none }
    guard !state.isDeleting else {
      state.alert = .wait("An album is still being deleted. Try again.")
      return .none
    }
    state.isImporting = true
    return .run { [albums = state.$albums] send in
      do {
        let id = try await work { await send(.importProgressed($0)) }
        // Without this the empty library would flash up before the new album opens. The screen
        // itself shows an error of this read.
        try? await albums.load()
        await send(.importFinished(id))
      } catch {
        // The pages before the one that failed are already on disk.
        try await deleteUnusedFiles()
        throw error
      }
    } catch: { error, send in
      await send(.failed(title: "The pages weren't added", message: error.localizedDescription))
    }
  }

  private func deleteUnusedFiles() async throws {
    let names = try await database.read { db in try Page.select(\.imageName).fetchAll(db) }
    try await photoStore.removeAll(Set(names))
  }
}

extension AlertState where Action == LibraryFeature.Action.Alert {
  static func wait(_ message: String) -> Self {
    AlertState {
      TextState("One moment")
    } message: {
      TextState(message)
    }
  }

  static func confirmDelete(_ album: LibraryAlbum) -> Self {
    AlertState {
      TextState("Delete “\(album.album.title)”?")
    } actions: {
      ButtonState(role: .destructive, action: .confirmDelete(album.id)) { TextState("Delete") }
      ButtonState(role: .cancel) { TextState("Keep") }
    } message: {
      TextState("Its pages, photos and memories will be removed from this device.")
    }
  }
}

/// An album with what its row shows.
package struct LibraryAlbum: Identifiable, Hashable, Sendable {
  package let album: Album
  package let cover: Page?
  package let pageCount: Int
  package let photoCount: Int

  package var id: Album.ID { album.id }
}

package struct LibraryAlbums: FetchKeyRequest {
  package func fetch(_ db: Database) throws -> [LibraryAlbum] {
    let pages = try Page.order(by: \.position).fetchAll(db)
    let photoCounts = Dictionary(grouping: try Print.fetchAll(db), by: \.pageID)
      .mapValues(\.count)
    return try Album.order { $0.createdAt.desc() }.fetchAll(db).map { album in
      let pages = pages.filter { $0.albumID == album.id }
      return LibraryAlbum(
        album: album, cover: pages.first, pageCount: pages.count,
        photoCount: pages.compactMap { photoCounts[$0.id] }.reduce(0, +))
    }
  }
}
