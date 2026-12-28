import Foundation
import Persistence
import PhotoViews
import VisoCore

/// One photo on the timeline, with every date that is still in question.
package struct TimelineItem: Identifiable, Hashable, Sendable {
  /// A date and whose it is.
  package struct Mark: Hashable, Sendable {
    package let date: HistoricalDate
    /// `nil` once the date is settled or everyone gave the same one.
    package let author: String?
    /// The account's place in the order they were added. It picks the color.
    package let accountIndex: Int
  }

  package let id: Print.ID
  package let title: String
  package let photo: Photo
  /// Width over height of the straightened photo.
  package let aspectRatio: Double
  package let accountCount: Int
  /// Empty if nobody has dated the photo.
  package let marks: [Mark]
  package let comparison: DateComparison
  package let isSettled: Bool

  package init(print: Print, page: Page, accounts: [Account]) {
    id = print.id
    title = print.displayTitle
    photo = Photo(imageName: page.imageName, outline: print.outline, size: .thumbnail)
    aspectRatio = print.outline.aspectRatio(onPage: page.aspectRatio)
    accountCount = accounts.count

    let dated = accounts.enumerated().compactMap { index, account in
      account.date.map { Mark(date: $0, author: account.author, accountIndex: index) }
    }
    comparison = DateComparison(dated.map(\.date))
    let settled = accounts.first { $0.id == print.settledAccountID }?.date
    isSettled = settled != nil
    if let agreed = settled ?? (comparison.isOpen ? nil : dated.first?.date) {
      marks = [Mark(date: agreed, author: nil, accountIndex: 0)]
    } else {
      marks = dated
    }
  }

  /// Whether people's dates differ and nobody has chosen one yet.
  package var isOpen: Bool { !isSettled && comparison.isOpen }

  /// The dates in words, for a row and for VoiceOver.
  package var dateText: String {
    if marks.isEmpty { return "No date" }
    return marks.map { mark in
      mark.author.map { "\($0): \(mark.date.text)" } ?? mark.date.text
    }.joined(separator: ", ")
  }
}

extension DateComparison {
  fileprivate var isOpen: Bool { isConflict || self == .compatible }
}
