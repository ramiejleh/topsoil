# Contributing

Bug reports and pull requests are welcome. For anything bigger than a fix, open an issue first so we can agree on it.
Problems with what Mole finds or removes belong in [Mole's own repo](https://github.com/tw93/Mole/issues).

You need a Mac with macOS 26 and Xcode 26 or newer.

    scripts/install.sh     # build, sign and install /Applications/Topsoil.app
    swift test             # parser and list checks, plus read-only checks against the installed Mole

`TOPSOIL_TEST_INSTALL=1 swift test --filter InstallTests` also downloads Mole for real, into a temporary home folder.

Topsoil removes things from people's Macs, so please keep to these rules:
- Topsoil never deletes the user's files itself. Mole does, after the user has seen what goes.
- When something is not as expected, stop and remove nothing.
- Try changes to cleaning with `scripts/pretend-mo` (see below), not on your own files.

By contributing you agree that your work is released under the GPL-3.0.

## Simple and advanced
Both have every tool. Simple (`SimplePages.swift`), which Topsoil starts with, uses plain words and never a terminal.
- Project files, installers and Intel code are one page to pick from (`PickPage`), the same in both. Mole scans once and
  then waits at its own list in a windowless terminal (`Chooser.swift`). The user's choice is ticked in that same list, so
  there is no second scan. Topsoil reads every row back, and checks the number in Mole's last question before it answers.
  If anything differs it stops and nothing is removed. Mole itself checks that each item is unchanged since the scan.
- The simple clean only takes what is plainly a cache, a log or temporary (`Owner.isClearlyCache`). Everything else Mole
  would delete, and the Trash unless ticked, goes on Mole's own keep list for the length of the clean (`KeepList.swift`).
  The user's list is put back afterwards, or at the next start if Topsoil was stopped halfway. It does not clean system caches.
- An uninstall runs in a terminal out of sight. Topsoil answers Mole's one question after the user said yes, and shows the
  terminal only when the admin password is needed.
- Settings, "Show advanced options" adds the terminal, Mole's own texts, single files, and options that need some knowledge.

## How it works
- Reading and previews run `mo` in the background (`Mole.swift`) and are shown as lists (`DryRun.swift`).
- In advanced mode, clean, tune-up and uninstall run in the terminal panel (`TerminalPanel.swift`), so Mole asks its
  own questions and takes the admin password itself. The button stays off until those exact options
  have been previewed.
- Topsoil never deletes your files itself. It edits Mole's lists (protected paths and project folders)
  and clears Mole's week-old size measurements, so "Scan Again" really measures again.
- Mole's text can change between versions. "Mole's text" on every preview shows the original.

## How it looks
Topsoil is drawn as a piece of ground (`Theme.swift`): sky above, earth below, day in light mode and night in dark.
Home (`HomePage.swift`) is a cut through the disk. Free space is the sky, and each layer is as thick as it is big.
Health (`HealthPage.swift`) is a garden on the same ground: the sun is the score, each plant a processor core, and memory, disk and
battery lie below. It moves briefly with each reading and is still in between, so it does not keep the Mac busy itself.
Every owner keeps its colour on every page; the colours are checked for colour-blind readers.
The mole (`MoleFigure.swift`) is calm, digging or happy. On Home it looks out from behind a heap of earth. The app icon, a hill with a burrow in it, is drawn by `scripts/make-icon.swift`.

## Checking it
These work in debug builds only (`swift build`), not in the installed app.
`TOPSOIL_SNAPSHOT=<folder>` makes the app draw its pages to PNG files and quit. `TOPSOIL_LAYOUT=1` checks that the
terminal always fits the window, and `TOPSOIL_CLICKS="192,26"` clicks points and prints the page each one led to.
`TOPSOIL_STALLS=<a clean-list.txt>` walks through the app with that scan loaded and prints how long the window froze at each step.
`TOPSOIL_STORY=<folder>` walks through simple mode, from scan to uninstall, and draws each step. It needs a stand-in for Mole:
set `TOPSOIL_MO` to a copy of `scripts/pretend-mo` that has Mole's `lib/core/base.sh` beside it, and `TOPSOIL_CONFIG` to an empty folder.
`TOPSOIL_INSTALL=<folder>` with `TOPSOIL_MO` set to a file that does not exist presses Install Mole and draws each step.

## Making a release
1. Put the new version in `VERSION` and commit.
2. `scripts/release.sh` builds, signs and notarizes `build/Topsoil-<version>.dmg`. It needs a Developer ID certificate.
3. `gh release create v<version> build/Topsoil-<version>.dmg`
