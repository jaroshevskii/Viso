import CoreGraphics
import Dependencies
import DependenciesMacros
import Foundation
import PageScanner
import Persistence
import SwiftUI
import VisoCore

/// Loads pages and straightened prints, keeping recent ones in memory.
@DependencyClient
package struct PhotoLoader: Sendable {
  package var image: @Sendable (Photo) async throws -> CGImage
  /// The image if it is in memory, so a view can show it in its first frame.
  package var cached: @Sendable (Photo) -> CGImage? = { _ in nil }
}

/// A stored page image, or one print on it, at a certain size.
package struct Photo: Hashable, Sendable {
  package enum Size: Int, Sendable {
    case thumbnail = 260
    case screen = 1800
  }

  package let imageName: String
  /// `nil` for the whole page.
  package let outline: Quad?
  package let size: Size

  package init(imageName: String, outline: Quad? = nil, size: Size) {
    self.imageName = imageName
    self.outline = outline
    self.size = size
  }

  package func resized(to size: Size) -> Photo {
    Photo(imageName: imageName, outline: outline, size: size)
  }
}

extension PhotoLoader: DependencyKey {
  package static var liveValue: PhotoLoader {
    let cache = PhotoCache()
    return PhotoLoader(image: { try await cache.image($0) }, cached: { cache.cached($0) })
  }
}

extension PhotoLoader: TestDependencyKey {
  package static let testValue = PhotoLoader()
}

extension DependencyValues {
  package var photoLoader: PhotoLoader {
    get { self[PhotoLoader.self] }
    set { self[PhotoLoader.self] = newValue }
  }
}

extension EnvironmentValues {
  /// Set once at the root from the dependency, because views are created outside the scope that
  /// tests and previews override dependencies in.
  @Entry package var photoLoader = PhotoLoader.testValue
}

private actor PhotoCache {
  private final class Key: NSObject {
    let photo: Photo
    init(_ photo: Photo) { self.photo = photo }
    override var hash: Int { photo.hashValue }
    override func isEqual(_ object: Any?) -> Bool { (object as? Key)?.photo == photo }
  }

  // NSCache empties itself when the system runs short of memory, and any thread may use it.
  private nonisolated(unsafe) let images = NSCache<Key, CGImage>()

  @Dependency(\.pageScanner) private var scanner
  @Dependency(\.photoStore) private var photoStore

  init() { images.totalCostLimit = 150_000_000 }

  nonisolated func cached(_ photo: Photo) -> CGImage? { images.object(forKey: Key(photo)) }

  func image(_ photo: Photo) async throws -> CGImage {
    if let image = cached(photo) { return image }
    let page = photoStore.url(photo.imageName)
    let image =
      if let outline = photo.outline {
        try await scanner.straighten(page, outline, photo.size.rawValue)
      } else {
        try await scanner.page(page, photo.size.rawValue)
      }
    images.setObject(image, forKey: Key(photo), cost: image.bytesPerRow * image.height)
    return image
  }
}
