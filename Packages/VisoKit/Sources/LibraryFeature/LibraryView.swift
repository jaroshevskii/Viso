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

  package var body: some View {
    Group {
      if let error = store.$albums.loadError {
        ReadErrorView(error)
      } else if store.albums.isEmpty {
        EmptyLibrary(isImporting: store.isImporting) { store.send(.sampleTapped) }
      } else {
        AlbumGrid(
          albums: store.albums,
          open: { store.send(.albumTapped($0)) }, delete: { store.send(.deleteTapped($0)) })
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.surround)
    .navigationTitle("Albums")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        if store.isImporting {
          ProgressView().accessibilityLabel("Finding photos")
        } else {
          PhotosPicker(selection: $pickedPages, maxSelectionCount: 10, matching: .images) {
            Label("Add pages", systemImage: "plus")
          }
        }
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
  let isImporting: Bool
  let openSample: () -> Void

  var body: some View {
    ContentUnavailableView {
      Label("No albums yet", systemImage: "photo.stack")
    } description: {
      Text("Add photographed album pages, or look around with two pages from 1908 to 1914.")
        .foregroundStyle(Palette.secondaryText)
    } actions: {
      Button(action: openSample) {
        // Both labels stay in place, so the button keeps its size.
        Text("Open the sample album")
          .opacity(isImporting ? 0 : 1)
          .overlay { if isImporting { ProgressView() } }
      }
      .buttonStyle(.glassProminent)
      .controlSize(.large)
      .tint(Palette.selection)
      .foregroundStyle(Palette.onSelection)
      .disabled(isImporting)
      .accessibilityLabel(isImporting ? "Finding photos" : "Open the sample album")
    }
  }
}

private struct AlbumGrid: View {
  let albums: [LibraryAlbum]
  let open: (Album.ID) -> Void
  let delete: (LibraryAlbum) -> Void

  var body: some View {
    ScrollView {
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 300, maximum: 480), spacing: 20)], spacing: 24
      ) {
        ForEach(albums) { album in
          Button {
            open(album.id)
          } label: {
            AlbumCard(album: album)
          }
          .buttonStyle(.plain)
          .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) { delete(album) }
          }
          .accessibilityAction(named: "Delete") { delete(album) }
        }
      }
      .padding(20)
    }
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
