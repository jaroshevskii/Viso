import CoreGraphics
import Foundation
import SampleAlbum
import Testing
import VisoCore

@testable import PageScanner

@Suite struct PageScannerTests {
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

  /// Runs Apple's detector, so a new OS version can change the result.
  @Test func findsMostPrintsInTheSampleAlbum() async throws {
    for page in SampleAlbum.pages {
      let prints = try await PageScanner.liveValue.findPrints(page.image)
      let found = page.notes.filter { note in prints.contains { $0.contains(note.place) } }
      print(page.title, "found", found.map(\.title), "of", page.notes.count, "with", prints.count)
      #expect(found.count >= page.notes.count - 1)
      #expect(prints.count <= page.notes.count)
    }
  }

  private func farthestCorner(_ first: Quad, _ second: Quad) -> Double {
    zip(first.corners, second.corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max()!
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
