import VisoCore

/// The years a timeline shows and where each day falls between its ends.
package struct TimelineAxis: Hashable, Sendable {
  package let years: Range<Int>

  /// Covers every date with a free year on both sides.
  package init(_ dates: [HistoricalDate]) {
    let days = dates.flatMap { [$0.earliest, $0.latest] }.compactMap { $0 }
    guard let first = days.min(), let last = days.max() else {
      years = 1900..<1910
      return
    }
    // At least eight years, so one season doesn't fill the whole width.
    let start = first.year - 1
    years = start..<max(last.year + 2, start + 8)
  }

  /// The share of the width before a year.
  package func position(ofYear year: Int) -> Double { position(Double(year)) }

  /// The part of the width a date covers. A side without a limit runs to the end of the axis.
  package func span(of date: HistoricalDate) -> ClosedRange<Double> {
    let start = date.earliest.map { position($0.yearPosition) } ?? 0
    let end = date.latest.map { position($0.yearPositionAtEnd) } ?? 1
    return start...end
  }

  /// The middle of everything the dates cover, or `nil` without dates.
  package func middle(of dates: [HistoricalDate]) -> Double? {
    let spans = dates.map(span)
    guard let start = spans.map(\.lowerBound).min(), let end = spans.map(\.upperBound).max()
    else { return nil }
    return (start + end) / 2
  }

  /// Years to label so that labels are at least `minimumSpacing` of the width apart.
  package func labelledYears(minimumSpacing: Double) -> [Int] {
    let yearWidth = 1 / Double(years.count)
    let step = [1, 2, 5, 10, 20, 50, 100].first { Double($0) * yearWidth >= minimumSpacing } ?? 200
    return years.filter { $0.isMultiple(of: step) }
  }

  private func position(_ year: Double) -> Double {
    min(1, max(0, (year - Double(years.lowerBound)) / Double(years.count)))
  }
}
