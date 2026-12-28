import AlbumImporter
import ComposableArchitecture
import DesignSystem
import Persistence
import PhotoViews
import PhotosUI
import SwiftUI

package struct LibraryView: View {
  @Bindable private var store: StoreOf<LibraryFeature>
  @State private var pickedPages: [PhotosPickerItem] = []

  package init(store: StoreOf<LibraryFeature>) {
    self.store = store
  }

  /// Pictures from iCloud can take a while to arrive, and that is part of the wait too.
  private var isAdding: Bool { store.isImporting || !pickedPages.isEmpty }

  package var body: some View {
    Group {
      if let error = store.$albums.loadError {
        ReadErrorView(error)
      } else if store.albums.isEmpty {
        if isAdding {
          ScanCard(progress: store.importProgress).frame(maxWidth: 460).padding(20)
            .transition(.opacity)
        } else {
          EmptyLibrary { store.send(.sampleTapped) }.transition(.opacity)
        }
      } else {
        AlbumGrid(
          albums: store.albums, isAdding: isAdding, importProgress: store.importProgress,
          open: { store.send(.albumTapped($0)) }, delete: { store.send(.deleteTapped($0)) })
      }
    }
    .animation(.snappy, value: isAdding)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.surround)
    .navigationTitle("Albums")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        PhotosPicker(selection: $pickedPages, maxSelectionCount: 10, matching: .images) {
          Label("Add pages", systemImage: "plus")
        }
        .disabled(isAdding)
      }
    }
    .task(id: pickedPages) { await loadPickedPages() }
    .alert($store.scope(\.alert, action: \.alert))
  }

  private func loadPickedPages() async {
    guard !pickedPages.isEmpty else { return }
    var images: [Data] = []
    do {
      for item in pickedPages {
        guard let data = try await item.loadTransferable(type: Data.self) else {
          throw PhotosPickerError.noData
        }
        images.append(data)
      }
      store.send(.pagesPicked(images))
    } catch is CancellationError {
      return
    } catch {
      store.send(
        .failed(title: "The pages weren't added", message: "One of the pictures can't be read."))
    }
    pickedPages = []
  }
}

private enum PhotosPickerError: Error {
  case noData
}

private struct EmptyLibrary: View {
  let openSample: () -> Void

  var body: some View {
    ContentUnavailableView {
      Label("No albums yet", systemImage: "photo.stack")
    } description: {
      Text("Add photographed album pages, or look around with two pages from 1908 to 1914.")
        .foregroundStyle(Palette.secondaryText)
    } actions: {
      Button("Open the sample album", action: openSample)
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .tint(Palette.selection)
        .foregroundStyle(Palette.onSelection)
    }
  }
}

private struct AlbumGrid: View {
  let albums: [LibraryAlbum]
  let isAdding: Bool
  let importProgress: ImportProgress?
  let open: (Album.ID) -> Void
  let delete: (LibraryAlbum) -> Void
  @State private var position = ScrollPosition(edge: .top)

  var body: some View {
    ScrollView {
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 300, maximum: 480), spacing: 20)], spacing: 24
      ) {
        if isAdding { ScanCard(progress: importProgress).transition(.opacity) }
        ForEach(albums) { album in
          Button {
            open(album.id)
          } label: {
            AlbumCard(album: album)
          }
          .buttonStyle(CardButtonStyle())
          .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) { delete(album) }
          }
          .accessibilityAction(named: "Delete") { delete(album) }
        }
      }
      .padding(20)
    }
    .scrollPosition($position)
    // The new album comes first, which may be far above what is on screen.
    .onChange(of: isAdding) {
      if isAdding { position.scrollTo(edge: .top) }
    }
  }
}

/// A card gives way a little under the finger.
private struct CardButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .motion(.snappy(duration: 0.2), value: configuration.isPressed)
  }
}

private struct AlbumCard: View {
  let album: LibraryAlbum

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Color.clear
        .aspectRatio(1.4, contentMode: .fit)
        .overlay {
          if let cover = album.cover {
            PhotoView(Photo(imageName: cover.imageName, size: .screen))
          }
        }
        .clipShape(.rect(cornerRadius: 6))
      Text(album.album.title).font(.headline).foregroundStyle(Palette.text)
      Text("\(count(album.pageCount, "page")), \(count(album.photoCount, "photo"))")
        .font(.subheadline)
        .foregroundStyle(Palette.text.opacity(0.75))
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  private func count(_ count: Int, _ noun: String) -> String {
    count == 1 ? "1 \(noun)" : "\(count) \(noun)s"
  }
}
