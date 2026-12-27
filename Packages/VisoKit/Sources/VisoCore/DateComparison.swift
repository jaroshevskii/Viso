/// How the dates several people gave for one photo fit together.
package enum DateComparison: Hashable, Sendable {
  case noDates
  case oneDate
  case same
  /// The dates don't rule each other out.
  case compatible
  /// At least two dates can't both be true, but someone wasn't sure.
  case doubtful(Gap)
  /// At least two people were sure of dates that can't both be true.
  case contradictory(Gap)

  /// The time no account covers, counted in whole months.
  package struct Gap: Hashable, Comparable, Sendable {
    package let months: Int

    package static func < (lhs: Self, rhs: Self) -> Bool { lhs.months < rhs.months }
  }

  package init(_ dates: [HistoricalDate]) {
    guard let first = dates.first else {
      self = .noDates
      return
    }
    guard dates.count > 1 else {
      self = .oneDate
      return
    }
    var contradiction: Gap?
    var doubt: Gap?
    for (index, date) in dates.enumerated() {
      for other in dates.dropFirst(index + 1) {
        guard let gap = date.gap(to: other) else { continue }
        if date.relation(to: other) == .contradictory {
          contradiction = max(contradiction ?? gap, gap)
        } else {
          doubt = max(doubt ?? gap, gap)
        }
      }
    }
    if let contradiction {
      self = .contradictory(contradiction)
    } else if let doubt {
      self = .doubtful(doubt)
    } else {
      self = dates.allSatisfy { $0 == first } ? .same : .compatible
    }
  }

  package var isConflict: Bool {
    switch self {
    case .doubtful, .contradictory: true
    case .noDates, .oneDate, .same, .compatible: false
    }
  }

  package var text: String {
    switch self {
    case .noDates: "No date yet"
    case .oneDate: "One date so far"
    case .same: "They agree"
    case .compatible: "These dates can fit together"
    case .doubtful(let gap): "\(gap.text.capitalizedFirst) apart, but someone is unsure"
    case .contradictory(let gap): "They disagree by \(gap.text)"
    }
  }
}

extension DateComparison.Gap {
  fileprivate var text: String {
    switch months {
    case ..<1: "less than a month"
    case 1: "at least a month"
    case 2..<12: "at least \(months) months"
    case 12..<24: "at least a year"
    default: "at least \(months / 12) years"
    }
  }
}
