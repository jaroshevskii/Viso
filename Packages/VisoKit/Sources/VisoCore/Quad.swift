/// A four-sided outline of a print on an album page.
///
/// Coordinates are fractions of the page's width and height with the origin at the top left, so an
/// outline fits the page at any resolution.
package struct Quad: Hashable, Codable, Sendable {
  package struct Point: Hashable, Codable, Sendable {
    package var x: Double
    package var y: Double

    package init(x: Double, y: Double) {
      self.x = x
      self.y = y
    }
  }

  package enum Corner: Int, CaseIterable, Sendable {
    case topLeft, topRight, bottomRight, bottomLeft
  }

  package private(set) var topLeft: Point
  package private(set) var topRight: Point
  package private(set) var bottomRight: Point
  package private(set) var bottomLeft: Point

  package init(topLeft: Point, topRight: Point, bottomRight: Point, bottomLeft: Point) {
    self.topLeft = topLeft
    self.topRight = topRight
    self.bottomRight = bottomRight
    self.bottomLeft = bottomLeft
  }

  /// Creates an upright rectangle.
  package init(x: Double, y: Double, width: Double, height: Double) {
    self.init(
      topLeft: Point(x: x, y: y), topRight: Point(x: x + width, y: y),
      bottomRight: Point(x: x + width, y: y + height), bottomLeft: Point(x: x, y: y + height))
  }

  /// The corners clockwise from the top left.
  package var corners: [Point] { [topLeft, topRight, bottomRight, bottomLeft] }

  package subscript(corner: Corner) -> Point { corners[corner.rawValue] }

  /// Returns a copy with one corner moved, or `nil` if the outline would fold over itself, turn
  /// inside out or leave the page.
  package func moving(_ corner: Corner, to point: Point) -> Quad? {
    var copy = self
    switch corner {
    case .topLeft: copy.topLeft = point
    case .topRight: copy.topRight = point
    case .bottomRight: copy.bottomRight = point
    case .bottomLeft: copy.bottomLeft = point
    }
    return copy.isUsable ? copy : nil
  }

  /// Whether the outline is convex, listed clockwise, inside the page and not vanishingly small.
  package var isUsable: Bool {
    let isInside = corners.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) }
    let turnsRight = corners.indices.allSatisfy { index in
      let (a, b, c) = (corners[index], corners[(index + 1) % 4], corners[(index + 2) % 4])
      return (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x) > 0
    }
    return isInside && turnsRight && area > 0.000_1
  }

  /// The share of the page the outline covers.
  package var area: Double {
    corners.indices.reduce(0) { sum, index in
      let (a, b) = (corners[index], corners[(index + 1) % 4])
      return sum + a.x * b.y - b.x * a.y
    } / 2
  }

  /// The straightened print's width divided by its height, from the lengths of the sides.
  package func aspectRatio(onPage pageAspectRatio: Double) -> Double {
    func length(_ from: Corner, _ to: Corner) -> Double {
      let x = (self[to].x - self[from].x) * pageAspectRatio
      let y = self[to].y - self[from].y
      return (x * x + y * y).squareRoot()
    }
    return (length(.topLeft, .topRight) + length(.bottomLeft, .bottomRight))
      / (length(.topLeft, .bottomLeft) + length(.topRight, .bottomRight))
  }

  /// Whether a point lies inside a convex outline.
  package func contains(_ point: Point) -> Bool {
    corners.indices.allSatisfy { index in
      let (a, b) = (corners[index], corners[(index + 1) % 4])
      return (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x) >= 0
    }
  }
}
