# Progress

Updated 27 December 2026. A new session should read this file, `PLAN.md` and `CLAUDE.md` first.

## Merged

- [#3](https://github.com/jaroshevskii/Viso/pull/3): the original app builds with Xcode 27.2; first CI job; honest README.
- [#4](https://github.com/jaroshevskii/Viso/pull/4): `VisoCore` with uncertain dates; lint and package tests in CI.
- [#5](https://github.com/jaroshevskii/Viso/pull/5): plan, progress, `CLAUDE.md`.

## In review

- App skeleton: `AppFeature`, `DesignSystem`, snapshot tests on a pinned simulator. The first version of the app is gone.

## Next

1. `Persistence`: albums, pages, prints, accounts. The sample album.
2. `PageScanner`: find prints, refine edges, straighten.
3. Screens: page with corners moved by hand, two accounts, timeline, export. One UI test for the whole scenario.
4. README with screenshots, demo video.

Not now: sync, glare removal, dictation, Mac.

## Open questions

- Whether an iCloud Drive folder picked by the user works without paid services. Needs an iPhone.

## Not verified yet

- The app on a real device.
- Anything on glossy prints.
- `main` is not protected, so CI does not yet block a merge by itself.
