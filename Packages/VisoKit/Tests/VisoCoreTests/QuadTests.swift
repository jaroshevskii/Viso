import Testing
import VisoCore

@Suite struct QuadTests {
  private let print = Quad(x: 0.2, y: 0.2, width: 0.4, height: 0.2)

  @Test func rectangleKnowsItsAreaAndInside() {
    #expect(abs(print.area - 0.08) < 1e-12)
    #expect(print.contains(.init(x: 0.21, y: 0.39)))
    #expect(!print.contains(.init(x: 0.19, y: 0.3)))
    #expect(!print.contains(.init(x: 0.3, y: 0.41)))
  }

  @Test func movingACornerKeepsTheOthers() throws {
    let moved = try #require(print.moving(.topRight, to: .init(x: 0.65, y: 0.15)))
    #expect(moved[.topRight] == .init(x: 0.65, y: 0.15))
    #expect(moved[.topLeft] == print[.topLeft])
    #expect(moved[.bottomRight] == print[.bottomRight])
    #expect(moved[.bottomLeft] == print[.bottomLeft])
  }

  @Test(arguments: [
    ("past the opposite corner", Quad.Point(x: 0.1, y: 0.5)),
    ("inside the triangle of the others", .init(x: 0.35, y: 0.35)),
    ("off the page", .init(x: 1.01, y: 0.2)),
  ])
  func cornerCannotBreakTheOutline(reason: String, point: Quad.Point) {
    #expect(print.moving(.topRight, to: point) == nil, "\(reason)")
  }

  @Test func outlinesThatCannotBeStraightenedAreNotUsable() {
    let mirrored = Quad(
      topLeft: print[.topRight], topRight: print[.topLeft], bottomRight: print[.bottomLeft],
      bottomLeft: print[.bottomRight])
    #expect(!mirrored.isUsable)
    #expect(!Quad(x: 0.5, y: 0.5, width: 0.001, height: 0.001).isUsable)
    #expect(print.isUsable)
  }

  @Test func shapeDependsOnThePage() {
    // Half the width and half the height of a page twice as wide as it is high.
    #expect(Quad(x: 0.1, y: 0.1, width: 0.5, height: 0.5).aspectRatio(onPage: 2) == 2)
  }
}
