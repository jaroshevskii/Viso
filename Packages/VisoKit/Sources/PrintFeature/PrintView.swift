import ComposableArchitecture
import DesignSystem
import Persistence
import PhotoViews
import SwiftUI
import Timeline
import VisoCore

/// A photo and its accounts, as a screen on iPhone and as a pane on iPad.
package struct PrintView: View {
  package enum Style {
    case screen, pane
  }

  @Bindable private var store: StoreOf<PrintFeature>
  private let style: Style

  package init(store: StoreOf<PrintFeature>, style: Style) {
    self.store = store
    self.style = style
  }

  package var body: some View {
    Group {
      if let error = store.$details.loadError {
        ReadErrorView(error)
      } else if let details = store.details {
        PrintContent(details: details, style: style, store: store)
      } else {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .background(Palette.pane)
    .sheet(item: $store.scope(\.newAccount, action: \.newAccount)) { store in
      AccountFormView(store: store)
    }
    .alert($store.scope(\.alert, action: \.alert))
    .alert("Name this photo", isPresented: $store.isRenaming) {
      TextField("Name", text: $store.title)
      Button("Save") { store.send(.renameConfirmed) }
      Button("Cancel", role: .cancel) {}
    }
  }
}

private struct PrintContent: View {
  let details: PrintDetails
  let style: PrintView.Style
  let store: StoreOf<PrintFeature>
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let item = details.timelineItem
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        PrintImage(details: details, maxHeight: style == .screen ? 320 : 140)
        VStack(alignment: .leading, spacing: 20) {
          if style == .pane {
            HStack(alignment: .firstTextBaseline) {
              Text(item.title).font(.title2.weight(.semibold))
              Spacer()
              PrintMenu(store: store)
            }
          }
          if !details.print.caption.isEmpty {
            Text("Written in the album: \(details.print.caption)")
              .font(.subheadline)
              .foregroundStyle(Palette.secondaryText)
          }
          Verdict(details: details, item: item)
          if !item.marks.isEmpty {
            DateRuler(item.marks, axis: TimelineAxis(item.marks.map(\.date)))
          }
          ForEach(Array(details.accounts.enumerated()), id: \.element.id) { index, account in
            AccountRow(
              account: account, color: Palette.account(index),
              isSettled: account.id == details.print.settledAccountID
            ) {
              store.send(.deleteAccountTapped(account))
            }
          }
          if typeSize.isAccessibilitySize {
            // Floating buttons this large would cover the text.
            AddMemoryButton(store: store)
            SettleMenu(details: details, store: store)
          }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 24)
      }
    }
    .foregroundStyle(Palette.text)
    .safeAreaBar(edge: .bottom) {
      if !typeSize.isAccessibilitySize {
        GlassEffectContainer {
          HStack {
            AddMemoryButton(store: store)
            Spacer()
            SettleMenu(details: details, store: store)
          }
        }
        .controlSize(.large)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
      }
    }
    .modifier(ScreenBar(title: item.title, store: store, isShown: style == .screen))
  }
}

/// The title and menu in the navigation bar. A pane leaves the bar to the album.
private struct ScreenBar: ViewModifier {
  let title: String
  let store: StoreOf<PrintFeature>
  let isShown: Bool

  func body(content: Content) -> some View {
    if isShown {
      content
        .navigationTitle(title)
        .inlineTitle()
        .toolbar { ToolbarItem(placement: .primaryAction) { PrintMenu(store: store) } }
    } else {
      content
    }
  }
}

private struct PrintImage: View {
  let details: PrintDetails
  let maxHeight: Double

  var body: some View {
    PhotoView(
      Photo(imageName: details.page.imageName, outline: details.print.outline, size: .screen)
    )
    .aspectRatio(
      details.print.outline.aspectRatio(onPage: details.page.aspectRatio), contentMode: .fit
    )
    .frame(maxWidth: .infinity, maxHeight: maxHeight)
    .background(Palette.surround)
    .accessibilityElement()
    .accessibilityLabel("Photo: \(details.print.displayTitle)")
    .accessibilityAddTraits(.isImage)
  }
}

/// What the dates add up to, in one line.
private struct Verdict: View {
  let details: PrintDetails
  let item: TimelineItem

  var body: some View {
    let settled = details.accounts.first { $0.id == details.print.settledAccountID }
    if let settled, let date = settled.date {
      VStack(alignment: .leading, spacing: 4) {
        Text(date.text).font(.title3.weight(.semibold))
        Text(
          item.comparison.isConflict
            ? "Settled on what \(settled.author) said. The other accounts are kept."
            : "Settled on what \(settled.author) said."
        )
        .font(.subheadline)
        .foregroundStyle(Palette.secondaryText)
      }
    } else {
      Text(item.comparison.text)
        .font(.title3.weight(.semibold))
        .foregroundStyle(item.comparison.isConflict ? Palette.selection : Palette.text)
    }
  }
}

private struct AccountRow: View {
  let account: Account
  let color: AdaptiveColor
  let isSettled: Bool
  let delete: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4)
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(account.date?.text ?? "No date").font(.headline)
          if isSettled {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(Palette.selection)
              .accessibilityLabel("Settled")
          }
        }
        if !account.statement.isEmpty {
          Text(account.statement).font(.subheadline)
        }
        Text(account.relation.isEmpty ? account.author : "\(account.author), \(account.relation)")
          .font(.caption)
          .foregroundStyle(Palette.secondaryText)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(.rect)
    .contextMenu { Button("Delete", systemImage: "trash", role: .destructive, action: delete) }
    .accessibilityElement(children: .combine)
    .accessibilityAction(named: "Delete", delete)
  }
}

private struct AddMemoryButton: View {
  let store: StoreOf<PrintFeature>

  var body: some View {
    Button("Add memory") { store.send(.addMemoryTapped) }.buttonStyle(.glass)
  }
}

private struct SettleMenu: View {
  let details: PrintDetails
  let store: StoreOf<PrintFeature>

  var body: some View {
    let dated = details.accounts.filter { $0.date != nil }
    Menu {
      ForEach(dated) { account in
        Button {
          store.send(.settleTapped(account.id))
        } label: {
          Text(account.date?.text ?? "")
          Text(account.author)
        }
      }
      if details.print.settledAccountID != nil {
        Divider()
        Button("Leave the date open") { store.send(.settleTapped(nil)) }
      }
    } label: {
      Text(details.print.settledAccountID == nil ? "Settle date" : "Change date")
        .foregroundStyle(dated.isEmpty ? Palette.secondaryText : Palette.onSelection)
    }
    .buttonStyle(.glassProminent)
    .menuOrder(.fixed)
    .tint(Palette.selection)
    .disabled(dated.isEmpty)
  }
}

private struct PrintMenu: View {
  let store: StoreOf<PrintFeature>

  var body: some View {
    Menu("More", systemImage: "ellipsis") {
      Button("Rename", systemImage: "pencil") { store.send(.renameTapped) }
      Button("Adjust corners", systemImage: "crop") { store.send(.editOutlineTapped) }
      Button("Remove photo", systemImage: "trash", role: .destructive) {
        store.send(.deletePhotoTapped)
      }
    }
    .labelStyle(.iconOnly)
  }
}
