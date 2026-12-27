# Viso

Turns pages of old photo albums into separate, sourced photos with uncertain dates.
`PLAN.md` explains what and why. `PROGRESS.md` says where the work stands; update it in every PR.

## Commands

- `make test-package`: package tests on macOS
- `make lint`, `make format`: `swift format` from Xcode
- `make test-app`: the app and its snapshot tests, iPhone 17 simulator, iOS 27.2
- `make record-snapshots`: new reference images; look at each one

CI runs the same commands with Xcode 27.2.

## Rules

- Swift 6 mode. TCA 1.27, no 2.0 beta. Plain action cases, not `Result` payloads: Swift 6.4.2 crashes on them in tests.
- Features do not import each other. Use `package` access; `public` only for what the app target needs.
- Never store or show a date more precisely than it was stated. Use `HistoricalDate`, not `Date`.
- Never change an original photo, and never drop one person's account in favour of another's.
- An error reaches the user or a test. No empty `catch`, no `try?` that hides a failure.
- Do not weaken, skip or delete a test to make CI pass. Look at every new snapshot before committing it.
- Break new logic on purpose once and check that a test fails.
- Write only what was measured. Name the device and the data.

## Git

Short branches, small PRs, no force push. Someone who did not write the code reviews every PR.
Merge only with green CI. No secrets, private photos or code from other projects.
