# Progress

Updated 28 December 2026. A new session should read this file, `PLAN.md` and `CLAUDE.md` first.

## Merged

- [#3](https://github.com/jaroshevskii/Viso/pull/3): the original app builds with Xcode 27.2; first CI job; honest README.
- [#4](https://github.com/jaroshevskii/Viso/pull/4): `VisoCore` with uncertain dates; lint and package tests in CI.
- [#5](https://github.com/jaroshevskii/Viso/pull/5): plan, progress, `CLAUDE.md`.
- [#6](https://github.com/jaroshevskii/Viso/pull/6): app skeleton: `AppFeature`, `DesignSystem`, snapshot tests on a pinned simulator. The first version of the app is gone.
- [#7](https://github.com/jaroshevskii/Viso/pull/7): `PageScanner`, `Persistence`, `SampleAlbum`.
- [#8](https://github.com/jaroshevskii/Viso/pull/8): `AlbumImporter`, dates in words, `Timeline`, `PhotoViews`.
- [#9](https://github.com/jaroshevskii/Viso/pull/9): screens: library, album page with outlines, corners moved by hand, one photo with everyone's memories, timeline.
- [#10](https://github.com/jaroshevskii/Viso/pull/10): export as a zip with a web page, the photos, the pages and a JSON file. One UI test for the whole scenario.
- [#11](https://github.com/jaroshevskii/Viso/pull/11): album titles can be changed, a hint in an empty timeline, the app icon.
- [#13](https://github.com/jaroshevskii/Viso/pull/13): export window with a viewer, a filmstrip, choices and real progress.
- [#14](https://github.com/jaroshevskii/Viso/pull/14): an import shows each page while it is scanned, then its outlines.
- [#15](https://github.com/jaroshevskii/Viso/pull/15): outlines drawn like with a pen, a loupe for corners, timeline zoom, arrow keys, snapshots that wait for a still screen.
- [#12](https://github.com/jaroshevskii/Viso/pull/12): README with screenshots, a demo, and two decision records.
- [#16](https://github.com/jaroshevskii/Viso/pull/16): the license is GPL-3.0 instead of MIT.

## Next

1. Run the app on a real iPhone and iPad.
2. A page that can't be read stops the whole import. Let the other pages through and retry the bad one, as `PLAN.md` says.
3. The stored pages lose the GPS position but keep the camera's owner name and serial number. Decide what an export should carry.
4. Read an exported zip back in.

Not now: sync, glare removal, dictation, Mac.

## Open questions

- Whether an iCloud Drive folder picked by the user works without paid services. Needs an iPhone.

## Not verified yet

- The app on a real device.
- The detector on iOS 26.
- VoiceOver, tried by a person who uses it.
- An iPad window that is resized while a photo is open.
- The exported web page on Windows and Linux.
- Anything on glossy prints.
- `main` is not protected, so CI does not yet block a merge by itself.
