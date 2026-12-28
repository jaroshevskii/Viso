import AlbumExport
import ComposableArchitecture
import DesignSystem
import SwiftUI

package struct ExportView: View {
  let store: StoreOf<ExportFeature>

  package init(store: StoreOf<ExportFeature>) { self.store = store }

  package var body: some View {
    NavigationStack {
      ScrollView {
        switch store.status {
        case .preparing:
          ProgressView("Preparing the album…").frame(maxWidth: .infinity).padding(.top, 60)
        case .ready(let file):
          Contents(file: file)
        case .failed(let message):
          ContentUnavailableView {
            Label("The album wasn't exported", systemImage: "exclamationmark.triangle")
          } description: {
            Text(message)
          } actions: {
            Button("Try again") { store.send(.retryTapped) }
          }
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .navigationTitle("Export album")
      .inlineTitle()
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", systemImage: "xmark") { store.send(.closeTapped) }
        }
      }
    }
    .presentationBackground(Palette.pane)
    .task { await store.send(.task).finish() }
  }
}

private struct Contents: View {
  let file: ExportedFile

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      VStack(alignment: .leading, spacing: 4) {
        Text(file.url.lastPathComponent).font(.title3.weight(.semibold))
        Text(Int64(file.byteCount), format: .byteCount(style: .file))
          .foregroundStyle(Palette.secondaryText)
      }
      Row(
        symbol: "photo", title: "^[\(file.photoCount) photo](inflect: true)",
        detail: "Cut out and straightened")
      Row(
        symbol: "book.closed", title: "^[\(file.pageCount) album page](inflect: true)",
        detail: "As stored in Viso, without the location")
      Row(
        symbol: "quote.opening", title: "^[\(file.accountCount) memory](inflect: true)",
        detail: "Everyone's version, with dates as uncertain as they gave them")
      Row(
        symbol: "globe", title: "A web page", detail: "Opens offline in any browser, without Viso")
      ShareLink(item: file.url) {
        Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
      }
      .buttonStyle(.glassProminent)
      .tint(Palette.selection)
      .controlSize(.large)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(24)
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

#Preview {
  Color.clear.sheet(isPresented: .constant(true)) {
    ExportView(
      store: Store(initialState: ExportFeature.State(albumID: UUID())) {
        ExportFeature()
      } withDependencies: {
        $0.albumExporter.export = { _ in
          ExportedFile(
            url: URL(filePath: "/Sample album.zip"), pageCount: 2, photoCount: 9,
            accountCount: 10, byteCount: 5_400_000)
        }
      })
  }
}
