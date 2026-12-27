import Foundation
import VisoCore

/// Two public-domain album pages to try the app with, without importing anything.
///
/// The pages and captions are real. The people who comment on them are invented, and the app says so.
package enum SampleAlbum {
  package struct Page: Sendable {
    package let title: String
    package let credit: String
    package let image: URL
    package let notes: [Note]
  }

  /// What is known about one photo, tied to a place on the page.
  ///
  /// The scanner decides where the prints are, as it does for any page. A note goes to the print
  /// that covers its place, so nothing here depends on the scanner's exact corners.
  package struct Note: Sendable {
    package let place: Quad.Point
    /// Where the print is, for the one photo the sample can't do without. Apple's detector gives
    /// different results on different systems, and what Anna and George said must not get lost.
    package var outline: Quad?
    package let title: String
    package let caption: String
    package let accounts: [Account]
  }

  package struct Account: Sendable {
    package let author: String
    package let relation: String
    package let statement: String
    /// In EDTF.
    package let date: String?
  }

  package static let title = "Sample album"
  package static let note = "Anna and George are invented. The pages and their captions are real."

  package static let pages = [
    Page(
      title: "Northern California",
      credit: """
        Recreational photo album of Northern California. University of California, Davis, Library, \
        Special Collections, via California Revealed. Public domain.
        """,
      image: resource("northern-california"),
      notes: [
        Note(
          place: .init(x: 0.17, y: 0.30),
          outline: Quad(
            topLeft: .init(x: 0.0833, y: 0.0749), topRight: .init(x: 0.2593, y: 0.0759),
            bottomRight: .init(x: 0.2607, y: 0.5283), bottomLeft: .init(x: 0.084, y: 0.5303)),
          title: "Bill", caption: "“Bill”",
          accounts: [
            Account(
              author: "Anna", relation: "granddaughter",
              statement: "Same hat as at the Little Truckee camp.", date: "1908-22"),
            Account(
              author: "George", relation: "nephew",
              statement: "He only fished the McCloud after he moved north.", date: "1914"),
          ]),
        Note(
          place: .init(x: 0.48, y: 0.33), title: "Camping on the Little Truckee",
          caption: "Camping on the Little Truckee ’08.", accounts: [caption("1908")]),
        Note(
          place: .init(x: 0.82, y: 0.28), title: "A few in the pan",
          caption: "A few in the pan. Cisco ’14.", accounts: [caption("1914")]),
        Note(
          place: .init(x: 0.31, y: 0.72), title: "McCloud River", caption: "McCloud River ’14.",
          accounts: [caption("1914")]),
        Note(
          place: .init(x: 0.71, y: 0.70), title: "Ant hill", caption: "Ant Hill. McCloud ’14.",
          accounts: [caption("1914")]),
      ]),
    Page(
      title: "Kern River Canyon",
      credit: """
        Sierra Club Outing to the Kern River Canyon, Glenn Loring Allen, 1908. National Park Service, \
        John Muir National Historic Site, via California Revealed. Public domain.
        """,
      image: resource("kern-river"),
      notes: [
        Note(
          place: .init(x: 0.32, y: 0.30), title: "The fishing was fine",
          caption: "Mr. Monroe and Miss Bixby. The fishing was fine.", accounts: [album]),
        Note(
          place: .init(x: 0.78, y: 0.28), title: "Crossing a stream",
          caption: "“Peggy Skidoo” crossing a stream.",
          accounts: [album]),
        Note(
          place: .init(x: 0.28, y: 0.77), title: "A sermon under the trees",
          caption: "Sunday July 5th. A fine sermon under the trees.",
          accounts: [
            Account(
              author: "Album", relation: "caption and album year",
              statement: "5 July was a Sunday in 1908, the year of the album.", date: "1908-07-05")
          ]),
        // The scan cuts this caption off, so there is nothing to quote.
        Note(
          place: .init(x: 0.75, y: 0.75), title: "At the camp", caption: "", accounts: [album]),
      ]),
  ]

  private static let album = Account(
    author: "Archive", relation: "album record", statement: "The album is dated 1908.",
    date: "1908")

  private static func caption(_ date: String) -> Account {
    Account(
      author: "Album", relation: "caption", statement: "Written under the photo.", date: date)
  }

  private static func resource(_ name: String) -> URL {
    Bundle.module.url(forResource: name, withExtension: "jpg")!
  }
}
