import CoreGraphics
import Foundation
import ImageIO
import Timeline
import UniformTypeIdentifiers
import VisoCore

/// A cut-out photo as a JPEG that carries its story in its metadata.
struct PhotoFile {
  let title: String
  let description: String
  /// Photo metadata can only hold a full date. Anything vaguer stays in the description, where
  /// nobody can mistake it for a known day.
  let exactDay: CalendarDay?

  init(_ photo: PhotoToExport) {
    let item = TimelineItem(print: photo.print, page: photo.page, accounts: photo.accounts)
    title = photo.print.displayTitle
    let accounts = photo.accounts.map { account in
      let date = account.date.map { " (\($0.text))" } ?? ""
      let author = [account.author, account.relation].filter { !$0.isEmpty }
        .joined(separator: ", ")
      return author + date + (account.statement.isEmpty ? "" : ": \(account.statement)")
    }
    description = ([photo.print.caption, item.heading].filter { !$0.isEmpty } + accounts)
      .joined(separator: "\n")
    exactDay = item.agreedDate?.exactDay
  }

  func write(_ image: CGImage, to url: URL) throws {
    guard
      let destination = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw AlbumExportError.photoNotWritten }
    var iptc: [CFString: Any] = [
      kCGImagePropertyIPTCObjectName: title,
      kCGImagePropertyIPTCCaptionAbstract: description,
    ]
    if let exactDay {
      iptc[kCGImagePropertyIPTCDateCreated] = String(
        format: "%04d%02d%02d", exactDay.year, exactDay.month, exactDay.day)
    }
    let properties =
      [
        kCGImageDestinationLossyCompressionQuality: 0.9,
        kCGImagePropertyIPTCDictionary: iptc,
      ] as CFDictionary
    CGImageDestinationAddImage(destination, image, properties)
    guard CGImageDestinationFinalize(destination) else { throw AlbumExportError.photoNotWritten }
  }
}

extension TimelineItem {
  /// The date everyone gave or the family settled on, if there is one.
  var agreedDate: HistoricalDate? {
    marks.count == 1 && marks[0].author == nil ? marks[0].date : nil
  }

  /// The date, or how the dates disagree.
  var heading: String { agreedDate?.text ?? comparison.text }
}
