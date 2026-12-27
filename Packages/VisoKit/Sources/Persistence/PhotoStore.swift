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
  /// Deletes every stored file whose name isn't in `names`.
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

package enum PhotoStoreError: Error, Equatable {
  case notAnImage
}

extension PhotoStore {
  package static func files(in directory: URL) -> PhotoStore {
    PhotoStore(
      save: { data in
        let (image, aspectRatio) = try prepare(data)
        let name = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: name)
        if !FileManager.default.fileExists(atPath: file.path) {
          try image.write(to: file, options: .atomic)
        }
        return StoredPhoto(name: name, aspectRatio: aspectRatio)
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

  /// Copies the image without decoding it, leaving out the GPS metadata.
  private static func prepare(_ data: Data) throws -> (Data, aspectRatio: Double) {
    guard
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      let type = CGImageSourceGetType(source), CGImageSourceGetCount(source) > 0
    else { throw PhotoStoreError.notAnImage }
    guard
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Double,
      let height = properties[kCGImagePropertyPixelHeight] as? Double
    else { throw PhotoStoreError.notAnImage }
    // Orientations 5 to 8 lie on their side.
    let isOnItsSide = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
    let aspectRatio = isOnItsSide ? height / width : width / height
    guard properties[kCGImagePropertyGPSDictionary] != nil else { return (data, aspectRatio) }

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil) else {
      throw PhotoStoreError.notAnImage
    }
    // Without the first option ImageIO drops everything else too, the orientation included, and
    // still reports success.
    let options =
      [
        kCGImageDestinationMetadata: CGImageSourceCopyMetadataAtIndex(source, 0, nil)
          ?? CGImageMetadataCreateMutable(),
        kCGImageMetadataShouldExcludeGPS: true,
      ] as CFDictionary
    guard CGImageDestinationCopyImageSource(destination, source, options, nil) else {
      throw PhotoStoreError.notAnImage
    }
    return (output as Data, aspectRatio)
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
