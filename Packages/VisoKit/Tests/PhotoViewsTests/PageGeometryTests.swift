import CoreGraphics
import PhotoViews
import Testing
import VisoCore

@Suite struct PageGeometryTests {
  @Test func wholePageIsCenteredAndFits() {
    let geometry = PageGeometry(pageAspectRatio: 2, in: CGSize(width: 400, height: 400))
    #expect(geometry.pageFrame == CGRect(x: 0, y: 100, width: 400, height: 200))
  }

  @Test func zoomedRegionFillsTheView() {
    let region = CGRect(x: 0.5, y: 0, width: 0.25, height: 0.5)
    let geometry = PageGeometry(
      pageAspectRatio: 2, region: region, in: CGSize(width: 100, height: 100))
    #expect(geometry.viewPoint(.init(x: 0.5, y: 0)) == .zero)
    #expect(geometry.viewPoint(.init(x: 0.75, y: 0.5)) == CGPoint(x: 100, y: 100))
  }

  @Test func pointsConvertBothWays() {
    let geometry = PageGeometry(
      pageAspectRatio: 1.4, region: CGRect(x: 0.2, y: 0.1, width: 0.3, height: 0.4),
      in: CGSize(width: 393, height: 500))
    let point = Quad.Point(x: 0.37, y: 0.22)
    let back = geometry.pagePoint(geometry.viewPoint(point))
    #expect(abs(back.x - point.x) < 1e-9)
    #expect(abs(back.y - point.y) < 1e-9)
  }
}
