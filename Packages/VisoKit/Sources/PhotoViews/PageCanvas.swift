import Persistence
import SwiftUI
import VisoCore

/// A page fitted into the available space, with views placed on top of it.
package struct PageCanvas<Overlay: View>: View {
  private let page: Page
  private let region: CGRect
  private let overlay: (PageGeometry) -> Overlay

  package init(
    _ page: Page, region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
    @ViewBuilder overlay: @escaping (PageGeometry) -> Overlay
  ) {
    self.page = page
    self.region = region
    self.overlay = overlay
  }

  package var body: some View {
    GeometryReader { geometry in
      let place = PageGeometry(
        pageAspectRatio: page.aspectRatio, region: region, in: geometry.size)
      ZStack(alignment: .topLeading) {
        PhotoView(Photo(imageName: page.imageName, size: .screen))
          .frame(width: place.pageFrame.width, height: place.pageFrame.height)
          .offset(x: place.pageFrame.minX, y: place.pageFrame.minY)
          .accessibilityHidden(true)
        overlay(place)
      }
      .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
      .clipped()
    }
  }
}

/// An outline drawn inside its own bounds.
package struct OutlineShape: Shape {
  private let points: [CGPoint]

  package init(_ outline: Quad, in geometry: PageGeometry) {
    let bounds = geometry.bounds(of: outline)
    points = outline.corners.map {
      let point = geometry.viewPoint($0)
      return CGPoint(x: point.x - bounds.minX, y: point.y - bounds.minY)
    }
  }

  package func path(in rect: CGRect) -> Path {
    Path { path in
      path.addLines(points)
      path.closeSubpath()
    }
  }
}
