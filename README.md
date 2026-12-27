<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-dark.png">
  <img src="docs/media/hero-light.png" alt="Viso on iPad and iPhone: an album page with its photos outlined, two people's dates for one photo, and a timeline">
</picture>

# Viso

Viso is an iPad and iPhone app for old family albums. You photograph a page, it cuts the page into separate photos, and
everyone in the family can say what they remember about each one. When two people remember different years, the app
shows both.

[![CI](https://github.com/jaroshevskii/Viso/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/jaroshevskii/Viso/actions/workflows/ci.yml)

**[Watch the demo (35 s)](docs/media/demo.mp4)**

## What it does

**Finds the photos on a page.** If it misses one, you drag the corners.

<img src="docs/media/corners.gif" width="640" alt="Four corners are dragged onto a photo that the app missed, and the photo appears next to the page">

**Keeps dates as vague as people are.** "Summer 1908", "around 1911" and "1900s" are stored and drawn as what they are.
Nobody's version is overwritten. The family can settle on one date, and the others stay.

**Puts everything on a timeline.** Photos with a dispute come first, one band per person.

**Exports a zip that needs no app.** A web page, the cut-out photos, the whole pages without their GPS position,
and JSON with every memory.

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

- 109 package tests on macOS. Reducers run in a `TestStore` against a real in-memory database.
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

You need Xcode 27.2. The app runs on iOS 26 or later and needs no setup.

```bash
git clone https://github.com/jaroshevskii/Viso.git
open Viso/Viso.xcodeproj
```

Press Run, then "Open the sample album". `make test-package` and `make test-app` run the tests.

## Credits

The sample pages come from the *Recreational photo album of Northern California*, University of California, Davis,
Library, Special Collections, via California Revealed. They are in the public domain. The captions are real. Anna and
George, who argue about the dates, are invented.

I built Viso with Claude Code. [CLAUDE.md](CLAUDE.md) has the rules it works by.

[MIT license](LICENSE.md)
