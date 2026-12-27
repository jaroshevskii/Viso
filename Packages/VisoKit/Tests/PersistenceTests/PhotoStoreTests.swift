import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Persistence

@Suite struct PhotoStoreTests {
  private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
  private var store: PhotoStore { .files(in: directory) }

  @Test func sameImageIsStoredOnce() async throws {
    let image = try jpeg()
    let first = try await store.save(image)
    let second = try await store.save(image)
    #expect(first == second)
    #expect(try files() == [first.name])
    #expect(try Data(contentsOf: store.url(first.name)) == image)
  }

  @Test(arguments: [UTType.jpeg, .heic, .png, .tiff])
  func positionIsRemovedAndTheRestKept(type: UTType) async throws {
    let image = try image(
      type,
      properties: [
        kCGImagePropertyGPSDictionary: [
          kCGImagePropertyGPSLatitude: 50.45, kCGImagePropertyGPSLatitudeRef: "N",
        ],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "Anna"],
        kCGImagePropertyOrientation: 6,
      ])
    #expect(try properties(image)[kCGImagePropertyGPSDictionary] != nil)

    let saved = try Data(contentsOf: store.url(try await store.save(image).name))
    let kept = try properties(saved)
    #expect(kept[kCGImagePropertyGPSDictionary] == nil)
    let tiff = kept[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
    #expect(tiff?[kCGImagePropertyTIFFArtist] as? String == "Anna")
    #expect(kept[kCGImagePropertyOrientation] as? Int == 6)
  }

  @Test func positionOfALaterPictureIsRemoved() async throws {
    let gps = [
      kCGImagePropertyGPSDictionary: [
        kCGImagePropertyGPSLatitude: 50.45, kCGImagePropertyGPSLatitudeRef: "N",
      ]
    ]
    let image = try image(.tiff, pictures: [[:], gps])
    #expect(try properties(image, at: 1)[kCGImagePropertyGPSDictionary] != nil)

    let saved = try Data(contentsOf: store.url(try await store.save(image).name))
    #expect(try properties(saved, at: 1)[kCGImagePropertyGPSDictionary] == nil)
  }

  @Test(arguments: [(1, 2.0), (3, 2.0), (6, 0.5), (8, 0.5)])
  func shapeIsThatOfTheUprightImage(orientation: Int, aspectRatio: Double) async throws {
    let image = try image(
      .jpeg, width: 128, pictures: [[kCGImagePropertyOrientation: orientation]])
    #expect(try await store.save(image).aspectRatio == aspectRatio)
  }

  @Test func eachPictureKeepsItsOwnMetadata() async throws {
    let gps =
      [kCGImagePropertyGPSLatitude: 50.45, kCGImagePropertyGPSLatitudeRef: "N"] as CFDictionary
    let image = try image(
      .heic,
      pictures: ["Front", "Back"].map {
        [
          kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: $0],
          kCGImagePropertyGPSDictionary: gps,
        ]
      })
    let saved = try Data(contentsOf: store.url(try await store.save(image).name))
    for (index, artist) in ["Front", "Back"].enumerated() {
      let kept = try properties(saved, at: index)
      let tiff = kept[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
      #expect(tiff?[kCGImagePropertyTIFFArtist] as? String == artist)
      #expect(kept[kCGImagePropertyGPSDictionary] == nil)
    }
  }

  @Test func textIsNotAnImage() async throws {
    await #expect(throws: PhotoStoreError.notAnImage) { try await store.save(Data("no".utf8)) }
  }

  @Test func removeAllKeepsTheNamedFiles() async throws {
    let kept = try await store.save(jpeg(gray: 0.2))
    _ = try await store.save(jpeg(gray: 0.8))
    try await store.removeAll([kept.name])
    #expect(try files() == [kept.name])
  }

  private func files() throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: directory.path)
  }

  private func jpeg(gray: Double = 0.5) throws -> Data {
    try image(.jpeg, gray: gray, properties: [:])
  }

  private func image(
    _ type: UTType, gray: Double = 0.5, properties: [CFString: Any]
  ) throws -> Data {
    try image(type, gray: gray, pictures: [properties])
  }

  /// An image file with one picture for each set of properties.
  private func image(
    _ type: UTType, gray: Double = 0.5, width: Int = 64, pictures: [[CFString: Any]]
  ) throws -> Data {
    let context = try #require(
      CGContext(
        data: nil, width: width, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(CGColor(gray: gray, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: 64))
    let picture = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(
      CGImageDestinationCreateWithData(
        data, type.identifier as CFString, pictures.count, nil))
    for properties in pictures {
      CGImageDestinationAddImage(destination, picture, properties as CFDictionary)
    }
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
  }

  private func properties(_ image: Data, at index: Int = 0) throws -> [CFString: Any] {
    let source = try #require(CGImageSourceCreateWithData(image as CFData, nil))
    return try #require(
      CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])
  }
}
