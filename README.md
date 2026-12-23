# App Uninstaller

A small macOS app that lists your installed applications and removes the one you pick, together with the files it left elsewhere on disk. You review what was found, then it is moved to the Trash.

It looks in `/Applications` and `~/Applications` (including one level of subfolders), then searches places such as `~/Library`, `/Library`, hidden folders in your home folder, and per-user cache and temporary folders.

The app is removed first. If that fails or is cancelled, its other files are left alone. Items that need an administrator password are handed to Finder, so macOS may ask you to allow App Uninstaller to control Finder. Launch agents you remove are unloaded first. Launch daemons and privileged helper tools may keep running until you restart.

A Clean up row above the app list finds caches, temporary files, old logs and old downloads. You review them, then the ticked items go to the Trash. Space is freed only when you empty the Trash.

## Reviewing and results

Files that need your decision are listed first, unticked. The app and the files matched to it follow.

- The caret on a row shows why the file matched and its full path.
- Show in Finder is in the right-click menu and on Shift-Command-R.
- Space ticks or unticks the highlighted file. The app itself is always included.

The result lists files that could not be moved first. Files that were moved are behind a caret.

## Cleaning up

| Kind | Where | Offered when | Ticked at first |
| --- | --- | --- | --- |
| App caches | `~/Library/Caches` | It matches an installed app that is not from Apple | Yes, unless the app is open |
| Developer caches | Xcode DerivedData and the Homebrew, pip, uv and npm caches | Unchanged for 10 minutes, so no tool is using it | Yes, unless Xcode is open (DerivedData) |
| Unrecognized caches | `~/Library/Caches`, `~/.cache` | No installed app matches it | No |
| Temporary files | Your temporary folder | Unchanged for 7 days | Yes |
| Unfinished downloads | `~/Downloads` | Unchanged for 7 days | Yes |
| Logs and crash reports | `~/Library/Logs` | Unchanged for 30 days | Yes |
| Old downloads | `~/Downloads` | Not opened, changed or added for 6 months | No |

- Caches of an open app can't be ticked until you quit it and come back. If an app is opened later, its cache is left in place.
- Groups that need a decision start open. The others start closed, behind a caret.
- Every item is checked again right before it moves.
- The cleaner never asks for a password and never follows links.
- macOS doesn't note every opening of a file, so check old downloads before you tick them.

It never touches:

- Documents, Desktop, Pictures, Movies, Music, Mail, Messages or iCloud Drive.
- App data, settings or browser profiles.
- Caches macOS keeps for itself.
- Xcode archives or simulators.
- Cache folders that also hold sign-ins, browser data, downloaded AI models or an editor's local file history. Spotify's is one.
- Disks and apps mounted inside these folders.

## Build and run

Needs macOS 14 or later and Swift 6 (Xcode 16 or later).

```sh
scripts/build-app.sh
open "build/App Uninstaller.app"
```

## Full Disk Access

macOS hides some folders from apps. To let App Uninstaller read them, open System Settings, go to Privacy & Security, then Full Disk Access, and add `build/App Uninstaller.app`. Quit and reopen the app afterwards. Without it, the search can miss files.

macOS ties the permission to the app's signature. `scripts/build-app.sh` signs with your Apple Development certificate if you have one, so the permission should carry over to later builds. To get one, add your Apple Account in Xcode, under Settings, Accounts, then create an Apple Development certificate under Manage Certificates. Set `CODESIGN_IDENTITY` to use a different certificate.

Without a certificate, each build counts as a new app. Remove the old entry from the list and add the app again after every build.

## How matching works

| Found because | Ticked at first |
| --- | --- |
| The name matches the app's bundle ID, or the ID of one of its own helpers | Yes |
| It is one of the app groups in the app's code signature | Yes |
| It is a launch agent or daemon that starts a program inside the app | Yes |
| Only the name matches (app name, a vendor folder such as `Google/Chrome`, or a crash report) | No |
| Another installed app also claims it, whatever the reason | No |

If another installed app has a longer, closer ID match for an item, the item is not listed. Items with `com.apple.` in their name are only listed for an Apple app whose ID matches. Folders that macOS or your own tools rely on, such as `~/.ssh` or `Keychains`, are never offered.

Check unticked items before you tick them. They may belong to something else.

## What it does not do

- Remove the apps that are part of macOS.
- Watch installations to record what they add.
- Find files of apps that are already gone.
- Empty the Trash, or clean on a schedule.
- Update Homebrew's records. For a cask, use `brew uninstall` instead or as well.
- Remove installer receipts.

It can miss files that carry neither the app's ID nor its name.

## Tests

```sh
swift test
```

The tests work on a fake disk in a temporary folder.

## Changing the window

Sizes, fonts and colors come from `Sources/AppUninstaller/DesignTokens.swift`. `swift test` fails on one-off values.

The layout tests (macOS only) open every state at several sizes, in light and dark and with doubled text. To save pictures of them, name a folder in `LAYOUT_SNAPSHOTS`:

```sh
LAYOUT_SNAPSHOTS=/tmp/snapshots swift test
```

## Layout

| Path | Contents |
| --- | --- |
| `Sources/UninstallerCore` | Finding apps, matching leftovers, cleanup, safety rules, removal |
| `Sources/AppUninstaller` | The SwiftUI app (built on macOS only) |
| `Tests/UninstallerCoreTests` | Tests for the core library and the design token rule |
| `Tests/AppUninstallerTests` | Window layout tests (macOS only) |
| `Support` | App bundle metadata and the icon, with its SVG source |
| `scripts/build-app.sh` | Builds and signs the `.app` |
| `.github/workflows/ci.yml` | Tests and builds on macOS |
