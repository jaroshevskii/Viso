import CryptoKit
import Dependencies
import DependenciesMacros
import Foundation
import ImageIO

/// Keeps page images as files named by their contents, so the same page is stored once.
@DependencyClient
package struct PhotoStore: Sendable {
  /// Stores an image without its GPS position.
  package var save: @Sendable (_ image: Data) async throws -> StoredPhoto
  package var url: @Sendable (_ name: String) -> URL = { URL(filePath: "/missing/\($0)") }
  /// Deletes every other stored file. Don't call it while pages are being added: their files are
  /// saved before the database mentions them.
  package var removeAll: @Sendable (_ except: Set<String>) async throws -> Void
}

package struct StoredPhoto: Hashable, Sendable {
  package let name: String
  /// The upright image's width divided by its height.
  package let aspectRatio: Double

  package init(name: String, aspectRatio: Double) {
    self.name = name
    self.aspectRatio = aspectRatio
  }
}

package enum PhotoStoreError: LocalizedError, Equatable {
  case notAnImage
  /// The image says where it was taken, and that can't be taken out.
  case locationNotRemoved

  package var errorDescription: String? {
    switch self {
    case .notAnImage: "A page's picture is missing or can't be read."
    case .locationNotRemoved: "The place where a picture was taken couldn't be removed from it."
    }
  }
}

extension PhotoStore {
  package static func files(in directory: URL) -> PhotoStore {
    PhotoStore(
      save: { data in
        let image = try withoutLocation(data)
        let name = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: name)
        if !FileManager.default.fileExists(atPath: file.path) {
          try image.write(to: file, options: .atomic)
        }
        return StoredPhoto(name: name, aspectRatio: try aspectRatio(of: image))
      },
      url: { directory.appending(path: $0) },
      removeAll: { kept in
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        for file in try FileManager.default.contentsOfDirectory(
          at: directory, includingPropertiesForKeys: nil)
        where !kept.contains(file.lastPathComponent) {
          try FileManager.default.removeItem(at: file)
        }
      })
  }

  /// Returns the image without GPS metadata in any of its pictures, or throws.
  private static func withoutLocation(_ data: Data) throws -> Data {
    guard
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceGetType(source) != nil, CGImageSourceGetCount(source) > 0
    else { throw PhotoStoreError.notAnImage }
    guard hasLocation(source) else { return data }

    // ImageIO reports success even when it leaves the position in, as it does for PNG, so each
    // result is checked.
    for attempt in [copyWithoutLocation, rewriteWithoutLocation] {
      if let result = attempt(source),
        let copy = CGImageSourceCreateWithData(result as CFData, nil), !hasLocation(copy)
      {
        return result
      }
    }
    throw PhotoStoreError.locationNotRemoved
  }

  private static func aspectRatio(of image: Data) throws -> Double {
    guard
      let source = CGImageSourceCreateWithData(image as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Double,
      let height = properties[kCGImagePropertyPixelHeight] as? Double
    else { throw PhotoStoreError.notAnImage }
    // Orientations 5 to 8 lie on their side.
    let isOnItsSide = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
    return isOnItsSide ? height / width : width / height
  }

  private static func hasLocation(_ source: CGImageSource) -> Bool {
    (0..<CGImageSourceGetCount(source)).contains { index in
      let properties =
        CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
      return properties?[kCGImagePropertyGPSDictionary] != nil
    }
  }

  /// Copies the compressed picture as it is. Works for JPEG and HEIC.
  ///
  /// With several pictures ImageIO gives all of them the metadata of the first, so they are
  /// rewritten instead.
  private static func copyWithoutLocation(_ source: CGImageSource) -> Data? {
    guard CGImageSourceGetCount(source) == 1 else { return nil }
    // Without the first option ImageIO drops everything else too, the orientation included, and
    // still reports success.
    let options =
      [
        kCGImageDestinationMetadata: CGImageSourceCopyMetadataAtIndex(source, 0, nil)
          ?? CGImageMetadataCreateMutable(),
        kCGImageMetadataShouldExcludeGPS: true,
      ] as CFDictionary
    return write(source) { CGImageDestinationCopyImageSource($0, source, options, nil) }
  }

  /// Compresses the pictures again, at the highest quality.
  private static func rewriteWithoutLocation(_ source: CGImageSource) -> Data? {
    let options =
      [
        kCGImagePropertyGPSDictionary: kCFNull!,
        kCGImageDestinationLossyCompressionQuality: 1,
      ] as CFDictionary
    return write(source) { destination in
      for index in 0..<CGImageSourceGetCount(source) {
        CGImageDestinationAddImageFromSource(destination, source, index, options)
      }
      return CGImageDestinationFinalize(destination)
    }
  }

  private static func write(
    _ source: CGImageSource, _ body: (CGImageDestination) -> Bool
  ) -> Data? {
    let output = NSMutableData()
    guard
      let type = CGImageSourceGetType(source),
      let destination = CGImageDestinationCreateWithData(
        output, type, CGImageSourceGetCount(source), nil)
    else { return nil }
    return body(destination) ? output as Data : nil
  }
}

extension PhotoStore: DependencyKey {
  package static let liveValue = PhotoStore.files(
    in: .applicationSupportDirectory.appending(path: "Photos", directoryHint: .isDirectory))
}

extension PhotoStore: TestDependencyKey {
  package static let testValue = PhotoStore()
}

extension DependencyValues {
  package var photoStore: PhotoStore {
    get { self[PhotoStore.self] }
    set { self[PhotoStore.self] = newValue }
  }
}
