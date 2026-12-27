import CoreGraphics
import Foundation
import ImageIO

/// A decoded page and its raw colors.
struct PageImage {
  let image: CGImage
  let width: Int
  let height: Int
  /// Rows from the top, four bytes per pixel.
  private let pixels: [UInt8]

  init(contentsOf url: URL, maxPixels: Int) throws {
    try self.init(Self.decode(url, maxPixels: maxPixels))
  }

  /// Decodes a file upright and scaled down, without holding the full image in memory.
  static func decode(_ url: URL, maxPixels: Int) throws -> CGImage {
    let options =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: maxPixels,
      ] as CFDictionary
    guard
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    else { throw PageScannerError.unreadablePage }
    return image
  }

  init(_ image: CGImage) throws {
    self.image = image
    width = image.width
    height = image.height
    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let isDrawn = pixels.withUnsafeMutableBytes { bytes in
      guard
        let context = CGContext(
          data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
          bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
      else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      return true
    }
    guard isDrawn else { throw PageScannerError.unreadablePage }
    self.pixels = pixels
  }

  /// The color at a pixel position, or `nil` outside the page.
  func color(x: Double, y: Double) -> SIMD3<Float>? {
    guard x >= 0, y >= 0, x < Double(width), y < Double(height) else { return nil }
    let index = (Int(y) * width + Int(x)) * 4
    return SIMD3(Float(pixels[index]), Float(pixels[index + 1]), Float(pixels[index + 2]))
  }
}
