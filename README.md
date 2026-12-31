# Burrow

A Mac window for [Mole](https://github.com/tw93/Mole), the `mo` cleanup tool. Needs `brew install mole`.

    scripts/install.sh     # build, sign and install /Applications/Burrow.app
    swift test             # parser and list checks, plus read-only checks against the installed Mole

## Simple and advanced
Burrow starts simple (`SimplePages.swift`): find junk, see it in plain words, clean it. No terminal and no file lists.
- The simple clean only takes what is plainly a cache, a log or temporary (`Owner.isClearlyCache`). Everything else Mole
  would delete, and the Trash unless ticked, goes on Mole's own keep list for the length of the clean (`KeepList.swift`).
  The user's list is put back afterwards, or at the next start if Burrow was stopped halfway. It does not clean system caches.
- An uninstall runs in a terminal out of sight. Burrow answers Mole's one question after the user said yes, and shows the
  terminal only when the admin password is needed.
- Settings, "Show every tool" turns on the advanced side, which is described below.

## How it works
- Reading and previews run `mo` in the background (`Mole.swift`) and are shown as lists (`DryRun.swift`).
- In advanced mode, everything that changes the Mac runs in the terminal panel (`TerminalPanel.swift`), so Mole asks its
  own questions and takes the admin password itself. The button stays off until those exact options
  have been previewed.
- Burrow never deletes your files itself. It edits Mole's lists (protected paths and project folders)
  and clears Mole's week-old size measurements, so "Scan Again" really measures again.
- Mole's text can change between versions. "Mole's text" on every preview shows the original.

## How it looks
Burrow is drawn as a piece of ground (`Theme.swift`): sky above, earth below, day in light mode and night in dark.
Home (`HomePage.swift`) is a cut through the disk. Free space is the sky, and each layer is as thick as it is big.
Every owner keeps its colour on every page; the colours are checked for colour-blind readers.
The mole (`MoleFigure.swift`) is calm, digging or happy. The app icon is made from the same file.

## Checking it
These work in debug builds only (`swift build`), not in the installed app.
`BURROW_SNAPSHOT=<folder>` makes the app draw its pages to PNG files and quit. `BURROW_LAYOUT=1` checks that the
terminal always fits the window, and `BURROW_CLICKS="192,26"` clicks points and prints the page each one led to.
`BURROW_STALLS=<a clean-list.txt>` walks through the app with that scan loaded and prints how long the window froze at each step.
`BURROW_STORY=<folder>` walks through simple mode, from scan to uninstall, and draws each step. It needs a stand-in for Mole:
set `BURROW_MO` to a copy of `scripts/pretend-mo` that has Mole's `lib/core/base.sh` beside it, and `BURROW_CONFIG` to an empty folder.
