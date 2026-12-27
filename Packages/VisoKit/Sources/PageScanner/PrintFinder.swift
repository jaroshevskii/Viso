import Vision
import VisoCore

/// Turns Vision's rectangles into a set of prints that don't overlap.
struct PrintFinder {
  func prints(on page: PageImage) async throws -> [Quad] {
    var request = DetectRectanglesRequest()
    request.maximumObservations = 24
    request.minimumSize = 0.1
    request.minimumConfidence = 0.3
    request.minimumAspectRatio = 0.3
    request.quadratureToleranceDegrees = 20

    let candidates = try await request.perform(on: page.image).map { rectangle in
      // Vision's origin is at the bottom left.
      func point(_ point: NormalizedPoint) -> Quad.Point { .init(x: point.x, y: 1 - point.y) }
      return Quad(
        topLeft: point(rectangle.topLeft), topRight: point(rectangle.topRight),
        bottomRight: point(rectangle.bottomRight), bottomLeft: point(rectangle.bottomLeft))
    }
    return Self.choose(from: candidates).map { EdgeRefiner(page: page).refine($0) }
  }

  /// Keeps the largest candidates that don't cover one another, in reading order.
  ///
  /// Vision also returns the page itself, parts of prints and shapes inside photos. A selection
  /// that explained the page's colors did no better than this rule on 24 archive pages.
  static func choose(from candidates: [Quad]) -> [Quad] {
    var chosen: [Quad] = []
    for candidate in candidates.sorted(by: { $0.area > $1.area })
    where candidate.isUsable && (0.02..<0.6).contains(candidate.area) {
      if chosen.allSatisfy({ overlap($0, candidate) <= 0.12 }) { chosen.append(candidate) }
    }
    return chosen.inReadingOrder()
  }

  /// The shared area as a share of the smaller outline, sampled on a grid.
  static func overlap(_ first: Quad, _ second: Quad) -> Double {
    let steps = 120
    var shared = 0.0
    var firstCount = 0.0
    var secondCount = 0.0
    for row in 0..<steps {
      for column in 0..<steps {
        let point = Quad.Point(
          x: (Double(column) + 0.5) / Double(steps), y: (Double(row) + 0.5) / Double(steps))
        let isInFirst = first.contains(point)
        let isInSecond = second.contains(point)
        if isInFirst { firstCount += 1 }
        if isInSecond { secondCount += 1 }
        if isInFirst && isInSecond { shared += 1 }
      }
    }
    return shared / max(1, min(firstCount, secondCount))
  }
}

extension [Quad] {
  /// Rows from top to bottom, each from left to right. A print joins a row if its center is level
  /// with the row's first print.
  func inReadingOrder() -> [Quad] {
    var rows: [[Quad]] = []
    for quad in sorted(by: { $0.center.y < $1.center.y }) {
      if let first = rows.last?.first, quad.center.y < first.corners.map(\.y).max()! {
        rows[rows.count - 1].append(quad)
      } else {
        rows.append([quad])
      }
    }
    return rows.flatMap { $0.sorted { $0.center.x < $1.center.x } }
  }
}

extension Quad {
  fileprivate var center: Point {
    Point(
      x: corners.map(\.x).reduce(0, +) / 4,
      y: corners.map(\.y).reduce(0, +) / 4)
  }
}
