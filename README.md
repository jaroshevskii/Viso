<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-dark.png">
  <img src="docs/media/hero-light.png" alt="Viso on iPad and iPhone: an album page with its photos outlined, two people's dates for one photo, and a timeline">
</picture>

# Viso

Viso is an iPad and iPhone app for old family albums. You add a photo of a page, it cuts the page into
separate photos, and everyone in the family can say what they remember about each one. When two people remember
different years, the app shows both.

[![CI](https://github.com/jaroshevskii/Viso/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/jaroshevskii/Viso/actions/workflows/ci.yml)

<img src="docs/media/demo.gif" width="720" alt="Demo: open the sample album, drag four corners onto a photo the app missed, compare two dates, settle on one, look through the export, open the exported web page">

## What it does

**Finds the photos on a page.** You see each page while it is scanned. If a photo is missed, you drag four corners,
with a loupe for the spot under your finger.

**Keeps dates as vague as people are.** "Summer 1908" and "around 1911" are stored and drawn as what they are.
Nobody's version is overwritten. The family can settle on one date, and the others stay.

**Puts everything on a timeline.** A photo in dispute has a band for each person's date. On iPad, pinch to make the
years wider.

**Exports a zip that needs no app.** A web page, the cut-out photos, the whole pages without their GPS position,
and JSON with every memory. A filmstrip shows what goes in, and its playhead shows how far the export is.

Everything stays on the device. There is no account and no server.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/iphone-dark.png">
  <img src="docs/media/iphone-light.png" alt="Four iPhone screens: the album with its timeline, dragging corners, two different dates for one photo, and the export">
</picture>

## How it is built

SwiftUI and Swift 6 with strict concurrency, [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture)
1.27, and [SQLiteData](https://github.com/pointfreeco/sqlite-data). The app target is one file. The rest is a Swift
package with 14 modules:

```mermaid
flowchart TD
  App[AppFeature] --> Library[LibraryFeature] & Outline[OutlineFeature] & Print[PrintFeature] & Export[ExportFeature]
  Library --> Importer[AlbumImporter] --> Scanner[PageScanner]
  Export --> Exporter[AlbumExport] --> Scanner
  Outline --> Persistence
  Print --> Timeline --> Persistence
  Importer --> Persistence
  Scanner --> Core[VisoCore]
  Persistence --> Core
```

The features don't import each other. `AppFeature` joins them. The diagram leaves out the helper modules and a few
direct dependencies.

Three places worth reading:

- [`HistoricalDate`](Packages/VisoKit/Sources/VisoCore/HistoricalDate.swift) can't hold more precision than somebody
  stated. Two dates are the same, compatible, doubtful or contradictory. [Why not `Date`](docs/adr/0001-historical-dates.md)
- [`PageScanner`](Packages/VisoKit/Sources/PageScanner) takes rectangles from Vision and moves their sides onto the real
  edges of the photo. [What I measured](docs/adr/0002-finding-photos.md)
- [`AlbumExport`](Packages/VisoKit/Sources/AlbumExport) writes files other programs can read, without inventing a day
  for "summer 1908". [Why this format](docs/adr/0003-export.md)

## Tests

- 121 package tests on macOS. Reducers run in a `TestStore` against a real in-memory database.
- Snapshots in light, dark and large text, in iPhone and iPad layouts, on one pinned simulator.
- One UI test that walks the whole way: open the sample, add a memory, settle a date, export, relaunch.

CI runs all of it on every pull request.

## Limits

- On 24 scanned album pages the app found 88 of 112 photos, and 12 pages needed no correction. An AI model labelled the
  photos and nobody checked the labels, so read the numbers as a rough guide. That is why the corner editor exists.
- The result of Apple's detector depends on the OS version.
- I have run it in the simulator only, not on a device yet.
- No sync between devices. [PLAN.md](PLAN.md) has what comes next, [PROGRESS.md](PROGRESS.md) what is done.

## Run it

You need Xcode 27.2. The app runs on iOS 26 or later.

```bash
git clone https://github.com/jaroshevskii/Viso.git
open Viso/Viso.xcodeproj
```

Press Run, then "Open the sample album". Xcode may ask you to trust the macros of the packages first.
`make test-package` and `make test-app` run the tests. The second one needs an iPhone 17 simulator with iOS 27.2.

## Credits

The two sample pages are in the public domain, via California Revealed:

- [*Recreational photo album of Northern California*](https://archive.org/details/cua_000531), University of California, Davis, Library, Special Collections
- [*Sierra Club Outing to the Kern River Canyon*](https://archive.org/details/camzmnh_000001), Glenn Loring Allen, 1908, National Park Service, John Muir National
  Historic Site

The captions are real. Anna and George, who argue about the dates, are invented.

I built Viso with Claude Code. [CLAUDE.md](CLAUDE.md) has the rules it works by.

## License

Copyright © 2025–2026 Oleksandr Yaroshevskyi. The code is under the [GNU General Public License, version 3](LICENSE).
You may use and change it. If you distribute an app built from it, you must offer its source to the people you give it
to, under the same license, and keep this copyright notice.

Versions up to `2dbd5d6` were released under MIT and stay under MIT. The sample pages are in the public domain and not
covered by this license.
