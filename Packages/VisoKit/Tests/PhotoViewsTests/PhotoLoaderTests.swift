import CoreGraphics
import Dependencies
import Foundation
import PageScanner
import Persistence
import Testing
import VisoCore

@testable import PhotoViews

@Suite struct PhotoLoaderTests {
  @Test func eachSizeAndCutOutIsMadeOnce() async throws {
    let requests = LockIsolated<[String]>([])
    let loader = withDependencies {
      $0.photoStore.url = { URL(filePath: "/\($0)") }
      $0.pageScanner.page = { page, size in
        requests.withValue { $0.append("\(page.lastPathComponent) \(size)") }
        return try image()
      }
      $0.pageScanner.straighten = { page, _, size in
        requests.withValue { $0.append("\(page.lastPathComponent) print \(size)") }
        return try image()
      }
    } operation: {
      PhotoLoader.liveValue
    }
    let outline = Quad(x: 0, y: 0, width: 0.5, height: 0.5)
    let small = Photo(imageName: "page", size: .thumbnail)
    #expect(loader.cached(small) == nil)
    for _ in 0..<2 {
      _ = try await loader.image(Photo(imageName: "page", size: .thumbnail))
      _ = try await loader.image(Photo(imageName: "page", size: .screen))
      _ = try await loader.image(Photo(imageName: "page", outline: outline, size: .screen))
    }
    // Views read it before their first frame, so nothing flashes gray.
    #expect(loader.cached(small) != nil)
    #expect(requests.value == ["page 260", "page 1800", "page print 1800"])
  }
}

private func image() throws -> CGImage {
  let context = CGContext(
    data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
  return try #require(context?.makeImage())
}
