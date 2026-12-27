import Foundation
import VisoCore

/// Moves the sides of a rough outline onto the print's real edges.
///
/// Along each side it samples short lines across the edge, finds the outermost strong change of
/// color on each, and fits a straight line through those points. The corners are where neighboring
/// lines meet. A side without a clear edge stays where it was.
struct EdgeRefiner {
  let page: PageImage

  private struct Line {
    var origin: SIMD2<Double>
    var direction: SIMD2<Double>
  }

  func refine(_ outline: Quad) -> Quad {
    let size = SIMD2(Double(page.width), Double(page.height))
    let corners = outline.corners.map { SIMD2($0.x, $0.y) * size }
    let sides = corners.indices.map { index in
      side(from: corners[index], to: corners[(index + 1) % 4])
    }
    let points = corners.indices.map { index -> Quad.Point in
      let corner = intersection(sides[(index + 3) % 4], sides[index]) ?? corners[index]
      let unit = corner / size
      return Quad.Point(x: min(1, max(0, unit.x)), y: min(1, max(0, unit.y)))
    }
    let refined = Quad(
      topLeft: points[0], topRight: points[1], bottomRight: points[2], bottomLeft: points[3])
    return refined.isUsable ? refined : outline
  }

  private func side(from start: SIMD2<Double>, to end: SIMD2<Double>) -> Line {
    let length = distance(start, end)
    let unchanged = Line(origin: start, direction: (end - start) / max(length, 1))
    guard length > 1 else { return unchanged }

    let along = unchanged.direction
    // Corners run clockwise with y pointing down, so this points away from the print.
    let outward = SIMD2(along.y, -along.x)
    let edges = (0..<40).compactMap { index -> SIMD2<Double>? in
      let position = length * (0.06 + 0.88 * Double(index) / 39)
      return outermostEdge(at: start + along * position, outward: outward)
        .map { SIMD2(position, $0) }
    }
    guard let fit = consensusLine(through: edges) else { return unchanged }
    return Line(
      origin: start + outward * fit.offset, direction: along + outward * fit.slope)
  }

  /// The distance from the rough side to the outermost clear change of color, positive outward.
  private func outermostEdge(at point: SIMD2<Double>, outward: SIMD2<Double>) -> Double? {
    // Looking further out finds the edge of the page or of the next print instead.
    let outwardReach = (Double(page.width) * 0.015).rounded()
    let inwardReach = (Double(page.width) * 0.03).rounded()
    let offsets = Array(stride(from: outwardReach, through: -inwardReach, by: -1))
    let changes = offsets.map { offset -> Float in
      let outside = point + outward * (offset + 1)
      let inside = point + outward * (offset - 1)
      guard
        let outer = page.color(x: outside.x, y: outside.y),
        let inner = page.color(x: inside.x, y: inside.y)
      else { return 0 }
      let difference = inner - outer
      return (difference * difference).sum().squareRoot()
    }
    let strongest = changes.max() ?? 0
    guard strongest > 8 else { return nil }
    let threshold = max(8, strongest * 0.4)
    return changes.indices.first { index in
      changes[index] > threshold
        && (index == 0 || changes[index] >= changes[index - 1])
        && (index == changes.count - 1 || changes[index] >= changes[index + 1])
    }.map { offsets[$0] }
  }

  /// The line most points agree on, or `nil` if fewer than half do.
  private func consensusLine(through points: [SIMD2<Double>]) -> (slope: Double, offset: Double)? {
    guard points.count >= 12 else { return nil }
    var best = (count: 0, slope: 0.0, offset: 0.0)
    for first in points.indices {
      for second in points.indices.dropFirst(first + 8) {
        let slope =
          (points[second].y - points[first].y) / (points[second].x - points[first].x)
        guard abs(slope) < 0.12 else { continue }
        let offset = points[first].y - slope * points[first].x
        let count = points.count { abs($0.y - slope * $0.x - offset) < 1.5 }
        if count > best.count { best = (count, slope, offset) }
      }
    }
    return best.count * 2 >= points.count ? (best.slope, best.offset) : nil
  }

  private func intersection(_ first: Line, _ second: Line) -> SIMD2<Double>? {
    let determinant =
      first.direction.x * second.direction.y - first.direction.y * second.direction.x
    guard abs(determinant) > 0.2 else { return nil }
    let gap = second.origin - first.origin
    let distance = (gap.x * second.direction.y - gap.y * second.direction.x) / determinant
    return first.origin + first.direction * distance
  }

  private func distance(_ first: SIMD2<Double>, _ second: SIMD2<Double>) -> Double {
    ((first - second) * (first - second)).sum().squareRoot()
  }
}
