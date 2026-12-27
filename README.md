# Focus

A personal Mac app that keeps your current focus on screen. A small widget shows what you're working on and how long is left, and your sessions fill in a daily tracker and monthly reports.

All data stays on your Mac. There are no accounts, sync, analytics or network calls.

## Features

- **Widget:** floats over other windows, in the middle of any screen edge. Hover to open it, then pause, add 15 minutes or finish. When time runs out it asks how the session went, without interrupting your typing.
- **Today:** planned blocks next to what you actually did, daily habits and a note for the day.
- **Goals:** an outcome, an optional due date, hours per day on the weekdays you choose, and milestones.
- **Reports:** one per goal per month, with time against plan, a daily chart, how sessions ended, milestones and recent notes.
- **Settings:** open at login, the widget's display and position, whether it shows over full-screen apps, and the app's version.

Focus lives in the menu bar and has no Dock icon. Click the timer icon to open it.

## Requirements

- macOS 15 or later
- Xcode 16.3 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

## Install

```bash
scripts/deploy.sh             # test, build, install to /Applications and open
scripts/deploy.sh --no-open   # the same, without opening it
```

If Focus is already running from `/Applications`, the script quits it normally first, so a running session is paused and saved. Your data is kept.

The app is signed to run locally, so build it on the Mac you'll use it on.

### Versions

The version comes from git and is shown at the bottom of Settings.

| Repository | Version |
|---|---|
| No tags | `ba035c1` |
| On a tag | `v1.0.0` |
| Three commits after a tag | `v1.0.0-3-gba035c1` |
| Uncommitted changes | ends in `-dirty` |

To release a tagged version, commit your work, then run `git tag v1.0.0 && scripts/deploy.sh`.

## Develop

```bash
xcodegen generate   # after changing project.yml or adding files
swift test --package-path FocusCore
xcodebuild -project Focus.xcodeproj -scheme Focus -destination 'platform=macOS' -derivedDataPath build build
open build/Build/Products/Debug/Focus.app
```

If `xcodebuild` says it requires Xcode, your command line points at the Command Line Tools. Put `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in front of the command, or run `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer` once.

Quit the installed app before opening a debug build, or you'll have two widgets. Debug builds have extra "Test:" items in the menu, such as one that adds sample goals.

| Path | Contents |
|---|---|
| `App/` | SwiftUI views, the widget's panel, the menu bar item and settings |
| `FocusCore/` | Swift package with the rules, database and tests. It imports no UI. |
| `scripts/deploy.sh` | Test, build and install |
| `project.yml` | The project definition. `Focus.xcodeproj` is generated from it and not committed. |

The only dependency is [GRDB](https://github.com/groue/GRDB.swift), for SQLite.

## Data

| Build | Database, in `~/Library/Application Support/Focus/` |
|---|---|
| Installed app | `focus.sqlite` |
| Debug build | `focus-dev.sqlite` |

- **Back up:** quit Focus and copy the folder. Nothing is synced anywhere else.
- **Start again:** quit Focus and move `focus.sqlite` to the Trash, along with any file whose name starts with `focus.sqlite-`. Focus creates an empty database the next time it opens.

Settings are kept separately, and both builds share them.

## Fonts

Barlow and Barlow Condensed, under the SIL Open Font License. The licence files are in `App/Resources/Fonts/`.
