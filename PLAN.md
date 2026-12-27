# Viso rebuild plan

Status: approved on 26 December 2026. `PROGRESS.md` records what is done.
Audit date: 26 December 2026. Local toolchain: Xcode 27.2, Swift 6.4.2, iOS 27.2 simulator.

## 1. Product

**Viso turns pages of old albums into separate, sourced photos on a timeline of uncertain dates. Everyone who
remembers a photo can add their own account, and disagreements stay visible.**

**Primary user:** a researcher on an independent documentary who visits a family, photographs albums
that cannot leave the house, and hands the editor stills with sources and honest dates. Relatives use the same
app to add what they remember.

**Evidence for this user:** the [published workflow of a county historical society][mchs] uses a scanner, a
spreadsheet and an image editor, and a year alone becomes 1 January. An [editor of a long documentary series][editor]
describes about 12,000 images tracked by description and source. **Weak points:** the niche is small, the home visit is our inference, and demand for
conflicting accounts is barely evidenced. The README must not claim that professionals asked for this.

**Purpose of the project:** show how the owner solves hard problems. The product was chosen because it
needs these problems solved, in a situation anyone can explain.

| Hard problem | Why the product needs it |
|---|---|
| Dates that are ranges, seasons or guesses | "Summer 1984" must never become 1 January |
| Merging edits without a server | Several people describe the same photo at once |
| Keeping disagreements | One says 1985, another 1987; neither is an error to overwrite |
| Trusting a nearby phone | Photos show children, relatives and homes |
| Moving large files over a link that drops | An album is hundreds of megabytes |
| Image processing under a memory limit | One page holds several photos and is about 12 MP or more |
| Honest use of AI | A model must not invent names or dates |

### Alternatives considered

| Concept | Verdict |
|---|---|
| **Old albums** | **Chosen.** Continues Viso's import and analysis; exercises images, storage, sync and security |
| Receipt splitting without internet | Second choice. Smaller, easy to test, but little image work and a crowded category |
| Household supplies during an outage | Offline is essential, but it can look like a plain list |
| Safe screenshot redaction | Good one-phone demo, no sync, many similar apps |
| Equipment register | Rejected: needs field knowledge we do not have |
| Photo search, alt text, free-form explanations | Rejected: covered by the system or by free apps, or unverifiable |

**Competitors:** Photo Legacy already lists offline page splitting, corner editing, no account, a PDF book and
captions written into photos, and accepts year and decade dates. Photomyne scans several photos at once and keeps scanned photo backs. So splitting
pages is necessary but not special. Viso leads with what the listings do not mention: disagreement kept with its
author, date ranges compared on a timeline, a source log, and relatives contributing phone to phone. We read listings, not the
apps, so this is not a claim to be first.

[mchs]: https://recollectionwisconsin.org/wp-content/uploads/2023/12/MCHS-Digitization-Workflow.docx.pdf
[editor]: https://www.provideocoalition.com/art-cut-ken-burns-doc-editor-craig-mellish-ace/amp/

## 2. Evidence so far

All probes used throwaway code, and synthetic data unless a row says otherwise.

| Probe | Result |
|---|---|
| Album page with four tilted prints, iOS 27.2 simulator | All four found, straightened, printed-style captions read. Five extra rectangles must be filtered out |
| Merge over SQLite, 2,000 random scenarios with lost, repeated and reordered messages, crashes and wrong clocks | 0 failures; reproduced twice |
| The same test against four deliberately broken versions | 116, 1,860, 1,357 and 427 failures, so the test can detect these bugs |
| Two simulators: discovery, mutual TLS 1.3 with pinned certificates, encrypted exchange | Correctly paired runs converged; wrong certificates and tampered data were rejected |
| A sealed message sent twice | Opens both times, so operations must be safe to repeat |
| One side rejects the certificate | The other can report "ready" first, or hang for about 75 seconds; the app needs its own timeout and handshake message |
| TCA 1.27.1, SQLiteData 1.13.0, Swift 6 mode | Two tests pass on macOS and in the simulator |
| `Result` payload in a received action | Crashes Swift 6.4.2 in tests; plain action cases avoid it |
| JPEG metadata written with ImageIO | Title, Cyrillic caption, names and a full date read back exactly; pixels unchanged; GPS removed |
| The year `1984` alone in the standard date field | ImageIO adds 1 January 1984 to other fields, so partial dates must not be written there |
| Choosing prints, 300 rendered pages with real Vision output | Vision's rectangles alone: recall 0.79. With our edge refinement: 0.86. Skewed corners are the main error |
| Choosing prints on 24 real archive pages, 112 prints labelled by an AI model and checked by no person | Our selection: precision 0.81, recall 0.69. Taking the largest rectangles first: 0.81 and 0.70, so the simple rule is used. Edge refinement cut the median corner error from 6.7 to 2.0 pixels on a page 1,500 pixels wide |
| The app's own scanner on the same 24 pages | 88 of 112 prints found, 101 returned, 12 pages without a mistake. Two settings were picked on half of the pages (47 to 48 of 53 found); on the other half they went from 33 to 40 of 59. The result still depends on the page's size in pixels. Searching several sizes did not help |
| Glare removal from four aligned 12 MP shots, Mac | Error 42.9 for one shot, 2.4 for our Metal kernel, 3.6 for Core Image's minimum filter. 2.2 ms of GPU time |
| HEIC written with ImageIO, macOS | Front and back of a print fit in one file, each with its own title and EDTF date; metadata can be edited without changing pixels. One edit call changes both images, so each side must be written separately. A mask under our own type was dropped without an error |
| Searching 100,000 image hashes | Swift 38 µs, C++ 34 µs at `-O2`. No reason to use C++ |
| Ukrainian on macOS 27.3 | Printed text read correctly in three lines; dictation supported after a download; Apple's language model does not support it |

**Not verified:** handwriting (Cyrillic above all), radio behaviour and the local network
permission on real iPhones, and demand.

## 3. Problems found in the original code

This is the audit from before the first change. `PROGRESS.md` says what has been fixed since.

- It did not build with Xcode 27.2: pinned TCA 1.20.2 failed to compile, and `ResultsView.swift:86` passed a stream snapshot where a string is expected.
- One unreadable photo discards the whole batch (`ImageClassifierClient.swift:33`).
- Load, classification and export errors never reach the user (`MainFeature.swift:41`, `:66`, `MainView.swift:151`); a failed write leaves `isLoading` true (`:43`).
- `ImageFile.id` is random per instance; nothing survives a relaunch; temporary files stay behind.
- The model session lives in a view, so `TestStore` cannot reach it. The model sees only labels and invents details.
- Photo titles are `UUID.jpg`, heights are fixed, white fills disappear in light mode.
- No tests, CI, lint, previews, app icon or `.gitignore`; `xcuserdata` was committed.
- The README claimed camera import and object detection, which did not exist.

A pattern search of the git history found no secrets.

## 4. Features

| # | Feature | Skill shown |
|---|---|---|
| 1 | **Page import.** Split a page into prints, straighten them, let the user move corners, read captions. Each page can fail and be retried alone; work resumes after relaunch | Structured concurrency, Vision, Core Image, bounded memory |
| 2 | **Memories.** People, place, story and an uncertain date ("summer 1984", "1983 to 1986"). Different answers sit side by side with their author until someone settles them | Domain modelling, TCA, accessibility |
| 3 | **Timeline.** Every photo is a bar from its earliest to its latest possible day; selecting one shows a bar per account. Undated photos wait in a tray | Custom layout, performance, accessibility |
| 4 | **Open export.** Files that stay readable without Viso | File formats, metadata, round-trip tests |
| 5 | **Glare removal.** Several shots of a glossy print become one clean image | Metal, registration, memory limits |
| 6 | **Sync.** Pair by scanning QR codes, then exchange changes directly, then photos in resumable chunks | Distributed data, Network framework, security |
| 7 | **Dictation**, with Apple's speech model only. Someone can agree to its download during onboarding; otherwise the app asks when they first need it. Every screen shows the same download. Other models wait until one is clearly better | Shared state, concurrency, recovery |
| 8 | **Sample album.** "Try a sample album" sits next to "Import" on the first screen. A few public-domain pages with invented, clearly labelled accounts ship inside the app, so it opens at once and offline. The first change shows that this is a sample; one tap removes it all | First-run experience, data isolation |
| 9 | **Private entries.** An entry marked "only me" reaches the author's own devices and nobody else | Privacy enforced by data flow, proven by tests |

Finding prints will always miss some: the best result above leaves about 30 of 100. Moving corners and adding a print
by hand are therefore main features, not a fallback.

**First finished slice:** sample album, album page, separate prints, two conflicting accounts, timeline, export opened in
another program. Glare removal and sync start only after it works from end to end. Glare removal also needs a
test on real glossy prints first.

The sample goes through the same import, storage and export code as a real album. It is also what the demo video,
UI tests and screenshots use, so nobody's private photos are needed. A larger set may be an
optional download later.

### Platforms

First the app must do its one job well on any device. Only then does a platform feature earn a place, and only if it
makes that job shorter: Pencil for corners, drag out on the Mac, two panes on a fold. A feature that exists to show
an API is left out.

One SwiftUI app, no Catalyst. Layout follows the size of the window, never the device model.

| Device | Role |
|---|---|
| iPhone | Capture, one photo with its accounts, a list by decade |
| iPad | Sources, photo, inspector and timeline; Pencil for corners |
| Mac | The same workspace with menus, shortcuts, several windows, drag out; imports files, as macOS has no document camera |
| iPhone Duo | The same functions in every pose, nothing important on the fold; iOS 27.1 features behind an availability check |

The look is that of a professional tool: neutral surroundings, dense but readable, light and dark. Final Cut Pro and
Logic Pro are references for structure only; no artwork, text or styling is copied.

### Export

| Format | For |
|---|---|
| JPEG with IPTC and XMP: title, caption, names, date, source, credit, rights | Photos, Lightroom, digiKam (what each displays still has to be tested) |
| HEIC with the front and back of a print in one file | Apple platforms; other programs may show only the front |
| CSV source log | Spreadsheets, DaVinci Resolve (import to be tested) |
| HTML album in a ZIP, no scripts or network | Opening the album in any browser, years from now |
| JSON, versioned, with every shared account | Re-import without losing anything that was exported |
| FCPXML, then PDF and GEDCOM | Final Cut Pro; printing; genealogy. After the first slice |

- Phone captures are called reference scans. Broadcast work needs a high-resolution master, so an item can be
  marked "master needed".
- Uncertain dates use the EDTF standard: "summer 1984" is `1984-22`, "between 1983 and 1986" is `[1983..1986]`.
  A standard photo date is written only when the full date is known and settled.
- Every exporter accepts only a filtered public album type, so private entries cannot be passed to it. The
  JSON file is therefore not a full backup, and the screen says so.

### Interactions

| Interaction | Meaning |
|---|---|
| The page comes apart: prints lift, straighten and land in the grid | Shows what was found and where |
| Two accounts side by side; settling one tucks the other behind | Nobody is overwritten |
| A date ruler where each account is a band | Overlap shows agreement |
| Turning a print over to read its memories | Cheap, familiar from paper |

Each has a Reduce Motion and a VoiceOver version, can be interrupted, and never holds up saving. Kavsoft
and similar channels are used for ideas only: no reuse terms were found, so no code is copied. Book folds,
carousels, confetti and glass over photos are left out.

**Demo video:** a page separates into prints; "1985" and "1987" stand side by side on the timeline; the export opens
in a browser in airplane mode and in Final Cut Pro if its import passes our test. The second phone joins once sync works.

**Language.** The interface, captions and dictation start with English. Ukrainian follows; dates and text storage
already support any language.

**Role of AI:** text recognition reads captions. A plain parser splits them, because Apple's model does not support
Ukrainian; in supported languages the model may help. Code accepts only words present in the recognized text, and the user confirms. Without Apple
Intelligence the user fills the fields by hand. The app never guesses who is in a photo.

**Extensions, only after the core:** passphrase-protected backup with a tested restore; a sealed file for an
absent relative (HPKE and a signature); App Shortcuts and Spotlight; a scratch mask the user
confirms; optional Claude, off by default.

**Left out:** CloudKit for now, general CRDT libraries, group messaging protocols, mesh relaying, Multipeer
Connectivity (deprecated in iOS 27), OpenCV, custom cryptography. Also face restoration and colourising: they
can invent a relative's face or a colour that never existed.

**Originals are never changed.** An edit is a stored list of steps with versions and parameters.

## 5. Architecture

Thin Xcode app target plus one local Swift package. Tuist is not justified for one package.

| Module | Depends on | Contains |
|---|---|---|
| `VisoCore` | nothing | Domain values, uncertain dates, logical clock, merge rules |
| `Persistence` | `VisoCore`, SQLiteData | Schema, migrations, operation log, photo files |
| `PageScanner` | `VisoCore`, Dependencies | Finding prints, edge refinement, straightening, captions, later glare removal |
| `NearbySync` | `VisoCore`, `Persistence`, Dependencies | Pairing, transport, session, chunks |
| `DesignSystem` | nothing | Tokens, components, previews |
| `AlbumExport` | `VisoCore` | JPEG metadata, HTML album, JSON |
| `AlbumFeature` | Core, Persistence, PageScanner, AlbumExport, DesignSystem, TCA | Pages, import, grid, export |
| `ModelAssets` | Dependencies | The speech model: consent and one shared download state |
| `MemoryFeature` | Core, Persistence, ModelAssets, DesignSystem, TCA | One photo, memories, disagreements |
| `TimelineFeature` | Core, Persistence, DesignSystem, TCA | Timeline, tray, search by overlapping dates |
| `SyncFeature` | Core, NearbySync, DesignSystem, TCA | Pairing and progress |
| `AppFeature` | the features | Navigation, composition |

Features never import each other; `AppFeature` passes IDs. `package` access inside, `public` only for the app target.

**Data.** The first slice stores albums, pages, prints and accounts, and never overwrites one account with another.
Once sync starts, every shared change becomes an operation: ID, author device, logical time, target, value. The operation and
the visible row are written in one transaction. Concurrent values are both kept. Photos are files named by
their SHA-256 hash, with location metadata removed. A later migration adds chunk tracking.

**Sync transports.** Sync moves opaque batches of operations, and merging does not know where they came from.
1. A direct local connection, used by the owner's devices and by relatives nearby.
2. A folder the user picks in iCloud Drive, holding encrypted batches, one writer per subfolder. Probably works
   without a paid account; to be tested on a real iPhone.
3. CloudKit could be added later. It needs a paid Apple account, and SQLiteData's version lets the last edit win.

**C++ and Metal.** Edge refinement is written in Swift, which was fast enough. Metal is used for glare removal, where the
measured gain is real. C++ is not used: we measured no benefit.

**Security.** Each phone has its own identity. Both people scan each other's certificate fingerprint, and
the connection uses mutual TLS 1.3 from Apple's frameworks. CryptoKit provides hashes and signatures.

- Protects against: someone listening on the network, a stranger posing as a paired phone, altered data.
- Does not protect against: an unlocked or compromised phone, screenshots, copies a relative already has, or a paired person who lies.
- The README will not say "unhackable", "zero knowledge", "never loses data" or "syncs in the background".

**Concurrency.** Swift 6 mode. Values are `Sendable`; views and stores are on the main actor; a sync session
is an actor; image work runs off the main actor with a measured limit.

**UI.** Neutral surfaces so the photos lead. System text styles. Liquid Glass on bars, sheets and the
import button, never on photos or cards. Of three directions tried on a real album page, an editing suite was chosen:
pages, viewer, inspector and timeline in fixed panes, with one color for the selection and one per person.

### Versions, checked in the official repositories

| Package | Version |
|---|---|
| swift-composable-architecture | 1.27.1, with the `ComposableArchitecture2Deprecations` trait |
| sqlite-data | 1.13.0 |
| swift-dependencies | 1.17.2 |
| swift-snapshot-testing | 1.19.7 |
| swift-certificates | version to be checked when added |

Lint and formatting use the `swift format` shipped with Xcode. Minimum iOS stays at 26.

## 6. Tests and CI

| Layer | Examples |
|---|---|
| Merge | Random scenarios with a printed seed: all phones agree, order does not matter, repeats are harmless. The broken versions stay as tests that must fail |
| Export | Export, import, export gives identical JSON; metadata read back; a marker in a private entry appears in no output file |
| Data | Crash at each write boundary, migration with real rows, in-memory database |
| Sync | Simulated network, clock and randomness; wrong certificate, altered, repeated and oversized messages; a private entry never reaches another person's device |
| `TestStore` | Partial import failure, retry, cancellation, disagreement and its resolution |
| Snapshots | Components and key states in light, dark and large text; pinned iPhone 17, iOS 27.2 |
| XCUITest | Import to memory, disagreement, relaunch, accessibility audit |
| By hand | Two phones, real pages; results published as counts |

CI runs on the GitHub `xcode-27` image (Xcode 27.2, free for public repositories). Today it runs lint with
the package tests, and the app with its snapshot tests, behind one `ci-gate`. UI tests join when there is a
scenario to test. Actions are pinned by commit.
CI never records snapshots and never calls a language model.

**Page detection:** precision and recall on real pages, published with counts and failures.

**Performance:** scrolling a grid of 1,000 photos, and peak memory while importing 50 pages. Numbers are
published only after measurement, with the device named.

## 7. Work plan

Each item is one or more small PRs. Merge only with green CI and a review by an agent that did not write it.

**Stage 2, one agent, in order:** (1) `.gitignore`, a passing build, honest README, first CI job (merged);
(2) package, modules, lint, pinned simulator, `CLAUDE.md`, `PROGRESS.md`; (3) agents, skills, hooks.

**Stage 3, separate worktrees, at most three building at once:**

| Agent | Owns |
|---|---|
| Core | `VisoCore`: dates (merged), clock, merge, property tests |
| Data | `Persistence`, the sample album |
| Scanner | `PageScanner`, then `AlbumExport` |
| Design | `DesignSystem` and snapshots |
| Sync | `NearbySync`, after Core and Data are merged |
| Features | `AlbumFeature`, `MemoryFeature`, `TimelineFeature`, `AppFeature`, `ModelAssets`, then `SyncFeature` |
| UI tests | `VisoUITests` |
| Reviewer | nothing; reviews every PR |

**Stage 4:** product page on GitHub Pages, video of two simulators syncing, GIF, ADRs, `docs/AI_WORKFLOW.md`,
and the final report.

ADRs: TCA and modules in a small app; own operation log instead of a CRDT library or CloudKit; keeping
disagreements; pairing and transport; what the model may do; snapshots.

## 8. AI setup and sessions

- **Agents:** `implementer` (own worktree), `reviewer` (told not to edit).
- **Skills:** `verify`, `record-snapshots` (every image is looked at), `record-demo`.
- **Hooks:** format the edited file; run affected tests before a push.
- **MCP:** Apple's `xcrun mcpbridge`; MobileBuildMCP (the renamed XcodeBuildMCP) only if UI automation is needed.
- **Website guidance:** `gemini-frontend-design` from `google-gemini/demolab`, read in full first. Plain HTML and CSS.
- **Sessions:** one coordinates and merges; the website gets its own. `PROGRESS.md` lets a new session continue.

Anything unused by the end is removed.

## 9. Risks

| Risk | Response |
|---|---|
| The scope is large | Finish the first slice before anything else; sync ships in two steps |
| The app must work without paid Apple services: no TestFlight, iCloud or push | Video, product page and source for reviewers; no feature depends on paid services |
| Detection was measured on 24 real pages whose labels no person has checked | Say so next to every number; corners can be moved by hand |
| Handwriting is read badly | Captions are suggestions; manual entry is always available; test real pages early |
| Sync works in simulators but not on phones | Test on a real iPhone before the photo transfer is built |
| Public demo needs old photos of people | Use public-domain photos from web archives, with source and rights listed; private photos stay out of git |
| Open simulator overload bug on the CI image (actions/runner-images#15553) | Prove CI in the first PR |
