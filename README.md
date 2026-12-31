# Topsoil

A free Mac app that shows what fills your disk and clears what you don't need. It is a window for
[Mole](https://github.com/tw93/Mole), the open source `mo` cleanup tool, so you never have to open a terminal.

![Topsoil's home page: the disk drawn as layers of ground](docs/home-dark.png)

## Install
1. Download the `.dmg` from the [latest release](https://github.com/ramiejleh/topsoil/releases/latest) and drag Topsoil to Applications.
2. Open it. If Mole is not on your Mac yet, press **Install Mole**. Topsoil uses Homebrew if you have it, and
   Mole's own install script if you don't.

Needs macOS 26 or newer. The app is signed and notarized by Apple. It is built for Apple silicon and Intel, but has not been tried on an Intel Mac.
To let it look in protected folders, turn on Full Disk Access for Topsoil; its Settings page takes you there.

## What it does
- **Clean**: temporary files, old project files, installers, and Intel code that your Mac never uses.
- **Apps**: uninstalls an app together with what it left around.
- **Disk**: a map of what takes up space, and whose it is.
- **Health**: how your Mac is doing, drawn as a garden where every processor core is a plant, and a tune-up.
- **History**: what was removed, and when.

![The Health page: plants for processor cores, and memory, disk and battery underground](docs/health-dark.png)

It starts simple. "Show advanced options" in Settings adds Mole's own terminal, every single file, and finer choices.

## Is it safe?
Looking never deletes anything, and nothing goes until you say so. Topsoil does not delete your files itself: Mole does, with its own
safety rules. The simple clean only takes what is plainly a cache, a log or temporary. Cleaned files are gone for good;
most uninstalled apps go to the Trash. Files you want left alone go on the Protected list.

Topsoil has no accounts, no ads and no tracking.

## Topsoil and Mole
Topsoil is an independent project. It is not made, endorsed or supported by the people behind Mole, and "Mole" is their trademark.
It runs the `mo` command you install and contains none of Mole's code. All the credit for the cleaning goes to
[tw93 and Mole's contributors](https://github.com/tw93/Mole). They also sell their own [Mole app for Mac](https://mole.fit), and
buying it is a good way to support their work.

## Helping out
See [CONTRIBUTING.md](CONTRIBUTING.md) for building it and how it works, and [SECURITY.md](SECURITY.md) for reporting a vulnerability.

## License
[GPL-3.0](LICENSE). The terminal inside is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), under the MIT license.
