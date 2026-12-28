import CoreGraphics

/// Where the loupe goes, so the finger covers no part of it and the page area cuts none off.
enum LoupePlace {
  static let size = 124.0
  /// Between the corner and the glass, enough for a fingertip.
  private static let gap = 34.0
  private static let margin = 4.0

  /// The top left of the glass: above the corner, else below it, else beside it.
  static func origin(corner: CGPoint, in canvas: CGSize) -> CGPoint {
    let farthest = CGPoint(
      x: max(margin, canvas.width - size - margin), y: max(margin, canvas.height - size - margin))
    let centered = min(max(corner.x - size / 2, margin), farthest.x)
    let above = corner.y - gap - size
    let below = corner.y + gap
    if above >= margin { return CGPoint(x: centered, y: above) }
    if below <= farthest.y { return CGPoint(x: centered, y: below) }
    let right = corner.x + gap
    return CGPoint(
      x: right <= farthest.x ? right : max(margin, corner.x - gap - size),
      y: min(max(corner.y - size / 2, margin), farthest.y))
  }
}
