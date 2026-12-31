# Burrow

A Mac window for [Mole](https://github.com/tw93/Mole), the `mo` cleanup tool. Needs `brew install mole`.

    scripts/install.sh     # build, sign and install /Applications/Burrow.app
    swift test             # parser and list checks, plus read-only checks against the installed Mole

## Simple and advanced
Both have every tool. Simple (`SimplePages.swift`), which Burrow starts with, uses plain words and never a terminal.
- Project files, installers and Intel code are one page to pick from (`PickPage`), the same in both. Mole scans once and
  then waits at its own list in a windowless terminal (`Chooser.swift`). The user's choice is ticked in that same list, so
  there is no second scan. Burrow reads every row back, and checks the number in Mole's last question before it answers.
  If anything differs it stops and nothing is removed. Mole itself checks that each item is unchanged since the scan.
- The simple clean only takes what is plainly a cache, a log or temporary (`Owner.isClearlyCache`). Everything else Mole
  would delete, and the Trash unless ticked, goes on Mole's own keep list for the length of the clean (`KeepList.swift`).
  The user's list is put back afterwards, or at the next start if Burrow was stopped halfway. It does not clean system caches.
- An uninstall runs in a terminal out of sight. Burrow answers Mole's one question after the user said yes, and shows the
  terminal only when the admin password is needed.
- Settings, "Show advanced options" adds the terminal, Mole's own texts, single files, and options that need some knowledge.

## How it works
- Reading and previews run `mo` in the background (`Mole.swift`) and are shown as lists (`DryRun.swift`).
- In advanced mode, clean, tune-up and uninstall run in the terminal panel (`TerminalPanel.swift`), so Mole asks its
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
