import VisoCore

/// A date while someone is entering it.
package struct DateEntry: Hashable, Sendable {
  package enum Precision: String, CaseIterable, Sendable {
    case decade, year, season, month, day
  }

  /// Whether the person named a date at all. Off until someone says so, because a date that is
  /// filled in by itself would become part of the family's story.
  package var isKnown = false
  package var precision = Precision.year
  package var year: Int?
  package var season = HistoricalDate.Season.summer
  package var month = 6
  package var day = 1
  package var isApproximate = false

  package init() {}

  /// The date, or `nil` if it's unknown or doesn't exist, such as 30 February.
  package var date: HistoricalDate? {
    guard isKnown, let year else { return nil }
    let value: HistoricalDate.Precision? =
      switch precision {
      case .decade: .decade(year / 10 * 10)
      case .year: .year(year)
      case .season: .season(season, year: year)
      case .month: .month(month, year: year)
      case .day: CalendarDay(year: year, month: month, day: day).map { .day($0) }
      }
    return value.flatMap {
      HistoricalDate.Point($0, certainty: isApproximate ? .approximate : .stated)
    }.map(HistoricalDate.init(during:))
  }

  package var isValid: Bool { !isKnown || date != nil }
}
