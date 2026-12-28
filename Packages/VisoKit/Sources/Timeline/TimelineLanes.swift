import VisoCore

/// Puts dated photos into as few rows as possible without letting two cover each other.
struct TimelineLanes {
  struct Clip: Identifiable, Hashable {
    let item: TimelineItem
    let start: Double
    let width: Double
    let lane: Int

    var id: TimelineItem.ID { item.id }
  }

  let clips: [Clip]
  let count: Int

  /// - Parameters:
  ///   - minimumWidth: Clips of short dates are at least this wide, so the photo stays visible.
  init(_ items: [TimelineItem], axis: TimelineAxis, width: Double, minimumWidth: Double) {
    var laneEnds: [Double] = []
    clips =
      items
      .compactMap { item in item.marks.first.map { (item, axis.span(of: $0.date)) } }
      .sorted { $0.1.lowerBound < $1.1.lowerBound }
      .map { item, span in
        let clipWidth = max(minimumWidth, (span.upperBound - span.lowerBound) * width)
        let start = max(0, min(span.lowerBound * width, width - clipWidth))
        let lane = laneEnds.firstIndex { $0 <= start + 0.5 } ?? laneEnds.count
        if lane == laneEnds.count { laneEnds.append(0) }
        laneEnds[lane] = start + clipWidth
        return Clip(item: item, start: start, width: clipWidth, lane: lane)
      }
    count = laneEnds.count
  }
}
