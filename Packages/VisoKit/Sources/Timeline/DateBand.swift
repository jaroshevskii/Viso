import DesignSystem
import SwiftUI
import VisoCore

/// Dates as bands over a ruler of years.
///
/// VoiceOver skips it. The text next to it says the same.
package struct DateRuler: View {
  private let marks: [TimelineItem.Mark]
  private let axis: TimelineAxis
  private let height: Double
  @ScaledMetric(relativeTo: .caption) private var labelHeight = 18.0

  package init(_ marks: [TimelineItem.Mark], axis: TimelineAxis, height: Double = 44) {
    self.marks = marks
    self.axis = axis
    self.height = height
  }

  package var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .topLeading) {
        YearLines(axis: axis).frame(height: height)
        DateBands(marks: marks, axis: axis).frame(height: height - 14).offset(y: 7)
        YearLabels(axis: axis, width: geometry.size.width).offset(y: height + 2)
      }
    }
    .frame(height: height + labelHeight)
    .accessibilityHidden(true)
  }
}

/// Several people's dates in a space of fixed height. Overlapping bands share the height.
struct DateBands: View {
  let marks: [TimelineItem.Mark]
  let axis: TimelineAxis

  var body: some View {
    GeometryReader { geometry in
      let lanes = MarkLanes(marks, axis: axis, width: geometry.size.width)
      let laneHeight = geometry.size.height / Double(max(1, lanes.count))
      ForEach(lanes.placements) { placement in
        DateBand(
          mark: placement.mark, width: placement.width,
          height: laneHeight - (lanes.count > 1 ? 1 : 0)
        )
        .offset(x: placement.start, y: Double(placement.lane) * laneHeight)
      }
    }
  }
}

struct DateBand: View {
  /// A dashed edge says "not sure" without relying on a paler color alone.
  static let unsureDash: [CGFloat] = [4, 3]

  let mark: TimelineItem.Mark
  let width: Double
  let height: Double

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: min(3, height / 2))
    shape
      .fill(color.opacity(mark.date.isSure ? 1 : 0.35))
      .strokeBorder(
        color,
        style: StrokeStyle(lineWidth: 1.5, dash: mark.date.isSure ? [] : Self.unsureDash)
      )
      .frame(width: width, height: height)
  }

  private var color: AdaptiveColor {
    mark.author == nil ? Palette.secondaryText : Palette.account(mark.accountIndex)
  }
}

struct YearLines: View {
  let axis: TimelineAxis

  var body: some View {
    GeometryReader { geometry in
      ForEach(axis.years, id: \.self) { year in
        Rectangle().fill(Palette.separator)
          .frame(width: 1)
          .offset(x: axis.position(ofYear: year) * geometry.size.width)
      }
    }
  }
}

struct YearLabels: View {
  let axis: TimelineAxis
  let width: Double
  @ScaledMetric(relativeTo: .caption) private var labelWidth = 40.0

  var body: some View {
    ZStack(alignment: .topLeading) {
      ForEach(axis.labelledYears(minimumSpacing: labelWidth / max(width, 1)), id: \.self) { year in
        let start = axis.position(ofYear: year) * width
        if start + labelWidth <= width {
          Text(verbatim: "\(year)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(Palette.secondaryText)
            .fixedSize()
            .offset(x: start + 3)
        }
      }
    }
  }
}
