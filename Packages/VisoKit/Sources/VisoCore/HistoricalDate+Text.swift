extension HistoricalDate {
  /// The date in words, no more precise than it was stated: "Summer 1908", "Around 1914".
  package var text: String {
    switch extent {
    case .during(let point): point.text.capitalizedFirst
    case .between(let start, let end): "Between \(start.innerText) and \(end.innerText)"
    case .notAfter(let point): "\(point.innerText.capitalizedFirst) or earlier"
    case .notBefore(let point): "\(point.innerText.capitalizedFirst) or later"
    }
  }
}

extension HistoricalDate.Point {
  fileprivate var text: String {
    switch certainty {
    case .stated: precision.text
    case .approximate: "around \(precision.text)"
    case .doubtful: "\(precision.text), unsure"
    case .approximateAndDoubtful: "around \(precision.text), unsure"
    }
  }

  /// For the middle of a sentence, where a comma would cut it in two.
  fileprivate var innerText: String {
    switch certainty {
    case .stated, .approximate: text
    case .doubtful: "\(precision.text) (unsure)"
    case .approximateAndDoubtful: "around \(precision.text) (unsure)"
    }
  }
}

extension HistoricalDate.Precision {
  fileprivate var text: String {
    switch self {
    // "The 1900s" could also be the whole century.
    case .decade(let year) where year.isMultiple(of: 100): "\(year) to \(year + 9)"
    case .decade(let year): "the \(year)s"
    case .year(let year): "\(year)"
    case .season(let season, let year): "\(season) \(year)"
    case .month(let month, let year): "\(CalendarDay.monthNames[month - 1]) \(year)"
    case .day(let day): "\(day.day) \(CalendarDay.monthNames[day.month - 1]) \(day.year)"
    }
  }
}

extension CalendarDay {
  /// The app is in English only, so the names don't follow the system's language.
  package static let monthNames = [
    "January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December",
  ]
}

extension String {
  var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
