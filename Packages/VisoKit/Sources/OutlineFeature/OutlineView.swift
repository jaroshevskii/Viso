import ComposableArchitecture
import DesignSystem
import Persistence
import PhotoViews
import SwiftUI
import VisoCore

package struct OutlineView: View {
  @Bindable private var store: StoreOf<OutlineFeature>
  /// The corner under the finger.
  @State private var held: Quad.Corner?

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
        Surroundings(outline: store.outline, geometry: geometry)
        Outline(outline: store.outline, geometry: geometry)
        ForEach(Quad.Corner.allCases, id: \.self) { corner in
          CornerHandle(
            corner: corner, position: store.outline[corner], geometry: geometry, held: $held
          ) {
            store.send(.cornerMoved(corner, to: $0))
          } release: {
            store.send(.cornerReleased, animation: .default)
          }
        }
        if let held {
          Loupe(page: store.page, outline: store.outline, corner: held, geometry: geometry)
        }
      }
      .sensoryFeedback(.impact(weight: .light), trigger: held)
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

/// Darkens what won't be part of the photo.
private struct Surroundings: View {
  let outline: Quad
  let geometry: PageGeometry

  var body: some View {
    Path { path in
      path.addRect(geometry.pageFrame)
      path.addLines(outline.corners.map(geometry.viewPoint))
      path.closeSubpath()
    }
    .fill(.black.opacity(0.25), style: FillStyle(eoFill: true))
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Shows the corner the finger covers, larger and next to it.
private struct Loupe: View {
  let page: Page
  let outline: Quad
  let corner: Quad.Corner
  let geometry: PageGeometry

  private static let size = 124.0
  private static let zoom = 2.5

  var body: some View {
    GeometryReader { canvas in
      glass
        .offset(
          x: min(max(center.x - Self.size / 2, 4), max(4, canvas.size.width - Self.size - 4)),
          y: center.y + distance)
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private var glass: some View {
    let frame = geometry.pageFrame
    let middle = Self.size / 2
    return ZStack(alignment: .topLeading) {
      Rectangle().fill(Palette.surround)
      PhotoView(Photo(imageName: page.imageName, size: .screen))
        .frame(width: frame.width * Self.zoom, height: frame.height * Self.zoom)
        .offset(
          x: middle - (center.x - frame.minX) * Self.zoom,
          y: middle - (center.y - frame.minY) * Self.zoom)
      Path { path in
        path.addLines(enlargedCorners)
        path.closeSubpath()
      }
      .stroke(Palette.selection, lineWidth: 2)
    }
    .frame(width: Self.size, height: Self.size, alignment: .topLeading)
    .clipShape(.circle)
    .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
    .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
  }

  private var center: CGPoint { geometry.viewPoint(outline[corner]) }

  private var enlargedCorners: [CGPoint] {
    outline.corners.map { corner in
      let point = geometry.viewPoint(corner)
      return CGPoint(
        x: Self.size / 2 + (point.x - center.x) * Self.zoom,
        y: Self.size / 2 + (point.y - center.y) * Self.zoom)
    }
  }

  /// Above the finger, or below it where there is no room.
  private var distance: Double { center.y > Self.size + 40 ? -Self.size - 34 : 34 }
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
  @Binding var held: Quad.Corner?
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
            held = corner
            let from = start ?? center
            move(
              geometry.pagePoint(
                CGPoint(x: from.x + drag.translation.width, y: from.y + drag.translation.height)))
          }
          .onEnded { _ in release() }
      )
      // The system can end a drag without a word, for example for a call.
      .onChange(of: start == nil) { _, isOver in if isOver, held == corner { held = nil } }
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
