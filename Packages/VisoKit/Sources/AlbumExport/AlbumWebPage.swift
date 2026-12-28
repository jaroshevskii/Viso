import DesignSystem
import Foundation
import Persistence
import Timeline
import VisoCore

/// `index.html`: the album as one page that opens in any browser, offline and without scripts.
struct AlbumWebPage {
  let title: String
  let note: String
  let photos: [PhotoToExport]
  let pages: [(page: Page, image: String?)]

  var html: String {
    let items = photos.map {
      TimelineItem(print: $0.print, page: $0.page, accounts: $0.accounts)
    }
    let axis = TimelineAxis(items.flatMap(\.marks).map(\.date))
    return """
      <!DOCTYPE html>
      <html lang="en">
      <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>\(title.escaped)</title>
      <style>\(Self.style)</style>
      </head>
      <body>
      <h1>\(title.escaped)</h1>
      \(note.isEmpty ? "" : "<p class=\"note\">\(note.escaped)</p>")
      <main>
      \(zip(photos, items).map { section($0, item: $1, axis: axis) }.joined(separator: "\n"))
      </main>
      <h2>Album pages</h2>
      \(pages.map(figure).joined(separator: "\n"))
      <footer>Every date is written as people gave it. album.json holds the same in a form for \
      programs.</footer>
      </body>
      </html>
      """
  }

  private func section(_ photo: PhotoToExport, item: TimelineItem, axis: TimelineAxis) -> String {
    let caption = photo.print.caption
    return """
      <section>
      <img src="\(photo.image.asPath)" alt="\(photo.print.displayTitle.escaped)">
      <div>
      <h2>\(photo.print.displayTitle.escaped)</h2>
      \(caption.isEmpty ? "" : "<p class=\"note\">Written in the album: \(caption.escaped)</p>")
      <p class="\(item.isOpen && item.comparison.isConflict ? "conflict" : "date")">\
      \(item.heading.escaped)</p>
      \(ruler(item, axis: axis))
      \(photo.accounts.enumerated().map { index, account in
        blockquote(account, index: index, isSettled: account.id == photo.print.settledAccountID)
      }.joined(separator: "\n"))
      </div>
      </section>
      """
  }

  /// Decoration: the same dates are in the text next to it.
  private func ruler(_ item: TimelineItem, axis: TimelineAxis) -> String {
    guard !item.marks.isEmpty else { return "" }
    let years = axis.labelledYears(minimumSpacing: 0.12).map { year in
      "<span style=\"left:\(percent(axis.position(ofYear: year)))\">\(year)</span>"
    }
    // A thousandth of the width is fine enough, and overlapping dates get rows of their own.
    let lanes = MarkLanes(item.marks, axis: axis, width: 1000)
    let height = 1.3 / Double(lanes.count)
    let marks = lanes.placements.map { place in
      let color =
        place.mark.author == nil
        ? "agreed" : "a\(place.mark.accountIndex % Palette.accounts.count)"
      return """
        <i class="\(color)\(place.mark.date.isSure ? "" : " unsure")" \
        style="left:\(percent(place.start / 1000));width:\(percent(place.width / 1000));\
        top:\(rem(0.35 + Double(place.lane) * height));height:\(rem(height - 0.05))"></i>
        """
    }
    return "<div class=\"ruler\" aria-hidden=\"true\">\((years + marks).joined())</div>"
  }

  private func blockquote(_ account: Account, index: Int, isSettled: Bool) -> String {
    let author = [account.author, account.relation].filter { !$0.isEmpty }.joined(separator: ", ")
    return """
      <blockquote class="b\(index % Palette.accounts.count)">
      <strong>\((account.date?.text ?? "No date").escaped)\(isSettled ? " (settled)" : "")</strong>
      <p>\(account.statement.escaped)</p>
      <cite>\(author.escaped)</cite>
      </blockquote>
      """
  }

  private func figure(_ page: Page, image: String?) -> String {
    let words = [page.title, page.credit].filter { !$0.isEmpty }.map(\.escaped)
    // Where a page comes from stays in the export even without its picture.
    guard let image else { return "<p class=\"note\">\(words.joined(separator: "<br>"))</p>" }
    return """
      <figure>
      <img src="\(image.asPath)" alt="Album page: \(page.title.escaped)">
      <figcaption>\(words.joined(separator: "<br>"))</figcaption>
      </figure>
      """
  }

  private func percent(_ share: Double) -> String {
    String(format: "%.2f%%", locale: Locale(identifier: "en_US_POSIX"), share * 100)
  }

  private func rem(_ value: Double) -> String {
    String(format: "%.2frem", locale: Locale(identifier: "en_US_POSIX"), value)
  }

  private static let style: String = {
    func colors(_ value: KeyPath<AdaptiveColor, String>) -> String {
      let named = [
        ("surround", Palette.surround), ("pane", Palette.pane), ("line", Palette.separator),
        ("text", Palette.text), ("second", Palette.secondaryText),
        ("accent", Palette.selection),
      ]
      let accounts = Palette.accounts.enumerated().map { ("p\($0)", $1) }
      return (named + accounts).map { "--\($0):\($1[keyPath: value])" }.joined(separator: ";")
    }
    let accounts = Palette.accounts.indices.map {
      ".a\($0){background:var(--p\($0))}.b\($0){border-color:var(--p\($0))}"
    }.joined()
    return """
      :root{color-scheme:light dark;\(colors(\.lightHex))}
      @media(prefers-color-scheme:dark){:root{\(colors(\.darkHex))}}
      *{box-sizing:border-box}
      body{margin:0 auto;max-width:68rem;padding:2rem 1.25rem;background:var(--pane);\
      color:var(--text);font:1rem/1.45 system-ui,sans-serif}
      h1{margin:0 0 .5rem}h2{margin:0 0 .5rem;font-size:1.25rem}
      .note,cite,figcaption,footer{color:var(--second);font-size:.9rem;font-style:normal}
      section{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:1.75rem;\
      padding:2rem 0;border-bottom:1px solid var(--line);break-inside:avoid}
      section img{width:100%;max-height:26rem;object-fit:contain;background:var(--surround)}
      .date,.conflict{font-weight:600;font-size:1.1rem}.conflict{color:var(--accent)}
      .ruler{position:relative;height:3.2rem;margin:1rem 0}
      .ruler span{position:absolute;top:0;height:100%;padding:1.9rem 0 0 .3rem;\
      border-left:1px solid var(--line);font-size:.75rem;color:var(--second)}
      .ruler i{position:absolute;border-radius:3px}
      .ruler .unsure{opacity:.6;outline:1.5px dashed var(--text);outline-offset:-1.5px}
      .agreed{background:var(--second)}
      blockquote{margin:1rem 0;padding-left:.8rem;border-left:4px solid}blockquote p{margin:.15rem 0;white-space:pre-line}
      main+h2{margin:2.5rem 0 1rem}figure{margin:0 0 2rem}figure img{width:100%}
      \(accounts)
      @media(max-width:40rem){section{grid-template-columns:minmax(0,1fr)}}
      """
  }()
}

extension String {
  /// Titles and memories are typed by people and must not turn into markup.
  fileprivate var escaped: String {
    replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
      .replacing("\"", with: "&quot;")
  }

  fileprivate var asPath: String {
    addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? self
  }
}
