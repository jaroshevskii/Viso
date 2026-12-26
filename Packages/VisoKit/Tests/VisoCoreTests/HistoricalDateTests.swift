import Foundation
import Testing

@testable import VisoCore

@Suite struct HistoricalDateTests {
  @Test(
    arguments: [
      ("1984-07-15", "1984-07-15", "1984-07-15"),
      ("1984-02", "1984-02-01", "1984-02-29"),
      ("1984-21", "1984-03-01", "1984-05-31"),
      ("1984-22", "1984-06-01", "1984-08-31"),
      ("1984-23", "1984-09-01", "1984-11-30"),
      ("1984-24", "1983-12-01", "1985-02-28"),
      ("1984", "1984-01-01", "1984-12-31"),
      ("198X", "1980-01-01", "1989-12-31"),
      ("[1983..1986]", "1983-01-01", "1986-12-31"),
      ("[1983-11..1984-02]", "1983-11-01", "1984-02-29"),
      ("[1984-21..1984-24]", "1984-03-01", "1985-02-28"),
      ("[1984-24..1984-22]", "1983-12-01", "1984-08-31"),
      ("[..1985]", nil, "1985-12-31"),
      ("[1985..]", "1985-01-01", nil),
      ("1000", "1000-01-01", "1000-12-31"),
      ("2999", "2999-01-01", "2999-12-31"),
    ] as [(String, String?, String?)])
  func bounds(edtf: String, earliest: String?, latest: String?) throws {
    let date = try #require(HistoricalDate(edtf: edtf))
    #expect(date.earliest == earliest.flatMap(day))
    #expect(date.latest == latest.flatMap(day))
    #expect(date.edtf == edtf)
  }

  @Test(arguments: [
    // Impossible or outside the supported years
    "1984-13", "1984-00", "1984-25", "1984-02-30", "1985-02-29", "0999", "3000",
    // Backwards, empty or mixed ranges
    "[1986..1983]", "[1984-12..1984-01]", "[1984-07-16..1984-07-15]", "[1984-24..1983-24]",
    "[1985..1985]", "[1985..1985?]", "[1984-24..1984-24]", "[1984-24..1984-24?]", "[198X..1985]",
    "[1985..198X]",
    "[1984-22..1986]",
    // Things that lasted, and other sets
    "1983/1986", "../1985", "1985/..", "1984/", "[1983,1985]", "{1983..1986}",
    // Malformed
    "", "[]", "[..]", "[1983..1986", "[..1985x", "1983..1986]", "[1983..1984..1985]", "84", "19845",
    "1984-7",
    "1984-+7", "1984~~", " 1984", "+984", "-984", "19X4", "198x", "198X-07", "١٩٨٤",
    "1984-07-15T10:00:00",
  ])
  func rejects(_ text: String) {
    #expect(HistoricalDate(edtf: text) == nil)
  }

  @Test func rejectsImpossiblePoints() {
    #expect(HistoricalDate.Point(.decade(1985)) == nil)
    #expect(HistoricalDate.Point(.month(7, year: 999)) == nil)
    #expect(HistoricalDate.Point(.season(.summer, year: 3000)) == nil)
    #expect(
      CalendarDay(year: 999, month: 1, day: 1).flatMap { .init(.day($0)) } as HistoricalDate.Point?
        == nil)
  }

  @Test(arguments: [
    ("1985", "1985", HistoricalDate.Relation.same),
    ("1985", "1985-22", .compatible),
    ("198X", "1987", .compatible),
    ("[..1985]", "1983", .compatible),
    ("1984-07-15", "1984-07-15?", .compatible),
    ("1984-07-15", "[..1984-07-15]", .compatible),
    ("[1984-07-10..1984-07-15]", "[1984-07-15..1984-07-20]", .compatible),
    ("[1984-07-10..1984-07-15]", "[1984-07-16..1984-07-20]", .contradictory),
    ("1985", "1987", .contradictory),
    ("[1985..]", "1984", .contradictory),
    ("1985~", "1987", .doubtful),
    ("1985", "1987?", .doubtful),
    // A winter is one that ended or began that year, and nothing in between.
    ("1984-24", "1983-12-25", .compatible),
    ("1984-24", "1985-02", .compatible),
    ("1984-24", "1984", .compatible),
    ("1984-24", "1984-07", .contradictory),
    ("1984-24?", "1984-07", .doubtful),
    ("1984-24", "[1984-05..1984-07?]", .doubtful),
    ("1984-24", "[1984-05?..1984-07]", .doubtful),
    // Only doubt about the ends that face each other counts.
    ("[1980..1983%]", "1987", .doubtful),
    ("[1980?..1983]", "1987", .contradictory),
    ("[1980..1983?]", "1977", .contradictory),
    ("[1980?..1983]", "1977", .doubtful),
    ("[..1985?]", "1987", .doubtful),
    ("[1985?..]", "1983", .doubtful),
  ])
  func relation(first: String, second: String, expected: HistoricalDate.Relation) throws {
    let first = try #require(HistoricalDate(edtf: first))
    let second = try #require(HistoricalDate(edtf: second))
    #expect(first.relation(to: second) == expected)
    #expect(second.relation(to: first) == expected)
  }

  @Test(arguments: [
    ("1984-07-15", true), ("1984-07-15~", false), ("1984-07-15?", false), ("1984-07", false),
    ("1984", false), ("[..1984-07-15]", false), ("[1984-07-14..1984-07-15]", false),
  ])
  func onlyOneCertainDayIsExact(edtf: String, isExact: Bool) throws {
    let date = try #require(HistoricalDate(edtf: edtf))
    #expect((date.exactDay != nil) == isExact)
  }

  @Test func randomDatesSurviveEDTFAndHaveOrderedBounds() {
    var random = SeededGenerator(seed: 1984)
    for _ in 0..<5_000 {
      let date = HistoricalDate.random(using: &random)
      #expect(HistoricalDate(edtf: date.edtf) == date, "\(date.edtf)")
      if let earliest = date.earliest, let latest = date.latest {
        #expect(earliest <= latest, "\(date.edtf)")
      }
    }
  }

  /// Compares `relation(to:)` with `fits`, which decides day by day and shares no code with it.
  @Test func relationMatchesADayByDayCheck() {
    var random = SeededGenerator(seed: 7)
    for _ in 0..<400 {
      let first = HistoricalDate.random(using: &random, years: 1983...1986)
      let second = HistoricalDate.random(using: &random, years: 1983...1986)
      let sharesADay = !days(fitting: first).isDisjoint(with: days(fitting: second))
      let relation = first.relation(to: second)
      #expect(
        sharesADay == (relation == .same || relation == .compatible),
        "\(first.edtf) and \(second.edtf)")
    }
  }

  private func days(fitting date: HistoricalDate) -> Set<Int> {
    func indices(_ point: HistoricalDate.Point) -> [Int] {
      everyDay.indices.filter { fits(everyDay[$0], point.precision) }
    }
    return switch date.extent {
    case .during(let point): Set(indices(point))
    case .notAfter(let point): Set(0...indices(point).last!)
    case .notBefore(let point): Set(indices(point).first!..<everyDay.count)
    case .between(let start, let end): Set(indices(start).first!...indices(end).last!)
    }
  }

  private func fits(_ day: CalendarDay, _ precision: HistoricalDate.Precision) -> Bool {
    switch precision {
    case .decade(let year): day.year / 10 == year / 10
    case .year(let year): day.year == year
    case .month(let month, let year): day.year == year && day.month == month
    case .day(let other): day == other
    case .season(.spring, let year): day.year == year && [3, 4, 5].contains(day.month)
    case .season(.summer, let year): day.year == year && [6, 7, 8].contains(day.month)
    case .season(.autumn, let year): day.year == year && [9, 10, 11].contains(day.month)
    case .season(.winter, let year):
      day.month == 12
        ? [year - 1, year].contains(day.year)
        : day.month <= 2 && [year, year + 1].contains(day.year)
    }
  }

  private let everyDay: [CalendarDay] = (1979...1997).flatMap { year in
    (1...12).flatMap { month in
      (1...31).compactMap { CalendarDay(year: year, month: month, day: $0) }
    }
  }

  private func day(_ text: String) -> CalendarDay? {
    let parts = text.split(separator: "-").compactMap { Int($0) }
    return CalendarDay(year: parts[0], month: parts[1], day: parts[2])
  }
}

@Suite struct CalendarDayTests {
  @Test func acceptsExactlyTheDaysFoundationHas() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    for year in [1, 1899, 1900, 1904, 1999, 2000, 2001, 2100] {
      for month in 1...12 {
        for day in 0...32 {
          let components = DateComponents(calendar: calendar, year: year, month: month, day: day)
          #expect(
            (CalendarDay(year: year, month: month, day: day) != nil) == components.isValidDate,
            "\(year)-\(month)-\(day)")
        }
      }
    }
    #expect(CalendarDay(year: 0, month: 1, day: 1) == nil)
  }
}

extension HistoricalDate {
  fileprivate static func random(
    using random: inout SeededGenerator, years: ClosedRange<Int> = 1000...2999
  ) -> Self {
    while true {
      let first = Point.random(using: &random, years: years)
      let date: Self? =
        switch Int.random(in: 0..<4, using: &random) {
        case 0: Self(notAfter: first)
        case 1: Self(notBefore: first)
        case 2: Self(between: first, and: .random(using: &random, years: years))
        default: Self(during: first)
        }
      if let date { return date }
    }
  }
}

extension HistoricalDate.Point {
  fileprivate static func random(
    using random: inout SeededGenerator, years: ClosedRange<Int>
  ) -> Self {
    while true {
      let year = Int.random(in: years, using: &random)
      let month = Int.random(in: 1...12, using: &random)
      let precision: HistoricalDate.Precision? =
        switch Int.random(in: 0..<5, using: &random) {
        case 0: .decade(year / 10 * 10)
        case 1: .year(year)
        case 2: .season(.allCases.randomElement(using: &random)!, year: year)
        case 3: .month(month, year: year)
        default:
          CalendarDay(year: year, month: month, day: .random(in: 1...31, using: &random)).map {
            .day($0)
          }
        }
      let certainty = HistoricalDate.Certainty.allCases.randomElement(using: &random)!
      if let precision, let point = Self(precision, certainty: certainty) { return point }
    }
  }
}

/// SplitMix64, so that a failing case can be repeated from its seed.
struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) { state = seed }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
