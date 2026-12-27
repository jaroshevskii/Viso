# 2. Vision finds the photos, a person corrects them

Status: accepted, 27 December 2026

## Context

An album page holds several prints, often crooked, with handwriting between them. The app has to turn
them into separate straight photos, on the device and offline.

## Decision

`PageScanner` asks Vision for rectangles, keeps the largest that don't overlap, and then moves each
side onto the outermost clear edge nearby. The person can drag any corner and add a photo that was missed.
The page itself is never changed; a photo is four corners on it.

## What was measured

24 scanned pages with 112 photos, on a Mac with macOS 27.3. An AI model drew the labels and no person
checked them.

- 88 of 112 photos found, 101 outlines returned, 12 pages without a mistake.
- Median distance of a corner from its label: 1.8 pixels on a page 1,500 pixels wide.
- Two settings were chosen on one half of the pages. The other half improved from 33 to 40 of 59.
- Searching a page at several sizes found no more on the pages held back for the test.
- The first sample page: iOS 27.2 and macOS 27.3 find 4 of 5 photos, macOS 27.0.1 finds 3.

## Alternatives

- **A trained model.** It could find more, but it needs labelled album pages, and we have 24.
- **Vision alone, without the edge step.** Its corners were further off: a median of 6.7 pixels
  against 2.0 in the first experiment.
- **Only manual corners.** Always right, and slow on a page with many photos.

## Consequences

- An OS update can change the result. The test of the real detector runs on a pinned simulator.
- Glossy prints with reflections and pages photographed by phone are not measured yet.
