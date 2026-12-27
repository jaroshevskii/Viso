import SwiftUI
import VisoCore

/// The outline of a print, drawn like a pen stroke when it appears.
package struct DrawnOutline: View {
  private let outline: Quad
  private let geometry: PageGeometry
  private let color: AnyShapeStyle
  private let lineWidth: Double
  private let order: Int
  @State private var isDrawn = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// - Parameter order: The print's place on the page. Outlines are drawn one after another.
  package init(
    _ outline: Quad, in geometry: PageGeometry, color: some ShapeStyle, lineWidth: Double,
    order: Int
  ) {
    self.outline = outline
    self.geometry = geometry
    self.color = AnyShapeStyle(color)
    self.lineWidth = lineWidth
    self.order = order
  }

  package var body: some View {
    let bounds = geometry.bounds(of: outline)
    let line = OutlineShape(outline, in: geometry).trim(from: 0, to: isDrawn ? 1 : 0)
    ZStack {
      // The dark line keeps the outline visible on light paper.
      line.stroke(.black.opacity(0.45), lineWidth: lineWidth + 2)
      line.stroke(color, lineWidth: lineWidth)
    }
    .frame(width: bounds.width, height: bounds.height)
    .onAppear {
      // Even a page full of prints is outlined in about a second.
      let pen = Animation.easeOut(duration: 0.5).delay(min(0.5, Double(order) * 0.07))
      withAnimation(reduceMotion ? nil : pen) { isDrawn = true }
    }
  }
}
