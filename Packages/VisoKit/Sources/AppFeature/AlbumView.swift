import ComposableArchitecture
import DesignSystem
import ExportFeature
import OutlineFeature
import Persistence
import PhotoViews
import PrintFeature
import SampleAlbum
import SwiftUI
import Timeline

/// Panes around the page in a wide window, one scrolling column in a narrow one.
struct AlbumView: View {
  @Bindable var store: StoreOf<AlbumFeature>
  @Environment(\.horizontalSizeClass) private var sizeClass

  private var isCompact: Bool { sizeClass == .compact }

  var body: some View {
    Group {
      if let error = store.$contents.loadError {
        ReadErrorView(error).background(Palette.surround)
      } else if isCompact {
        CompactAlbum(store: store)
      } else {
        WideAlbum(store: store)
      }
    }
    // These stay in place when the window changes its width. A modifier that came and went with the
    // narrow layout would leave its screen behind.
    .navigationDestination(
      item: isCompact ? $store.scope(\.print, action: \.print) : .constant(nil)
    ) {
      PrintView(store: $0, style: .screen)
        .outlineCover($store.scope(\.outline, action: \.outline))
    }
    // While a photo has its own screen, that screen presents the editor.
    .outlineCover(
      isCompact && store.print == nil
        ? $store.scope(\.outline, action: \.outline) : .constant(nil)
    )
    .navigationTitle(store.contents.album?.title ?? "")
    .inlineTitle()
    .toolbarTitleMenu { Button("Rename", systemImage: "pencil") { store.send(.renameTapped) } }
    .alert("Name this album", isPresented: $store.isRenaming) {
      TextField("Name", text: $store.title)
      Button("Save") { store.send(.renameConfirmed) }.disabled(!store.canRename)
      Button("Cancel", role: .cancel) {}
    }
    .alert($store.scope(\.alert, action: \.alert))
    .sensoryFeedback(.selection, trigger: store.print?.printID)
    .sheet(item: $store.scope(\.export, action: \.export)) { ExportView(store: $0) }
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Export album", systemImage: "square.and.arrow.up") { store.send(.exportTapped) }
          .keyboardShortcut("e")
          .disabled(store.contents.prints.isEmpty)
      }
      ToolbarItem(placement: .primaryAction) {
        Button("Add photo", systemImage: "plus.viewfinder") { store.send(.addPhotoTapped) }
          .disabled(store.page == nil || store.outline != nil)
      }
    }
  }
}

// MARK: - Wide

private struct WideAlbum: View {
  let store: StoreOf<AlbumFeature>
  @State private var size = CGSize.zero
  @FocusState private var hasKeys: Bool

  /// Going to another photo would throw away the moved corners. Save and Cancel are the ways out.
  private var isEditing: Bool { store.outline != nil }

  var body: some View {
    // One-point gaps let the separator color show through as lines.
    VStack(spacing: 1) {
      HStack(spacing: 1) {
        if size.width >= 1000 {
          PageColumn(store: store).frame(width: 200).disabled(isEditing)
        }
        Group {
          if let store = store.scope(\.outline, action: \.outline.presented) {
            OutlineView(store: store)
          } else {
            VStack(spacing: 0) {
              PageViewer(store: store).padding(20)
              if size.width < 1000 {
                PageStrip(store: store) {
                  Credits(contents: store.contents, page: store.page).frame(width: 260)
                }
                .padding(.bottom, 16)
              }
            }
            .background(Palette.surround)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        Group {
          if let store = store.scope(\.print, action: \.print.presented) {
            PrintView(store: store, style: .pane).id(store.printID)
          } else {
            ContentUnavailableView(
              "No photo selected", systemImage: "photo",
              description: Text("Choose one on the page or on the timeline."))
          }
        }
        .frame(width: 330)
        .frame(maxHeight: .infinity)
        .background(Palette.pane)
      }
      TimelineTrack(store.contents.timeline, selection: store.print?.printID) {
        store.send(.printTapped($0))
      }
      .padding(.top, 8)
      .padding(.horizontal, 16)
      .frame(height: min(max(size.height * 0.31, 210), 306))
      .disabled(isEditing)
      .background(Palette.pane)
    }
    .background(Palette.separator)
    // The arrow keys go from photo to photo. A keyboard shortcut would not do: the system keeps
    // plain arrows for scrolling and focus.
    .focusable(!isEditing)
    .focusEffectDisabled()
    .focused($hasKeys)
    .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
      guard !isEditing else { return .ignored }
      store.send(.stepped(by: press.key == .leftArrow ? -1 : 1))
      return .handled
    }
    .onAppear { hasKeys = true }
    .onChange(of: isEditing) { hasKeys = !isEditing }
    .ignoresSafeArea(.keyboard)
    .onGeometryChange(for: CGSize.self) {
      $0.size
    } action: {
      size = $0
    }
  }
}

private struct PageColumn: View {
  let store: StoreOf<AlbumFeature>

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        ForEach(store.contents.pages) { page in
          PageButton(page: page, isSelected: page.id == store.page?.id) {
            store.send(.pageTapped(page.id))
          }
        }
        Credits(contents: store.contents, page: store.page)
      }
      .padding(16)
    }
    .background(Palette.pane)
  }
}

private struct PageStrip<Trailing: View>: View {
  let store: StoreOf<AlbumFeature>
  @ViewBuilder let trailing: Trailing

  var body: some View {
    ScrollView(.horizontal) {
      HStack(alignment: .top, spacing: 12) {
        ForEach(store.contents.pages) { page in
          PageButton(page: page, isSelected: page.id == store.page?.id) {
            store.send(.pageTapped(page.id))
          }
          .frame(width: 132)
        }
        trailing
      }
      .padding(.horizontal, 18)
    }
    .scrollIndicators(.hidden)
    .fixedSize(horizontal: false, vertical: true)
  }
}

// MARK: - Compact

private struct CompactAlbum: View {
  let store: StoreOf<AlbumFeature>

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        if let page = store.page {
          PageViewer(store: store)
            .aspectRatio(page.aspectRatio, contentMode: .fit)
        }
        if store.contents.pages.count > 1 {
          PageStrip(store: store) {}
        }
        VStack(alignment: .leading, spacing: 4) {
          Text("Timeline").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
          TimelineList(store.contents.timeline) { store.send(.printTapped($0)) }
          Credits(contents: store.contents, page: store.page).padding(.top, 16)
        }
        .padding(.horizontal, 18)
      }
      .padding(.bottom, 24)
    }
    .foregroundStyle(Palette.text)
    .background(Palette.pane)
  }
}

extension View {
  fileprivate func outlineCover(_ item: Binding<StoreOf<OutlineFeature>?>) -> some View {
    #if os(iOS)
      fullScreenCover(item: item) { OutlineView(store: $0) }
    #else
      sheet(item: item) { OutlineView(store: $0) }
    #endif
  }
}

// MARK: - Shared

private struct PageViewer: View {
  let store: StoreOf<AlbumFeature>

  var body: some View {
    let prints = store.printsOnPage
    let selection = store.print?.printID
    if let page = store.page {
      PageCanvas(page) { geometry in
        ForEach(Array(prints.enumerated()), id: \.element.id) { order, print in
          PrintOutline(
            print: print, geometry: geometry, order: order, isSelected: print.id == selection
          ) {
            store.send(.printTapped(print.id))
          }
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel("Album page: \(page.title)")
    }
  }
}

private struct PrintOutline: View {
  let print: Print
  let geometry: PageGeometry
  let order: Int
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    let bounds = geometry.bounds(of: print.outline)
    Button(action: action) {
      DrawnOutline(
        print.outline, in: geometry,
        color: isSelected ? AnyShapeStyle(Palette.selection) : AnyShapeStyle(.white),
        lineWidth: isSelected ? 3.5 : 1.5, order: order
      )
      .contentShape(OutlineShape(print.outline, in: geometry))
    }
    .buttonStyle(.plain)
    .frame(width: bounds.width, height: bounds.height)
    .offset(x: bounds.minX, y: bounds.minY)
    .accessibilityLabel(print.displayTitle)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

private struct PageButton: View {
  let page: Page
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 6) {
        PhotoView(Photo(imageName: page.imageName, size: .screen))
          .aspectRatio(page.aspectRatio, contentMode: .fit)
          .overlay {
            if isSelected { Rectangle().strokeBorder(Palette.selection, lineWidth: 3) }
          }
        Text(page.title)
          .font(.caption)
          .foregroundStyle(isSelected ? Palette.text : Palette.secondaryText)
          .multilineTextAlignment(.leading)
      }
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Page: \(page.title)")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

private struct Credits: View {
  let contents: AlbumContents.Value
  let page: Page?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let credit = page?.credit, !credit.isEmpty { Text(credit) }
      if contents.album?.isSample == true {
        Text(SampleAlbum.note)
      }
    }
    .font(.caption)
    .foregroundStyle(Palette.secondaryText)
  }
}
