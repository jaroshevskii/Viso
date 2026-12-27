import VisoCore

/// Puts the dates people gave for one photo where none hides another, each with room for a label.
struct MarkLanes {
  enum LabelSide: Hashable {
    case after, before
    /// The band leaves no room on either side.
    case inside
  }

  struct Placement: Identifiable, Hashable {
    let mark: TimelineItem.Mark
    let start: Double
    let width: Double
    let lane: Int
    let labelSide: LabelSide
    let labelWidth: Double

    var id: Int { mark.accountIndex }
    var end: Double { start + width }
  }

  let placements: [Placement]
  let count: Int

  /// - Parameter labelWidth: The room to keep free for each label. Labels grow into free space.
  init(
    _ marks: [TimelineItem.Mark], axis: TimelineAxis, width: Double, labelWidth: Double = 0
  ) {
    let bands = marks.map { mark in
      let span = axis.span(of: mark.date)
      // A single day stays visible.
      let bandWidth = max(5, (span.upperBound - span.lowerBound) * width)
      let start = max(0, min(span.lowerBound * width, width - bandWidth))
      let side: LabelSide =
        if width - start - bandWidth >= labelWidth {
          .after
        } else if start >= labelWidth {
          .before
        } else {
          .inside
        }
      let taken: ClosedRange<Double> =
        switch side {
        case .after: start...(start + bandWidth + labelWidth)
        case .before: (start - labelWidth)...(start + bandWidth)
        case .inside: start...(start + bandWidth)
        }
      return (mark: mark, start: start, width: bandWidth, side: side, taken: taken)
    }
    .sorted { $0.taken.lowerBound < $1.taken.lowerBound }

    var lanes: [[Int]] = []
    var laneOfBand: [Int] = []
    for (index, band) in bands.enumerated() {
      let lane = lanes.firstIndex {
        bands[$0.last!].taken.upperBound <= band.taken.lowerBound + 0.5
      }
      if let lane { lanes[lane].append(index) } else { lanes.append([index]) }
      laneOfBand.append(lane ?? lanes.count - 1)
    }

    placements = bands.indices.map { index in
      let band = bands[index]
      let lane = lanes[laneOfBand[index]]
      let next = lane.first { $0 > index }.map { bands[$0].taken.lowerBound } ?? width
      let room =
        switch band.side {
        case .after: next - band.start - band.width
        case .before: labelWidth
        case .inside: band.width
        }
      return Placement(
        mark: band.mark, start: band.start, width: band.width, lane: laneOfBand[index],
        labelSide: band.side, labelWidth: max(0, room - 12))
    }
    count = lanes.count
  }
}
