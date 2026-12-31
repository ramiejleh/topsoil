<div align="center">

<img src="docs/icon.png" width="128" height="128" alt="Topsoil icon: a green hill with a burrow in it">

# Topsoil

**See what fills your Mac, and clear what you don't need.**<br>
A free window for [Mole](https://github.com/tw93/Mole), the open source `mo` cleanup tool. No terminal needed.

[![Latest release](https://img.shields.io/github/v/release/ramiejleh/topsoil?label=release&color=3d7033)](https://github.com/ramiejleh/topsoil/releases/latest)
[![Tests](https://github.com/ramiejleh/topsoil/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/ramiejleh/topsoil/actions/workflows/test.yml)
[![License: GPL v3](https://img.shields.io/badge/license-GPL%20v3-blue.svg)](LICENSE)
[![macOS 26 or newer](https://img.shields.io/badge/macOS-26%2B-1C1C1F?logo=apple&logoColor=white)](#install)
[![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white)](Package.swift)
[![Downloads](https://img.shields.io/github/downloads/ramiejleh/topsoil/total?color=8a4f16)](https://github.com/ramiejleh/topsoil/releases)

[![Download for Mac](https://img.shields.io/badge/Download_for-Mac-3d7033?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/ramiejleh/topsoil/releases/latest)

[![Sponsor on GitHub](https://img.shields.io/badge/Sponsor-EA4AAA?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/ramiejleh)
[![Support on Ko-fi](https://img.shields.io/badge/Ko--fi-FF6433?logo=kofi&logoColor=white)](https://ko-fi.com/ramiejleh)

<img src="docs/home-dark.png" width="820" alt="Topsoil's home page: the disk drawn as layers of ground">

</div>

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

If Topsoil is useful to you, you can support its development on [GitHub Sponsors](https://github.com/sponsors/ramiejleh) or
[Ko-fi](https://ko-fi.com/ramiejleh). That supports Topsoil, not Mole.

## License
[GPL-3.0](LICENSE). The terminal inside is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), under the MIT license.
