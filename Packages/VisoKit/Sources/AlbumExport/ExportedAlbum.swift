import Foundation
import Persistence
import SampleAlbum
import VisoCore

/// `album.json`: everything people said, in a form other programs can read.
///
/// Dates are EDTF, the archive standard for uncertain dates, so "summer 1908" stays exactly that.
struct ExportedAlbum: Codable, Equatable {
  struct Page: Codable, Equatable {
    var title: String
    var credit: String
    /// `nil` if the person left the whole pages out.
    var image: String?
    var photos: [Photo]
  }

  struct Photo: Codable, Equatable {
    var title: String
    var caption: String
    var image: String
    /// Corners as shares of the page's width and height.
    var outline: Quad
    var accounts: [Account]
  }

  struct Account: Codable, Equatable {
    var author: String
    var relation: String
    var statement: String
    var date: String?
    /// Whether the family settled on this date. The other accounts stay next to it.
    var isSettled: Bool
  }

  var formatVersion = 1
  var title: String
  var note: String
  var pages: [Page]
}

/// One photo as the exporter sees it, with the names of the files it will become.
struct PhotoToExport {
  let page: Persistence.Page
  let print: Print
  let accounts: [Persistence.Account]
  let image: String
}

extension ExportedAlbum {
  init(album: Album, pages: [(page: Persistence.Page, image: String?, photos: [PhotoToExport])]) {
    title = album.title
    note = album.isSample ? SampleAlbum.note : ""
    self.pages = pages.map { page, image, photos in
      Page(
        title: page.title, credit: page.credit, image: image,
        photos: photos.map { photo in
          Photo(
            title: photo.print.title, caption: photo.print.caption, image: photo.image,
            outline: photo.print.outline,
            accounts: photo.accounts.map { account in
              Account(
                author: account.author, relation: account.relation, statement: account.statement,
                date: account.date?.edtf, isSettled: account.id == photo.print.settledAccountID)
            })
        })
    }
  }
}
