# Progress

Updated 26 December 2026. A new session should read this file, `PLAN.md` and `CLAUDE.md` first.

## Merged

- [#3](https://github.com/jaroshevskii/Viso/pull/3): the original app builds with Xcode 27.2; first CI job; honest README.

## In review

- [#4](https://github.com/jaroshevskii/Viso/pull/4): `VisoCore` with uncertain dates; lint and package tests in CI.
- `docs/project-guide`: plan, progress, `CLAUDE.md`.

## Next

1. App skeleton: `AppFeature` and `DesignSystem` in the package, snapshot tests on a pinned simulator.
2. `Persistence`: schema, migrations, operation log.
3. `PageScanner`, measured on public-domain album pages.
4. First slice: sample album, page, prints, two accounts, timeline, export.

## Open questions

- Which album pages from web archives are clearly free to publish, and how detection performs on them.
- Which API and state model the optional speech model needs.
- Whether an iCloud Drive folder picked by the user works with a free Apple account. Needs an iPhone.

## Not verified yet

- The app on a real device.
- Anything on real album pages or glossy prints.
- The first CI run of #4 had two jobs that GitHub never gave a runner; they were started again.
- `main` is not protected, so CI does not yet block a merge by itself.
