/// Reading and writing the Extended Date/Time Format, a Library of Congress standard.
///
/// Supports what `HistoricalDate` can express: days, months, seasons, years, decades, spans, open
/// ends, and the qualifiers `~`, `?` and `%`. See https://www.loc.gov/standards/datetime/.
extension HistoricalDate {
  package var edtf: String {
    switch extent {
    case .during(let point): point.edtf
    case .span(let start, let end): "\(start.edtf)/\(end.edtf)"
    case .notAfter(let point): "../\(point.edtf)"
    case .notBefore(let point): "\(point.edtf)/.."
    }
  }

  package init?(edtf: String) {
    let parts = edtf.split(separator: "/", omittingEmptySubsequences: false)
    switch parts.count {
    case 1:
      guard let point = Point(edtf: parts[0]) else { return nil }
      self.init(during: point)
    case 2 where parts[0] == "..":
      guard let point = Point(edtf: parts[1]) else { return nil }
      self.init(notAfter: point)
    case 2 where parts[1] == "..":
      guard let point = Point(edtf: parts[0]) else { return nil }
      self.init(notBefore: point)
    case 2:
      guard let start = Point(edtf: parts[0]), let end = Point(edtf: parts[1]) else { return nil }
      self.init(from: start, through: end)
    default:
      return nil
    }
  }
}

extension HistoricalDate.Point {
  fileprivate var edtf: String {
    let period =
      switch precision {
      case .decade(let year): "\(year / 10)X"
      case .year(let year): "\(year)"
      case .season(let season, let year): "\(year)-\(season.rawValue)"
      case .month(let month, let year): "\(year)-\(twoDigits(month))"
      case .day(let day): "\(day.year)-\(twoDigits(day.month))-\(twoDigits(day.day))"
      }
    return period + certainty.edtf
  }

  fileprivate init?(edtf: Substring) {
    var period = edtf
    let certainty = HistoricalDate.Certainty(edtfSuffix: edtf.last)
    if certainty != .stated { period.removeLast() }

    let fields = period.split(separator: "-", omittingEmptySubsequences: false)
    guard let first = fields.first, first.utf8.count == 4 else { return nil }

    if fields.count == 1, first.last == "X" {
      guard let decade = number(first.dropLast(), digits: 3) else { return nil }
      self.init(.decade(decade * 10), certainty: certainty)
      return
    }
    guard let year = number(first, digits: 4) else { return nil }
    switch fields.count {
    case 1:
      self.init(.year(year), certainty: certainty)
    case 2:
      guard let part = number(fields[1], digits: 2) else { return nil }
      if let season = HistoricalDate.Season(rawValue: part) {
        self.init(.season(season, year: year), certainty: certainty)
      } else {
        self.init(.month(part, year: year), certainty: certainty)
      }
    case 3:
      guard
        let month = number(fields[1], digits: 2),
        let day = number(fields[2], digits: 2),
        let calendarDay = CalendarDay(year: year, month: month, day: day)
      else { return nil }
      self.init(.day(calendarDay), certainty: certainty)
    default:
      return nil
    }
  }
}

extension HistoricalDate.Certainty {
  fileprivate var edtf: String {
    switch self {
    case .stated: ""
    case .approximate: "~"
    case .doubtful: "?"
    case .approximateAndDoubtful: "%"
    }
  }

  fileprivate init(edtfSuffix character: Character?) {
    self = Self.allCases.first { $0 != .stated && $0.edtf == character.map(String.init) } ?? .stated
  }
}

private func twoDigits(_ value: Int) -> String {
  value < 10 ? "0\(value)" : "\(value)"
}

/// Parses ASCII digits only, so signs, spaces and digits from other scripts are rejected.
private func number(_ text: Substring, digits: Int) -> Int? {
  guard text.utf8.count == digits, text.utf8.allSatisfy({ (48...57).contains($0) }) else {
    return nil
  }
  return Int(text)
}
