import Foundation
import Persistence
import Testing
import VisoCore

@testable import Timeline

@Suite struct TimelineTests {
  private let page = Page(id: UUID(), albumID: UUID(), imageName: "page", aspectRatio: 1)

  @Test func differentDatesStayOpenWithTheirAuthors() throws {
    let item = try item(["1908-22", nil, "1914"])
    #expect(item.isOpen)
    #expect(item.marks.map(\.author) == ["A", "C"])
    #expect(item.marks.map(\.accountIndex) == [0, 2])
    #expect(item.dateText == "A: Summer 1908, C: 1914")
  }

  @Test func settledDateReplacesTheOthersOnTheTimeline() throws {
    let item = try item(["1908-22", "1914"], settled: 1)
    #expect(!item.isOpen)
    #expect(item.marks.map(\.date.edtf) == ["1914"])
    #expect(item.dateText == "1914")
  }

  @Test func sameDatesBecomeOne() throws {
    let item = try item(["1914", "1914"])
    #expect(!item.isOpen)
    #expect(item.dateText == "1914")
  }

  @Test func photoWithoutADateSaysSo() throws {
    let item = try item([nil])
    #expect(item.marks.isEmpty)
    #expect(item.dateText == "No date")
  }

  @Test func axisLeavesAYearOnBothSides() throws {
    #expect(try axis("1908-22", "1914").years == 1907..<1916)
    #expect(try axis("1908").years == 1907..<1915)
    #expect(try axis("[..1914]").years == 1913..<1921)
  }

  @Test func spansFollowTheCalendar() throws {
    let axis = try axis("1908", "1915")
    #expect(axis.years == 1907..<1917)
    let year = axis.span(of: try date("1908"))
    #expect(abs(year.lowerBound - 0.1) < 1e-9)
    #expect(abs(year.upperBound - 0.2) < 1e-9)
    #expect(axis.span(of: try date("[..1908]")).lowerBound == 0)
    #expect(axis.span(of: try date("[1908..]")).upperBound == 1)
  }

  /// 1907 to 1917, so a year is a tenth of the width.
  @Test func middleOfADisputeLiesBetweenItsDates() throws {
    let axis = try axis("1908", "1915")
    let one = try #require(axis.middle(of: [try date("1908")]))
    #expect(abs(one - 0.15) < 0.001)
    let two = try #require(axis.middle(of: [try date("1914"), try date("1908")]))
    #expect(abs(two - 0.45) < 0.001)
    #expect(axis.middle(of: []) == nil)
  }

  @Test func labelsKeepTheirDistance() throws {
    let axis = try axis("1908", "1915")
    #expect(axis.labelledYears(minimumSpacing: 0.1) == Array(1907..<1917))
    #expect(axis.labelledYears(minimumSpacing: 0.11) == [1908, 1910, 1912, 1914, 1916])
    #expect(axis.labelledYears(minimumSpacing: 0.3) == [1910, 1915])
  }

  @Test func photosInOneLaneDoNotOverlap() throws {
    let items = try ["1908", "1908", "1909", "1914-07-05", "1914-07-20"].map { try item([$0]) }
    let axis = TimelineAxis(items.flatMap { $0.marks.map(\.date) })
    let lanes = TimelineLanes(items, axis: axis, width: 900, minimumWidth: 40)
    #expect(lanes.count == 2)
    for lane in 0..<lanes.count {
      let clips = lanes.clips.filter { $0.lane == lane }.sorted { $0.start < $1.start }
      for (clip, next) in zip(clips, clips.dropFirst()) {
        #expect(clip.start + clip.width <= next.start + 0.5)
      }
    }
    #expect(lanes.clips.allSatisfy { $0.width >= 40 && $0.start + $0.width <= 900 })
  }

  /// Different, inside each other, equal, side by side, without an end.
  @Test(arguments: [
    (["1908-22", "1914"], 1), (["1908-22", "1908"], 2), (["1914", "1914", "1908"], 2),
    (["1908", "1909"], 2), (["1906", "[1910..]"], 1), (["[..1914]", "[1908..]"], 2),
  ])
  func noAccountHidesAnother(dates: [String], lanes: Int) throws {
    let marks = try item(dates).marks
    let layout = MarkLanes(
      marks, axis: TimelineAxis(marks.map(\.date)), width: 1000, labelWidth: 120)
    #expect(layout.placements.count == dates.count)
    #expect(layout.count == lanes)
    let taken = layout.placements.map { place in
      let label =
        switch place.labelSide {
        case .after: (place.end + 6)...(place.end + 6 + place.labelWidth)
        case .before: (place.start - 6 - place.labelWidth)...(place.start - 6)
        case .inside: place.start...place.end
        }
      return (
        lane: place.lane, room: place.labelWidth,
        range: min(place.start, label.lowerBound)...max(place.end, label.upperBound)
      )
    }
    for (index, first) in taken.enumerated() {
      #expect(first.room > 100)
      #expect(first.range.lowerBound >= 0 && first.range.upperBound <= 1000)
      for second in taken.dropFirst(index + 1) where second.lane == first.lane {
        #expect(!first.range.overlaps(second.range))
      }
    }
  }

  private func item(_ dates: [String?], settled: Int? = nil) throws -> TimelineItem {
    let printID = UUID()
    let accounts = try dates.enumerated().map { index, edtf in
      Account(
        id: UUID(), printID: printID, author: ["A", "B", "C"][index], date: try edtf.map(date),
        createdAt: .distantPast)
    }
    let print = Print(
      id: printID, pageID: page.id, outline: Quad(x: 0, y: 0, width: 1, height: 1),
      settledAccountID: settled.map { accounts[$0].id })
    return TimelineItem(print: print, page: page, accounts: accounts)
  }

  private func axis(_ dates: String...) throws -> TimelineAxis {
    TimelineAxis(try dates.map(date))
  }

  private func date(_ edtf: String) throws -> HistoricalDate {
    try #require(HistoricalDate(edtf: edtf))
  }
}
