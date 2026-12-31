# Burrow

A Mac window for [Mole](https://github.com/tw93/Mole), the `mo` cleanup tool. Needs `brew install mole`.

    scripts/install.sh     # build, sign and install /Applications/Burrow.app
    swift test             # parser and list checks, plus read-only checks against the installed Mole

## How it works
- Reading and previews run `mo` in the background (`Mole.swift`) and are shown as lists (`DryRun.swift`).
- Everything that changes the Mac runs in the terminal panel (`TerminalPanel.swift`), so Mole asks its
  own questions and takes the admin password itself. The button stays off until those exact options
  have been previewed.
- Burrow never deletes your files itself. It edits two of Mole's lists (protected paths and project folders)
  and clears Mole's week-old size measurements, so "Scan Again" really measures again.
- Mole's text can change between versions. "Mole's Text" on every preview shows the original.

`BURROW_SNAPSHOT=<folder>` makes the app draw its pages to PNG files and quit.
