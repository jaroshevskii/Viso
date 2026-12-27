import CoreGraphics
import Dependencies
import DependenciesMacros
import Foundation
import VisoCore

/// Finds the prints on a photographed album page and cuts them out.
@DependencyClient
package struct PageScanner: Sendable {
  /// Outlines of the prints on a page, in reading order.
  ///
  /// Expect misses: on 24 archive pages about three prints in ten weren't found. The person can
  /// always add one or move a corner.
  package var findPrints: @Sendable (_ page: URL) async throws -> [Quad]

  /// The whole page, upright, no larger than `maxPixels` on its longer side.
  package var page: @Sendable (_ page: URL, _ maxPixels: Int) async throws -> CGImage

  /// One print, cut out along its outline and straightened, no larger than `maxPixels` on its
  /// longer side. The page file isn't changed.
  package var straighten:
    @Sendable (_ page: URL, _ outline: Quad, _ maxPixels: Int) async throws -> CGImage
}

package enum PageScannerError: Error, Equatable {
  /// The file isn't an image, or is damaged.
  case unreadablePage
  /// The outline can't be turned into a rectangle.
  case unusableOutline
}

extension PageScanner: DependencyKey {
  package static let liveValue = PageScanner(
    findPrints: { page in
      try await PrintFinder().prints(on: PageImage(contentsOf: page, maxPixels: 1500))
    },
    page: { page, maxPixels in try PageImage.decode(page, maxPixels: maxPixels) },
    straighten: { page, outline, maxPixels in
      try await Straightener.shared.straighten(page, outline: outline, maxPixels: maxPixels)
    }
  )
}

extension PageScanner: TestDependencyKey {
  package static let testValue = PageScanner()
}

extension DependencyValues {
  package var pageScanner: PageScanner {
    get { self[PageScanner.self] }
    set { self[PageScanner.self] = newValue }
  }
}
