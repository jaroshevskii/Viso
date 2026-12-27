import CoreGraphics
import VisoCore

/// Places a page in a view and converts between points on the page and points in the view.
package struct PageGeometry: Hashable, Sendable {
  /// Where the whole page lies. It can reach outside the view when zoomed in.
  package let pageFrame: CGRect

  /// - Parameter region: The part of the page to show, as large as fits.
  package init(
    pageAspectRatio: Double, region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
    in size: CGSize
  ) {
    let width = min(size.width / region.width, size.height * pageAspectRatio / region.height)
    let height = width / pageAspectRatio
    pageFrame = CGRect(
      x: size.width / 2 - region.midX * width, y: size.height / 2 - region.midY * height,
      width: width, height: height)
  }

  package func viewPoint(_ point: Quad.Point) -> CGPoint {
    CGPoint(
      x: pageFrame.minX + point.x * pageFrame.width,
      y: pageFrame.minY + point.y * pageFrame.height)
  }

  package func pagePoint(_ point: CGPoint) -> Quad.Point {
    Quad.Point(
      x: (point.x - pageFrame.minX) / pageFrame.width,
      y: (point.y - pageFrame.minY) / pageFrame.height)
  }

  /// The smallest upright rectangle around an outline, in the view.
  package func bounds(of outline: Quad) -> CGRect {
    let points = outline.corners.map(viewPoint)
    let (x, y) = (points.map(\.x), points.map(\.y))
    return CGRect(
      x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
  }
}
