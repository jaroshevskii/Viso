import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import VisoCore

/// Cuts prints out of pages. An actor, so only one full page is decoded at a time.
actor Straightener {
  static let shared = Straightener()

  private let context = CIContext()

  func straighten(_ page: URL, outline: Quad, maxPixels: Int) throws -> CGImage {
    // Someone running through an album asks for more photos than they stop at.
    try Task.checkCancellation()
    guard outline.isUsable else { throw PageScannerError.unusableOutline }
    guard let image = CIImage(contentsOf: page, options: [.applyOrientationProperty: true]) else {
      throw PageScannerError.unreadablePage
    }
    func point(_ corner: Quad.Corner) -> CGPoint {
      // Core Image's origin is at the bottom left.
      CGPoint(
        x: image.extent.minX + outline[corner].x * image.extent.width,
        y: image.extent.maxY - outline[corner].y * image.extent.height)
    }
    let filter = CIFilter.perspectiveCorrection()
    filter.inputImage = image
    filter.topLeft = point(.topLeft)
    filter.topRight = point(.topRight)
    filter.bottomRight = point(.bottomRight)
    filter.bottomLeft = point(.bottomLeft)

    guard let flat = filter.outputImage else { throw PageScannerError.unusableOutline }
    let scale = min(1, Double(maxPixels) / max(flat.extent.width, flat.extent.height))
    let scaled = flat.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    // The outermost pixels mix with the transparent surroundings.
    let bounds = scaled.extent.insetBy(dx: 1, dy: 1).integral.intersection(scaled.extent)
    // Keeps wide color. Gray pages and scanner profiles that can only be read become sRGB.
    var colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    if let space = image.colorSpace, space.model == .rgb, space.supportsOutput {
      colorSpace = space
    }
    guard
      let result = context.createCGImage(
        scaled, from: bounds, format: .RGBA8, colorSpace: colorSpace)
    else {
      throw PageScannerError.unusableOutline
    }
    return result
  }
}
