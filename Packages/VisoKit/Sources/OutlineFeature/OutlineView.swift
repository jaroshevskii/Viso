import ComposableArchitecture
import DesignSystem
import PhotoViews
import SwiftUI
import VisoCore

package struct OutlineView: View {
  @Bindable private var store: StoreOf<OutlineFeature>

  package init(store: StoreOf<OutlineFeature>) {
    self.store = store
  }

  package var body: some View {
    VStack(spacing: 0) {
      Text("Drag the corners to the edges of the photo")
        .font(.subheadline)
        .foregroundStyle(Palette.text)
        .multilineTextAlignment(.center)
        .padding(12)
      PageCanvas(store.page, region: store.region) { geometry in
        Outline(outline: store.outline, geometry: geometry)
        ForEach(Quad.Corner.allCases, id: \.self) { corner in
          CornerHandle(corner: corner, position: store.outline[corner], geometry: geometry) {
            store.send(.cornerMoved(corner, to: $0))
          } release: {
            store.send(.cornerReleased, animation: .default)
          }
        }
      }
      .padding(.horizontal, 12)
      HStack {
        Button("Cancel") { store.send(.cancelTapped) }.buttonStyle(.glass)
        Spacer()
        Button("Save outline") { store.send(.saveTapped) }
          .buttonStyle(.glassProminent)
          .tint(Palette.selection)
          .foregroundStyle(Palette.onSelection)
      }
      .controlSize(.large)
      .padding(16)
    }
    .background(Palette.surround)
    .alert($store.scope(\.alert, action: \.alert))
  }
}

private struct Outline: View {
  let outline: Quad
  let geometry: PageGeometry

  var body: some View {
    let bounds = geometry.bounds(of: outline)
    let shape = OutlineShape(outline, in: geometry)
    ZStack {
      shape.stroke(.black.opacity(0.5), lineWidth: 4)
      shape.stroke(Palette.selection, lineWidth: 2)
    }
    .frame(width: bounds.width, height: bounds.height)
    .offset(x: bounds.minX, y: bounds.minY)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

private struct CornerHandle: View {
  let corner: Quad.Corner
  let position: Quad.Point
  let geometry: PageGeometry
  let move: (Quad.Point) -> Void
  let release: () -> Void

  /// Where the corner was when the finger came down. The finger rarely hits the exact corner, so
  /// the corner follows its movement, not its position.
  @GestureState private var start: CGPoint?

  private static let size = 48.0

  var body: some View {
    let center = geometry.viewPoint(position)
    Circle()
      .strokeBorder(.white, lineWidth: 2)
      .background(Circle().fill(.black.opacity(0.25)))
      .frame(width: 26, height: 26)
      .shadow(radius: 2)
      .frame(width: Self.size, height: Self.size)
      .contentShape(.rect)
      .offset(x: center.x - Self.size / 2, y: center.y - Self.size / 2)
      .gesture(
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
          .updating($start) { _, start, _ in start = start ?? center }
          .onChanged { drag in
            let from = start ?? center
            move(
              geometry.pagePoint(
                CGPoint(x: from.x + drag.translation.width, y: from.y + drag.translation.height)))
          }
          .onEnded { _ in release() }
      )
      .accessibilityElement()
      .accessibilityLabel(corner.label)
      .accessibilityValue(
        "\(Int((position.x * 100).rounded())) percent across, \(Int((position.y * 100).rounded())) percent down"
      )
      .accessibilityActions {
        nudge("Move left", x: -1, y: 0)
        nudge("Move right", x: 1, y: 0)
        nudge("Move up", x: 0, y: -1)
        nudge("Move down", x: 0, y: 1)
      }
  }

  /// One percent of the page at a time.
  private func nudge(_ name: String, x: Double, y: Double) -> some View {
    Button(name) {
      move(.init(x: position.x + x / 100, y: position.y + y / 100))
      release()
    }
  }
}

extension Quad.Corner {
  fileprivate var label: String {
    switch self {
    case .topLeft: "Top left corner"
    case .topRight: "Top right corner"
    case .bottomRight: "Bottom right corner"
    case .bottomLeft: "Bottom left corner"
    }
  }
}
