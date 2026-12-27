import Foundation
import Testing
import VisoCore

@testable import PageScanner

/// Counts how many labelled prints the scanner finds on real pages. It asserts nothing.
///
/// The pages aren't in the repository. Point `VISO_ARCHIVE` to a folder with `labels.json` and the
/// images it names to run this.
@Test(.enabled(if: ProcessInfo.processInfo.environment["VISO_ARCHIVE"] != nil))
func measureOnArchivePages() async throws {
  struct Labels: Decodable {
    struct Page: Decodable {
      let image: String
      let prints: [[[Double]]]
      let round: [[[Double]]]
    }
    let pages: [String: Page]
  }
  let archive = URL(filePath: ProcessInfo.processInfo.environment["VISO_ARCHIVE"]!)
  let labels = try JSONDecoder().decode(
    Labels.self, from: Data(contentsOf: archive.appending(path: "labels.json")))

  var found = 0
  var labelled = 0
  var returned = 0
  var perfectPages = 0
  var corners: [Double] = []
  let pages = labels.pages.sorted { $0.key < $1.key }.filter { !$0.value.prints.isEmpty }
  for (name, page) in pages {
    let image = try PageImage(contentsOf: archive.appending(path: page.image), maxPixels: 1500)
    // Labels were made on pages scaled to 1,500 pixels in width.
    let height = 1500 * Double(image.height) / Double(image.width)
    func quads(_ list: [[[Double]]]) -> [Quad] {
      list.map { points in
        let points = points.map { Quad.Point(x: $0[0] / 1500, y: $0[1] / height) }
        return Quad(
          topLeft: points[0], topRight: points[1], bottomRight: points[2], bottomLeft: points[3])
      }
    }
    let round = quads(page.round)
    let prints = try await PrintFinder().prints(on: image).filter { print in
      !round.contains { iou($0, print) >= 0.5 }
    }
    var left = quads(page.prints)
    var hits = 0
    for print in prints {
      guard let index = left.indices.max(by: { iou(print, left[$0]) < iou(print, left[$1]) }),
        iou(print, left[index]) >= 0.85
      else { continue }
      let label = left.remove(at: index)
      hits += 1
      let distances = zip(print.corners, label.corners).map {
        hypot(($0.x - $1.x) * 1500, ($0.y - $1.y) * height)
      }
      corners.append(distances.reduce(0, +) / 4)
    }
    found += hits
    labelled += page.prints.count
    returned += prints.count
    if hits == page.prints.count && prints.count == hits { perfectPages += 1 }
    print(name, "\(hits) of \(page.prints.count), returned \(prints.count)")
  }
  print(
    "\(pages.count) pages: found \(found) of \(labelled), returned \(returned), "
      + "perfect pages \(perfectPages), "
      + "median corner error \(corners.sorted()[corners.count / 2]) px")
}

private func iou(_ first: Quad, _ second: Quad) -> Double {
  let steps = 200
  var shared = 0.0
  var either = 0.0
  for index in 0..<(steps * steps) {
    let point = Quad.Point(
      x: (Double(index % steps) + 0.5) / Double(steps),
      y: (Double(index / steps) + 0.5) / Double(steps))
    let (isInFirst, isInSecond) = (first.contains(point), second.contains(point))
    if isInFirst && isInSecond { shared += 1 }
    if isInFirst || isInSecond { either += 1 }
  }
  return either == 0 ? 0 : shared / either
}
