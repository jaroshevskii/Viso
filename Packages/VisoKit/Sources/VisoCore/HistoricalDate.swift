/// When something happened, stated no more precisely than the person who remembers it can.
///
/// "Summer 1984" stays a summer: nothing in this type turns it into a day. Values that can't exist,
/// such as 30 February or a range that ends before it starts, can't be created.
///
/// It answers "when did this happen?", not "how long did it last?". A photo is taken on one day, even
/// if all we know is that the day falls between 1983 and 1986.
package struct HistoricalDate: Hashable, Sendable {
  package enum Extent: Hashable, Sendable {
    /// One point in time, as wide as its precision: a day, a season, a decade.
    case during(Point)
    /// One day from the first point through the second.
    case between(Point, and: Point)
    /// The point or any time before it.
    case notAfter(Point)
    /// The point or any time after it.
    case notBefore(Point)
  }

  package let extent: Extent

  package init(during point: Point) {
    extent = .during(point)
  }

  package init(notAfter point: Point) {
    extent = .notAfter(point)
  }

  package init(notBefore point: Point) {
    extent = .notBefore(point)
  }

  /// Creates a range, or returns `nil` if it would run backwards.
  ///
  /// Both points need the same kind of precision, such as two years or two seasons, because EDTF
  /// can't express a range of anything else.
  package init?(between start: Point, and end: Point) {
    guard
      start.precision.kind == end.precision.kind,
      start.precision != end.precision,
      start.readings.first.lowerBound < end.readings.last.lowerBound
    else { return nil }
    extent = .between(start, and: end)
  }
}

extension HistoricalDate {
  /// A period named with a certain precision, and how sure its author is about it.
  package struct Point: Hashable, Sendable {
    package let precision: Precision
    package let certainty: Certainty

    /// Creates a point, or returns `nil` if the period doesn't exist or its year is outside
    /// 1000 through 2999.
    package init?(_ precision: Precision, certainty: Certainty = .stated) {
      guard precision.isValid else { return nil }
      self.precision = precision
      self.certainty = certainty
    }
  }

  package enum Precision: Hashable, Sendable {
    /// Ten years, named by the first: `1980` is the 1980s.
    case decade(Int)
    case year(Int)
    case season(Season, year: Int)
    case month(Int, year: Int)
    case day(CalendarDay)
  }

  /// A season in the northern hemisphere.
  package enum Season: Int, CaseIterable, Hashable, Sendable {
    case spring = 21
    case summer, autumn, winter
  }

  package enum Certainty: CaseIterable, Hashable, Sendable {
    case stated
    /// "Around 1984": close to the period, maybe outside it.
    case approximate
    /// "1984, I think": the period itself may be wrong.
    case doubtful
    case approximateAndDoubtful
  }
}

// MARK: - Bounds

extension HistoricalDate {
  /// The first day this date can mean, or `nil` if it has no lower limit.
  package var earliest: CalendarDay? {
    lowerPoint?.readings.first.lowerBound
  }

  /// The last day this date can mean, or `nil` if it has no upper limit.
  package var latest: CalendarDay? {
    upperPoint?.readings.last.upperBound
  }

  /// The day, if the date names exactly one and its author is sure.
  ///
  /// Use this for formats that can only hold a full date, such as EXIF.
  package var exactDay: CalendarDay? {
    guard case .during(let point) = extent, point.certainty == .stated,
      case .day(let day) = point.precision
    else { return nil }
    return day
  }

  /// Whether nobody said "around" or "I think".
  package var isSure: Bool {
    [lowerPoint, upperPoint].allSatisfy { $0 == nil || $0?.certainty == .stated }
  }

  private var lowerPoint: Point? {
    switch extent {
    case .during(let point), .between(let point, _), .notBefore(let point): point
    case .notAfter: nil
    }
  }

  private var upperPoint: Point? {
    switch extent {
    case .during(let point), .between(_, let point), .notAfter(let point): point
    case .notBefore: nil
    }
  }
}

extension HistoricalDate.Point {
  fileprivate typealias Reading = ClosedRange<CalendarDay>

  /// The days this point can mean, in order.
  ///
  /// There are two readings only for a winter: "winter 1984" can be the one that ended that year or
  /// the one that began in it. Nothing between them, such as July 1984, belongs to either.
  fileprivate var readings: (first: Reading, last: Reading) {
    func only(_ days: Reading) -> (Reading, Reading) { (days, days) }
    switch precision {
    case .decade(let year):
      return only(.first(ofMonth: 1, year: year) ... .last(ofMonth: 12, year: year + 9))
    case .year(let year):
      return only(.first(ofMonth: 1, year: year) ... .last(ofMonth: 12, year: year))
    case .season(.winter, let year):
      return (
        .first(ofMonth: 12, year: year - 1) ... .last(ofMonth: 2, year: year),
        .first(ofMonth: 12, year: year) ... .last(ofMonth: 2, year: year + 1)
      )
    case .season(let season, let year):
      let month = season.firstMonth
      return only(.first(ofMonth: month, year: year) ... .last(ofMonth: month + 2, year: year))
    case .month(let month, let year):
      return only(.first(ofMonth: month, year: year) ... .last(ofMonth: month, year: year))
    case .day(let day):
      return only(day...day)
    }
  }
}

extension HistoricalDate.Season {
  fileprivate var firstMonth: Int {
    switch self {
    case .spring: 3
    case .summer: 6
    case .autumn: 9
    case .winter: 12
    }
  }
}

extension HistoricalDate.Precision {
  fileprivate enum Kind { case decade, year, season, month, day }

  fileprivate var kind: Kind {
    switch self {
    case .decade: .decade
    case .year: .year
    case .season: .season
    case .month: .month
    case .day: .day
    }
  }

  fileprivate var isValid: Bool {
    switch self {
    case .decade(let year): Self.years.contains(year) && year.isMultiple(of: 10)
    case .year(let year), .season(_, let year): Self.years.contains(year)
    case .month(let month, let year): Self.years.contains(year) && (1...12).contains(month)
    case .day(let day): Self.years.contains(day.year)
    }
  }

  private static let years = 1000...2999
}

// MARK: - Comparing accounts

extension HistoricalDate {
  /// How two people's dates for the same event fit together.
  package enum Relation: Hashable, Sendable {
    /// Both say the same thing.
    case same
    /// Both can be true: at least one day fits both.
    case compatible
    /// No day fits both, but the authors weren't sure about the dates that keep them apart.
    case doubtful
    /// No day fits both, and the authors were sure.
    case contradictory
  }

  package func relation(to other: Self) -> Relation {
    if self == other { return .same }
    if sharesADay(with: other) { return .compatible }
    let points = points(facing: other) + other.points(facing: self)
    return points.allSatisfy { $0.certainty == .stated } ? .contradictory : .doubtful
  }

  private func sharesADay(with other: Self) -> Bool {
    possibleDays.contains { days in other.possibleDays.contains { days.overlaps($0) } }
  }

  /// The shortest time between the days of two dates that share none, or `nil` if they share one.
  func gap(to other: Self) -> DateComparison.Gap? {
    guard !sharesADay(with: other) else { return nil }
    return possibleDays.flatMap { days in
      other.possibleDays.compactMap { otherDays in
        days.wholeMonths(until: otherDays) ?? otherDays.wholeMonths(until: days)
      }
    }.min().map(DateComparison.Gap.init)
  }

  /// The points that keep this date apart from one it shares no day with.
  ///
  /// "1980, I think, to 1983" is apart from 1987 because of 1983 alone, so the doubt about 1980
  /// doesn't matter.
  private func points(facing other: Self) -> [Point] {
    if let upperPoint, let latest, let start = other.earliest, latest < start {
      return [upperPoint]
    }
    if let lowerPoint, let earliest, let end = other.latest, end < earliest { return [lowerPoint] }
    // One date lies between the two readings of a winter, so both of its ends matter.
    return [lowerPoint, upperPoint].compactMap(\.self)
  }

  private var possibleDays: [DayRange] {
    if case .during(let point) = extent {
      let (first, last) = point.readings
      return [first, last].map { DayRange(earliest: $0.lowerBound, latest: $0.upperBound) }
    }
    return [DayRange(earliest: earliest, latest: latest)]
  }
}

/// Consecutive days, where `nil` means no limit on that side.
private struct DayRange {
  let earliest: CalendarDay?
  let latest: CalendarDay?

  func overlaps(_ other: Self) -> Bool {
    func starts(_ start: CalendarDay?, by end: CalendarDay?) -> Bool {
      guard let start, let end else { return true }
      return start <= end
    }
    return starts(earliest, by: other.latest) && starts(other.earliest, by: latest)
  }

  /// Whole months from the end of this range to the start of a later one.
  func wholeMonths(until other: Self) -> Int? {
    guard let latest, let start = other.earliest, latest < start else { return nil }
    let months = (start.year - latest.year) * 12 + start.month - latest.month
    return start.day < latest.day ? months - 1 : months
  }
}
