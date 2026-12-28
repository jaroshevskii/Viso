/// A day in the Gregorian calendar, without a time or a time zone.
///
/// `Date` is a moment, so the same `Date` can fall on different days in Kyiv and New York. A day
/// written on the back of a print has no such ambiguity, and this type keeps it that way.
package struct CalendarDay: Hashable, Sendable {
  package let year: Int
  package let month: Int
  package let day: Int

  /// Creates a day, or returns `nil` if it doesn't exist, such as 30 February.
  package init?(year: Int, month: Int, day: Int) {
    guard
      (1...9999).contains(year),
      (1...12).contains(month),
      (1...Self.length(ofMonth: month, year: year)).contains(day)
    else { return nil }
    self.init(uncheckedYear: year, month: month, day: day)
  }

  private init(uncheckedYear year: Int, month: Int, day: Int) {
    self.year = year
    self.month = month
    self.day = day
  }

  static func first(ofMonth month: Int, year: Int) -> Self {
    Self(uncheckedYear: year, month: month, day: 1)
  }

  static func last(ofMonth month: Int, year: Int) -> Self {
    Self(uncheckedYear: year, month: month, day: length(ofMonth: month, year: year))
  }

  private static func length(ofMonth month: Int, year: Int) -> Int {
    switch month {
    case 2: isLeap(year) ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  private static func isLeap(_ year: Int) -> Bool {
    year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
  }
}

extension CalendarDay {
  /// The start of the day as a number of years, such as 1908.5 for 2 July 1908.
  package var yearPosition: Double {
    let daysBefore = (1..<month).reduce(0) { $0 + Self.length(ofMonth: $1, year: year) }
    return Double(year) + Double(daysBefore + day - 1) / Self.daysInYear(year)
  }

  /// The end of the day as a number of years.
  package var yearPositionAtEnd: Double { yearPosition + 1 / Self.daysInYear(year) }

  private static func daysInYear(_ year: Int) -> Double { isLeap(year) ? 366 : 365 }
}

extension CalendarDay: Comparable {
  package static func < (lhs: Self, rhs: Self) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }
}
