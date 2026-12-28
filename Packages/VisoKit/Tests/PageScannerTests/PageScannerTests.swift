import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import SampleAlbum
import Testing
import UniformTypeIdentifiers
import VisoCore

@testable import PageScanner

@Suite struct PageScannerTests {
  @Test(arguments: [(0.03, 2), (0.05, 1)])
  func smallOverlapIsAllowed(shared: Double, count: Int) {
    // The second print shares a tenth or a sixth of its area with the first.
    let first = Quad(x: 0.1, y: 0.1, width: 0.3, height: 0.3)
    let second = Quad(x: 0.4 - shared, y: 0.1, width: 0.3, height: 0.3)
    #expect(PrintFinder.choose(from: [first, second]).count == count)
  }

  @Test func keepsTheLargestOfOverlappingCandidates() {
    let print = Quad(x: 0.1, y: 0.1, width: 0.3, height: 0.3)
    let insidePrint = Quad(x: 0.15, y: 0.15, width: 0.2, height: 0.2)
    let page = Quad(x: 0.01, y: 0.01, width: 0.98, height: 0.98)
    let speck = Quad(x: 0.8, y: 0.8, width: 0.05, height: 0.05)
    let touching = Quad(x: 0.39, y: 0.1, width: 0.3, height: 0.3)
    #expect(
      PrintFinder.choose(from: [insidePrint, page, touching, speck, print]) == [print, touching])
  }

  @Test func readsRowsFromLeftToRight() {
    let quads = [(0.6, 0.12), (0.1, 0.15), (0.35, 0.1), (0.5, 0.6), (0.1, 0.62)].map {
      Quad(x: $0.0, y: $0.1, width: 0.2, height: 0.3)
    }
    #expect(quads.inReadingOrder() == [quads[1], quads[2], quads[0], quads[4], quads[3]])
  }

  @Test func refinementFindsTheDrawnEdge() throws {
    let truth = Quad(
      topLeft: .init(x: 0.2, y: 0.22), topRight: .init(x: 0.7, y: 0.2),
      bottomRight: .init(x: 0.72, y: 0.7), bottomLeft: .init(x: 0.21, y: 0.72))
    let rough = Quad(
      topLeft: .init(x: 0.215, y: 0.23), topRight: .init(x: 0.69, y: 0.215),
      bottomRight: .init(x: 0.705, y: 0.69), bottomLeft: .init(x: 0.2, y: 0.705))
    let refined = EdgeRefiner(page: try drawnPage(prints: [truth])).refine(rough)
    // Two pixels on a page 1,000 pixels wide.
    #expect(farthestCorner(refined, truth) < 0.002)
    #expect(farthestCorner(rough, truth) > 0.015)
  }

  /// A page 1,000 pixels wide, with 20 pixels between two prints.
  @Test func refinementStopsBeforeTheNextPrint() throws {
    let left = Quad(x: 0.1, y: 0.3, width: 0.35, height: 0.4)
    let right = Quad(x: 0.47, y: 0.3, width: 0.35, height: 0.4)
    let refined = EdgeRefiner(page: try drawnPage(prints: [left, right])).refine(left)
    #expect(farthestCorner(refined, left) < 0.002)
  }

  @Test func refinementLeavesAnOutlineWithoutEdgesAlone() throws {
    let rough = Quad(x: 0.3, y: 0.3, width: 0.3, height: 0.3)
    #expect(EdgeRefiner(page: try drawnPage(prints: [])).refine(rough) == rough)
  }

  @Test func straightenedPrintHasItsShapeAndSize() async throws {
    // On this page the outline is 440 by 306 pixels.
    let outline = Quad(x: 0.1, y: 0.2, width: 0.2, height: 0.2)
    let page = SampleAlbum.pages[0].image
    let image = try await PageScanner.liveValue.straighten(page, outline, 220)
    #expect(max(image.width, image.height) <= 220)
    #expect(abs(Double(image.width) / Double(image.height) - 440 / 306) < 0.03)
  }

  /// The page is stored in every way a camera can hold it. Its upper left quarter is one print,
  /// red on the left and blue on the right.
  @Test(arguments: 1...8)
  func printIsFoundAndCutOutUpright(orientation: Int) async throws {
    let truth = Quad(x: 0.1, y: 0.15, width: 0.4, height: 0.35)
    let page = try storedPage(print: truth, orientation: orientation)
    defer { try? FileManager.default.removeItem(at: page) }

    let found = try await PageScanner.liveValue.findPrints(page)
    #expect(found.count == 1)
    let outline = try #require(found.first)
    #expect(farthestCorner(outline, truth) < 0.004)

    let image = try PageImage(await PageScanner.liveValue.straighten(page, outline, 300))
    #expect(image.width == 300 || image.width == 298)
    let (width, height) = (Double(image.width), Double(image.height))
    for y in [0.05, 0.95] {
      let left = try #require(image.color(x: width * 0.05, y: height * y))
      let right = try #require(image.color(x: width * 0.95, y: height * y))
      #expect(left.x > 180 && left.z < 120, "red on the left")
      #expect(right.z > 180 && right.x < 120, "blue on the right")
    }
  }

  @Test func grayPageKeepsItsTone() async throws {
    let space = try #require(CGColorSpace(name: CGColorSpace.genericGrayGamma2_2))
    let color = try await cutOutColor(of: [180], in: space)
    #expect(abs(color.x - 180) <= 2)
  }

  /// `scanner.icc` is made up. Like the profiles of real scanners, it can be read but not written.
  @Test func pageWithAScannerProfileCanBeCutOut() async throws {
    let profile = try #require(Bundle.module.url(forResource: "scanner", withExtension: "icc"))
    let space = try #require(CGColorSpace(iccData: try Data(contentsOf: profile) as CFData))
    #expect(space.model == .rgb && !space.supportsOutput)
    _ = try await cutOutColor(of: [200, 150, 100, 255], in: space)
  }

  /// Saves a page of one color and returns the color in the middle of a print cut out of it.
  private func cutOutColor(of pixel: [UInt8], in space: CGColorSpace) async throws -> SIMD3<Float> {
    let bytes = Data(repeatElement(pixel, count: 400 * 400).joined())
    let alpha: CGImageAlphaInfo = pixel.count == 1 ? .none : .noneSkipLast
    let provider = try #require(CGDataProvider(data: bytes as CFData))
    let page = try #require(
      CGImage(
        width: 400, height: 400, bitsPerComponent: 8, bitsPerPixel: 8 * pixel.count,
        bytesPerRow: 400 * pixel.count, space: space,
        bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue),
        provider: provider, decode: nil,
        shouldInterpolate: false, intent: .defaultIntent))
    let file = URL.temporaryDirectory.appending(path: "\(UUID()).tiff")
    defer { try? FileManager.default.removeItem(at: file) }
    let destination = try #require(
      CGImageDestinationCreateWithURL(file as CFURL, UTType.tiff.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, page, nil)
    #expect(CGImageDestinationFinalize(destination))

    let print = Quad(x: 0.1, y: 0.1, width: 0.5, height: 0.5)
    let image = try PageImage(await PageScanner.liveValue.straighten(file, print, 200))
    return try #require(image.color(x: 100, y: 100))
  }

  @Test func damagedPageIsAnError() async throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try Data("not an image".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    await #expect(throws: PageScannerError.unreadablePage) {
      try await PageScanner.liveValue.findPrints(file)
    }
    await #expect(throws: PageScannerError.unreadablePage) {
      try await PageScanner.liveValue.straighten(
        file, Quad(x: 0, y: 0, width: 1, height: 1), 100)
    }
  }

  #if os(iOS)
    // Runs Apple's detector, and its answer depends on the OS. On the first page macOS 27.3 and
    // iOS 27.2 find four of the five photos, macOS 27.0.1 only three. (There it found four with
    // looser settings, and then one less on the second page.) So this test runs where the
    // app does: `make test-app` starts it on the simulator that the snapshots are pinned to.
    @Test func findsMostPrintsInTheSampleAlbum() async throws {
      for page in SampleAlbum.pages {
        let prints = try await PageScanner.liveValue.findPrints(page.image)
        let found = page.notes.filter { note in prints.contains { $0.contains(note.place) } }
        print(page.title, "found", found.map(\.title), "of", page.notes.count, "with", prints.count)
        #expect(found.count >= page.notes.count - 1)
        #expect(prints.count <= page.notes.count)
      }
    }
  #endif

  @Test func sampleDatesAndPlacesAreValid() {
    let page = Quad(x: 0, y: 0, width: 1, height: 1)
    for note in SampleAlbum.pages.flatMap(\.notes) {
      #expect(page.contains(note.place))
      for date in note.accounts.compactMap(\.date) {
        #expect(HistoricalDate(edtf: date) != nil, "\(date)")
      }
    }
  }

  private func farthestCorner(_ first: Quad, _ second: Quad) -> Double {
    zip(first.corners, second.corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max()!
  }

  /// Writes an upright page of 1,200 by 900 pixels, stored the way `orientation` says.
  private func storedPage(print: Quad, orientation: Int) throws -> URL {
    let upright = CGRect(x: 0, y: 0, width: 1200, height: 900)
    let isOnItsSide = orientation >= 5
    let context = try #require(
      CGContext(
        data: nil, width: isOnItsSide ? 900 : 1200, height: isOnItsSide ? 1200 : 900,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    // Core Image knows how to turn each stored orientation upright. This is the way back.
    let turned = CIImage(color: .black).cropped(
      to: CGRect(x: 0, y: 0, width: context.width, height: context.height)
    ).orientationTransform(forExifOrientation: Int32(orientation))
    context.concatenate(turned.inverted())
    context.setFillColor(CGColor(gray: 0.15, alpha: 1))
    context.fill(upright)
    let left = CGRect(
      x: print[.topLeft].x * 1200, y: (1 - print[.bottomLeft].y) * 900,
      width: (print[.topRight].x - print[.topLeft].x) * 600,
      height: (print[.bottomLeft].y - print[.topLeft].y) * 900)
    context.setFillColor(CGColor(red: 0.95, green: 0.35, blue: 0.3, alpha: 1))
    context.fill(left)
    context.setFillColor(CGColor(red: 0.3, green: 0.55, blue: 0.95, alpha: 1))
    context.fill(left.offsetBy(dx: left.width, dy: 0))

    let file = URL.temporaryDirectory.appending(path: "\(UUID()).jpg")
    let destination = try #require(
      CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(
      destination, try #require(context.makeImage()),
      [
        kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 1,
      ] as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return file
  }

  /// Light prints on a dark page of 1,000 by 1,000 pixels.
  private func drawnPage(prints: [Quad]) throws -> PageImage {
    let context = try #require(
      CGContext(
        data: nil, width: 1000, height: 1000, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(CGColor(gray: 0.2, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 1000, height: 1000))
    context.setFillColor(CGColor(gray: 0.8, alpha: 1))
    for print in prints {
      context.addLines(
        between: print.corners.map { CGPoint(x: $0.x * 1000, y: (1 - $0.y) * 1000) })
      context.fillPath()
    }
    return try PageImage(#require(context.makeImage()))
  }
}
