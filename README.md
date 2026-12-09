# NotesTask

A macOS kanban board for job applications. Vacancy cards move through **Screening → Tech interview → Live coding → Offer**, and every card has an **expiry time**. If you don't move a card forward in time, it goes to the archive on its own.

> **Status:** first working version (0.1). The screenshots below come from the design mockup.

## Install

1. Download `NotesTask-<version>.dmg` from [Releases](https://github.com/Jacob59569/NotesTask/releases).
2. Open it and drag **NotesTask** onto **Applications**.
3. First launch: the app isn't notarized by Apple, so macOS will warn you. Right-click NotesTask in Applications → **Open** → **Open**. If macOS still blocks it, go to System Settings → Privacy & Security and click **Open Anyway**. Or run once in Terminal:
   `xattr -dr com.apple.quarantine /Applications/NotesTask.app`

The app starts in light mode. Switch in **View → Appearance**.

## Make a release

```bash
./scripts/package_dmg.sh 0.1.0     # → build/NotesTask-0.1.0.dmg
```

Then open the release on GitHub (Releases → the draft, or "Draft a new release" with tag `v0.1.0`), drag the `.dmg` into the assets box and publish.

## Build and run

Needs macOS 14 Sonoma or later and the Command Line Tools (`xcode-select --install`) or Xcode.

```bash
git clone https://github.com/Jacob59569/NotesTask.git
cd NotesTask
./scripts/build_app.sh          # builds build/NotesTask.app
open build/NotesTask.app        # run it
cp -R build/NotesTask.app /Applications/   # optional: install
```

To update later: `git pull && ./scripts/build_app.sh`. Your data lives in `~/Library/Application Support/NotesTask/` and is not touched by rebuilding.

Unit tests for the expiry rules need full Xcode: `swift test`. You can also open `Package.swift` in Xcode and press Run.

**Shortcuts:** ⌘N new vacancy, ⌘T go to today, ⇧⌘A archive, ⇧⌘R resumes. Double-click a card to edit it, right-click for more.

![Main window: board ordered by expiry time](docs/screenshots/board.png)

## How it works

- **One timeline across all columns.** Cards are sorted by expiry time across every column, so a 9:00 card in the second column sits above a 10:00 card in the first. You can't reorder cards by hand.
- **Same time, same row.** Cards with the same expiry time sit side by side.
- **Expiry and archive.** If a card is still in the same column 2 hours after its expiry time, it goes to the archive. A badge on the card shows the time left: neutral, yellow when less than an hour is left, and red once it has expired.
- **Offers last 4 days**, then they go to the archive too.
- **Moving between columns** works by drag and drop, in any direction. Moving to a regular column asks for a new expiry time. Moving to Offer doesn't.
- **Archive.** You can restore any card from the archive to the board with a new time.
- **Resume library.** Add several files at once (PDF, DOCX, Pages), then pick a resume for each card from a dropdown.
- **A card holds** the company, role, link, salary, contact, job description, context and a color.

## Screens

| Vacancy card | Resume library |
|---|---|
| ![Vacancy card](docs/screenshots/card-editor.png) | ![Resume library](docs/screenshots/resume-library.png) |

**Moving to another column**

![Move dialog](docs/screenshots/move-dialog.png)

**Archive**

![Archive](docs/screenshots/archive.png)

## Architecture

| | |
|---|---|
| Platform | macOS 14 Sonoma or later |
| Stack | Swift and SwiftUI, no third-party dependencies |
| Build | Swift Package: open it in Xcode, or run `scripts/build_app.sh` to get `NotesTask.app` |
| Data | JSON at `~/Library/Application Support/NotesTask/data.json`. Writes are atomic, run in the background with a 0.5 s debounce, and a daily backup keeps the last 7 copies |
| Resumes | Files live in `resumes/` and are named by a hash of their content, so duplicates are never stored |
| Archive | Computed, not stored: once a card's deadline has passed, it counts as archived. The deadline is the expiry time + 2 h, or for Offer the time the card entered the stage + 4 days |
| Updates | An `@Observable` model. Only the "Expires in…" badges refresh each minute, and one timer fires at the nearest deadline |
| Tests | The expiry rules are pure functions that take the current time as a parameter |

```
Sources/NotesTask/
  Models/    Vacancy, Resume, Stage
  Store/     loading and saving, resume files
  Rules/     expiry and archive rules
  Views/     board, card, move dialog, archive, resumes
Tests/       expiry rule tests
scripts/     build_app.sh
```
