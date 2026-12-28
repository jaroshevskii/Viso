import Testing
import VisoCore

@Suite struct DateComparisonTests {
  @Test(arguments: [
    ("1908", "1908"), ("1908-22", "Summer 1908"), ("191X", "The 1910s"),
    ("1908-07", "July 1908"), ("1908-07-05", "5 July 1908"), ("1914~", "Around 1914"),
    ("191X~", "Around the 1910s"), ("1914?", "1914, unsure"), ("1914%", "Around 1914, unsure"),
    ("[1908..1914]", "Between 1908 and 1914"), ("[..1914]", "1914 or earlier"),
    ("[1908-22..]", "Summer 1908 or later"), ("190X", "1900 to 1909"),
    ("[..1914?]", "1914 (unsure) or earlier"), ("[1908?..1914]", "Between 1908 (unsure) and 1914"),
  ])
  func dateInWords(edtf: String, text: String) throws {
    #expect(try date(edtf).text == text)
  }

  @Test(arguments: [
    ([], "No date yet"),
    (["1908"], "One date so far"),
    (["1908", "1908"], "They agree"),
    (["1908", "1908-22"], "These dates can fit together"),
    // From the end of August 1908 to the start of January 1914.
    (["1908-22", "1914"], "They disagree by at least 5 years"),
    (["1908-22", "1914~"], "About 5 years apart, but someone is unsure"),
    (["1908-01", "1908-03"], "They disagree by at least a month"),
    (["1908-01", "1908-06"], "They disagree by at least 4 months"),
    (["1908-06", "1909-09"], "They disagree by at least a year"),
    // Nothing lies between these periods, but the days they stand for may be far apart.
    (["1908", "1909"], "They disagree"), (["190X", "191X"], "They disagree"),
    (["1908-22", "1908-23"], "They disagree"), (["1908-07-05", "1908-07-06"], "They disagree"),
    (["1908?", "1909"], "These dates don't meet, but someone is unsure"),
    (["1908?", "1910-01"], "About a year apart, but someone is unsure"),
    (["1908?", "1910-10"], "About 2 years apart, but someone is unsure"),
    // The widest gap counts, and a certain conflict outweighs a doubtful one.
    (["1908", "1910", "1914"], "They disagree by at least 5 years"),
    (["1908", "1910", "1930~"], "They disagree by at least a year"),
    // July lies between the two winters "winter 1984" can mean.
    (["1984-24", "1984-07"], "They disagree by at least 4 months"),
  ])
  func comparisonInWords(dates: [String], text: String) throws {
    let dates = try dates.map(date)
    #expect(DateComparison(dates).text == text)
    #expect(DateComparison(dates.reversed()).text == text)
  }

  @Test func daysBecomeYearPositions() throws {
    #expect(try #require(CalendarDay(year: 1908, month: 1, day: 1)).yearPosition == 1908)
    // 1908 was a leap year, so 2 July is its 184th day.
    #expect(try #require(CalendarDay(year: 1908, month: 7, day: 2)).yearPosition == 1908.5)
    #expect(try #require(CalendarDay(year: 1909, month: 12, day: 31)).yearPositionAtEnd == 1910)
  }

  private func date(_ edtf: String) throws -> HistoricalDate {
    try #require(HistoricalDate(edtf: edtf))
  }
}
