/// When something happened, stated no more precisely than the person who remembers it can.
///
/// "Summer 1984" stays a summer: nothing in this type turns it into a day. Values that can't exist,
/// such as 30 February or a span that ends before it starts, can't be created.
package struct HistoricalDate: Hashable, Sendable {
  package enum Extent: Hashable, Sendable {
    /// One point in time, as wide as its precision: a day, a season, a decade.
    case during(Point)
    /// Some time from the first point through the second.
    case span(from: Point, through: Point)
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

  /// Creates a span, or returns `nil` if it could only end before it starts.
  ///
  /// The points may differ in precision: "from the 1980s through 1985" is a valid span.
  package init?(from start: Point, through end: Point) {
    guard start.earliest <= end.latest else { return nil }
    extent = .span(from: start, through: end)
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
    switch extent {
    case .during(let point), .span(let point, _), .notBefore(let point): point.earliest
    case .notAfter: nil
    }
  }

  /// The last day this date can mean, or `nil` if it has no upper limit.
  package var latest: CalendarDay? {
    switch extent {
    case .during(let point), .span(_, let point), .notAfter(let point): point.latest
    case .notBefore: nil
    }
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

  private var isFirm: Bool {
    switch extent {
    case .during(let point), .notAfter(let point), .notBefore(let point):
      point.certainty == .stated
    case .span(let start, let end):
      start.certainty == .stated && end.certainty == .stated
    }
  }
}

extension HistoricalDate.Point {
  package var earliest: CalendarDay {
    switch precision {
    case .decade(let year), .year(let year): .first(ofMonth: 1, year: year)
    case .season(let season, let year): .first(ofMonth: season.firstMonth, year: year)
    case .month(let month, let year): .first(ofMonth: month, year: year)
    case .day(let day): day
    }
  }

  package var latest: CalendarDay {
    switch precision {
    case .decade(let year): .last(ofMonth: 12, year: year + 9)
    case .year(let year): .last(ofMonth: 12, year: year)
    // "Winter 1984" can mean the one that began or the one that ended that year.
    case .season(.winter, let year): .last(ofMonth: 2, year: year + 1)
    case .season(let season, let year): .last(ofMonth: season.firstMonth + 2, year: year)
    case .month(let month, let year): .last(ofMonth: month, year: year)
    case .day(let day): day
    }
  }
}

extension HistoricalDate.Season {
  fileprivate var firstMonth: Int {
    switch self {
    case .spring: 3
    case .summer: 6
    case .autumn: 9
    case .winter: 1
    }
  }
}

extension HistoricalDate.Precision {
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
    /// No day fits both, but one of the authors wasn't sure.
    case doubtful
    /// No day fits both, and both authors were sure.
    case contradictory
  }

  package func relation(to other: Self) -> Relation {
    if self == other { return .same }
    if overlaps(other) { return .compatible }
    return isFirm && other.isFirm ? .contradictory : .doubtful
  }

  private func overlaps(_ other: Self) -> Bool {
    func starts(_ start: CalendarDay?, by end: CalendarDay?) -> Bool {
      guard let start, let end else { return true }
      return start <= end
    }
    return starts(earliest, by: other.latest) && starts(other.earliest, by: latest)
  }
}
