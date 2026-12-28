import AlbumExport
import ComposableArchitecture
import DesignSystem
import PhotoViews
import SwiftUI
import Timeline

/// A viewer with a filmstrip, the settings next to it and the export at the bottom.
package struct ExportView: View {
  @Bindable private var store: StoreOf<ExportFeature>
  @State private var width = 0.0

  package init(store: StoreOf<ExportFeature>) { self.store = store }

  private var isWide: Bool { width >= 640 }

  package var body: some View {
    NavigationStack {
      Group {
        if isWide {
          HStack(spacing: 1) {
            Viewer(store: store)
            ScrollView { Settings(store: store).padding(20) }
              .scrollBounceBehavior(.basedOnSize)
              .frame(width: 300)
              .background(Palette.pane)
          }
          .background(Palette.separator)
        } else {
          ScrollView {
            Viewer(store: store).frame(height: 380)
            Settings(store: store).padding(20)
          }
          .scrollBounceBehavior(.basedOnSize)
        }
      }
      .safeAreaInset(edge: .bottom, spacing: 0) { ExportBar(store: store) }
      .background(Palette.pane)
      .foregroundStyle(Palette.text)
      .navigationTitle("Export album")
      .inlineTitle()
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", systemImage: "xmark") { store.send(.closeTapped) }
            .disabled(store.isExporting)
        }
      }
    }
    .onGeometryChange(for: Double.self) {
      $0.size.width
    } action: {
      width = $0
    }
    .presentationBackground(Palette.pane)
    .presentationSizing(.page)
    // Closing would throw the unfinished archive away. Cancel says so, a swipe doesn't.
    .interactiveDismissDisabled(store.isExporting)
    .sensoryFeedback(trigger: store.status) { _, status in
      switch status {
      case .ready: .success
      case .failed: .error
      case .choosing, .exporting: nil
      }
    }
    .onChange(of: store.status) { _, status in
      switch status {
      case .ready: AccessibilityNotification.Announcement("The album is ready to share").post()
      case .failed(let message):
        AccessibilityNotification.Announcement("The album wasn't exported. \(message)").post()
      case .choosing, .exporting: break
      }
    }
  }
}

// MARK: - Viewer

private struct Viewer: View {
  let store: StoreOf<ExportFeature>

  var body: some View {
    let index = store.shownIndex ?? 0
    VStack(spacing: 0) {
      if let item = store.items.indices.contains(index) ? store.items[index] : nil {
        PhotoView(
          item.photo.resized(to: .screen)
        )
        .aspectRatio(item.aspectRatio, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
        .accessibilityHidden(true)
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          VStack(alignment: .leading, spacing: 2) {
            Text(item.title).font(.headline)
            Text(item.dateText).font(.caption).foregroundStyle(Palette.secondaryText)
          }
          .lineLimit(1)
          Spacer(minLength: 0)
          Text("\(index + 1) / \(store.items.count)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(Palette.secondaryText)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .accessibilityHidden(true)
      }
      Filmstrip(items: store.items, index: index, exported: exported) {
        store.send(.skimmed(to: $0))
      }
      .frame(height: 52)
      .padding(.horizontal, 16)
      .padding(.bottom, 16)
      .disabled(store.isExporting)
    }
    .background(Palette.surround)
  }

  /// How many photos are in the archive already, or `nil` when none is being written.
  private var exported: Int? {
    guard case .exporting(let progress) = store.status else { return nil }
    return progress?.finishedPhotos ?? 0
  }
}

/// Every photo in a row. Sliding a finger over it runs through the album.
private struct Filmstrip: View {
  let items: [TimelineItem]
  let index: Int
  let exported: Int?
  let show: (TimelineItem.ID) -> Void

  var body: some View {
    GeometryReader { geometry in
      let size = geometry.size
      // A long album shows only some of its photos, so each stays large enough to recognize.
      let count = min(items.count, max(1, Int(size.width / 34)))
      let cell = size.width / Double(max(count, 1))
      ZStack(alignment: .leading) {
        HStack(spacing: 0) {
          ForEach(0..<count, id: \.self) { place in
            let item = place * items.count / count
            PhotoView(items[item].photo)
              .frame(width: cell - 1, height: size.height)
              .clipped()
              .opacity(exported.map { item < $0 ? 1 : 0.3 } ?? 1)
              .frame(width: cell)
          }
        }
        .clipShape(.rect(cornerRadius: 4))
        Playhead()
          .frame(width: 10, height: size.height + 14)
          .offset(x: (Double(index) + 0.5) / Double(max(items.count, 1)) * size.width - 5)
      }
      .frame(height: size.height)
      .contentShape(.rect)
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { drag in
          show(items[item(at: drag.location.x / size.width)].id)
        })
    }
    .motion(.snappy(duration: 0.2), value: index)
    .animation(.easeOut(duration: 0.3), value: exported)
    .sensoryFeedback(.selection, trigger: index) { _, _ in exported == nil }
    .accessibilityElement()
    .accessibilityLabel("Photos in the export")
    .accessibilityValue(
      items.indices.contains(index)
        ? "\(items[index].title), \(index + 1) of \(items.count). \(items[index].dateText)" : ""
    )
    .accessibilityAdjustableAction { direction in
      let next = direction == .increment ? index + 1 : index - 1
      if items.indices.contains(next) { show(items[next].id) }
    }
  }

  private func item(at share: Double) -> Int {
    min(items.count - 1, max(0, Int(share * Double(items.count))))
  }
}

private struct Playhead: View {
  var body: some View {
    ZStack(alignment: .top) {
      Rectangle().fill(Palette.selection).frame(width: 2)
      Path { path in
        path.addLines([.init(x: 0, y: 0), .init(x: 10, y: 0), .init(x: 5, y: 7)])
        path.closeSubpath()
      }
      .fill(Palette.selection)
    }
    .allowsHitTesting(false)
  }
}

// MARK: - Settings

private struct Settings: View {
  @Bindable var store: StoreOf<ExportFeature>

  var body: some View {
    let accounts = store.items.map(\.accountCount).reduce(0, +)
    VStack(alignment: .leading, spacing: 22) {
      VStack(alignment: .leading, spacing: 8) {
        Text("Photo size").font(.headline)
        Picker("Photo size", selection: $store.options.photoSize) {
          Text("Full").tag(ExportOptions.PhotoSize.full)
          Text("Small").tag(ExportOptions.PhotoSize.small)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        Text(
          store.options.photoSize == .full
            ? "As large as the page allows" : "Up to 2,000 pixels, easier to send"
        )
        .font(.subheadline)
        .foregroundStyle(Palette.secondaryText)
      }
      Toggle(isOn: $store.options.includesPages) {
        VStack(alignment: .leading, spacing: 2) {
          Text("^[\(store.pageCount) album page](inflect: true)").font(.headline)
          Text("As stored in Viso, without the location")
            .font(.subheadline).foregroundStyle(Palette.secondaryText)
        }
      }
      .tint(Palette.selection)
      Rectangle().fill(Palette.separator).frame(height: 1)
      Row(
        symbol: "photo", title: "^[\(store.items.count) photo](inflect: true)",
        detail: "Cut out and straightened")
      Row(
        symbol: "quote.opening", title: "^[\(accounts) memory](inflect: true)",
        detail: "Everyone's version, with dates as uncertain as they gave them")
      Row(
        symbol: "globe", title: "A web page", detail: "Opens offline in a browser, without Viso")
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .disabled(store.isExporting)
  }
}

private struct Row: View {
  let symbol: String
  let title: LocalizedStringKey
  let detail: LocalizedStringKey
  @ScaledMetric private var iconWidth = 26.0

  var body: some View {
    Label {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.headline)
        Text(detail).font(.subheadline).foregroundStyle(Palette.secondaryText)
      }
    } icon: {
      Image(systemName: symbol).foregroundStyle(Palette.secondaryText)
        // Symbols differ in width, and the text beside them should line up.
        .frame(width: iconWidth)
    }
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Bar

/// What happens with the archive now, and the one button for the next step.
private struct ExportBar: View {
  let store: StoreOf<ExportFeature>
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
      : AnyLayout(HStackLayout(spacing: 16))
    VStack(spacing: 0) {
      Rectangle().fill(Palette.separator).frame(height: 1)
        .overlay(alignment: .leading) { bar }
      layout {
        status.frame(maxWidth: .infinity, alignment: .leading)
        button.controlSize(.large)
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 14)
    }
    .background(Palette.pane)
    .motion(.snappy, value: step)
  }

  /// Changes between the steps of an export, but not with every photo.
  private var step: Int {
    switch store.status {
    case .choosing: 0
    case .exporting: 1
    case .ready: 2
    case .failed: 3
    }
  }

  private var progress: ExportProgress? {
    if case .exporting(let progress) = store.status { progress } else { nil }
  }

  /// The line above the bar fills up as the archive grows.
  @ViewBuilder private var bar: some View {
    if store.isExporting {
      GeometryReader { geometry in
        Rectangle().fill(Palette.selection)
          .frame(width: geometry.size.width * (progress?.fraction ?? 0), height: 3)
      }
      .frame(height: 3)
      .motion(.easeOut(duration: 0.2), value: progress)
      .accessibilityHidden(true)
    }
  }

  @ViewBuilder private var status: some View {
    switch store.status {
    case .choosing:
      Line(title: "Zip archive", detail: "Nothing leaves this device until you share it")
    case .exporting(let progress):
      Line(
        title: "\(Int((progress?.fraction ?? 0) * 100))%",
        detail: progress.map {
          $0.photo == nil
            ? "Packing the archive"
            : "Cutting out photo \($0.finishedPhotos + 1) of \($0.photoCount)"
        } ?? "Reading the album"
      )
      .monospacedDigit()
    case .ready(let file):
      HStack(spacing: 10) {
        Image(systemName: "checkmark.circle.fill").font(.title2)
          .foregroundStyle(Palette.selection)
          .transition(.scale.combined(with: .opacity))
          .accessibilityHidden(true)
        Line(
          title: file.url.lastPathComponent,
          detail: Int64(file.byteCount).formatted(.byteCount(style: .file)))
      }
    case .failed(let message):
      Line(title: "The album wasn't exported", detail: message)
    }
  }

  @ViewBuilder private var button: some View {
    switch store.status {
    case .choosing:
      prominent(Button("Export") { store.send(.exportTapped) })
    case .exporting:
      Button("Cancel") { store.send(.cancelTapped) }.buttonStyle(.glass)
    case .ready(let file):
      prominent(ShareLink("Share", item: file.url))
    case .failed:
      prominent(Button("Try again") { store.send(.exportTapped) })
    }
  }

  private func prominent(_ button: some View) -> some View {
    button.buttonStyle(.glassProminent).tint(Palette.selection)
      .foregroundStyle(Palette.onSelection)
  }
}

private struct Line: View {
  let title: String
  let detail: String

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title).font(.headline)
      Text(detail).font(.subheadline).foregroundStyle(Palette.secondaryText)
    }
    .accessibilityElement(children: .combine)
  }
}
