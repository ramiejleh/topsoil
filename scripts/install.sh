#!/usr/bin/env bash
# Builds Topsoil and installs it as /Applications/Topsoil.app. Run it again after any change.
#   scripts/install.sh --build-only   builds build/Topsoil.app without installing it
#   scripts/install.sh --release      the same for Intel and Apple silicon, signed for others (used by release.sh)
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE"
ARGS=(-c release)
[[ "${1:-}" == "--release" ]] && ARGS+=(--arch arm64 --arch x86_64)
swift build "${ARGS[@]}"
BIN="$(swift build "${ARGS[@]}" --show-bin-path)"
APP="$HERE/build/Topsoil.app"
# macOS protects a notarized app from changes once it was opened, so every release is put together in a folder of its own.
if [[ "${1:-}" == "--release" ]]; then
  APP="$HERE/build/$(cat VERSION)/Topsoil.app"
  [[ ! -e "$APP" ]] || { echo "$APP is already there. Move it to the Trash to build it again." >&2; exit 1; }
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Topsoil" "$APP/Contents/MacOS/Topsoil"
if [[ ! -f build/Topsoil.icns || scripts/make-icon.swift -nt build/Topsoil.icns || Sources/Topsoil/MoleFigure.swift -nt build/Topsoil.icns ]]; then
  swiftc -parse-as-library -o build/make-icon scripts/make-icon.swift Sources/Topsoil/MoleFigure.swift
  build/make-icon build/Topsoil.iconset
  iconutil -c icns build/Topsoil.iconset -o build/Topsoil.icns
fi
cp build/Topsoil.icns "$APP/Contents/Resources/Topsoil.icns"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
cp .build/checkouts/SwiftTerm/LICENSE "$APP/Contents/Resources/SwiftTerm LICENSE.txt"
WHY="Mole measures and cleans files here, only after you approve a preview."
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Topsoil</string>
  <key>CFBundleDisplayName</key><string>Topsoil</string>
  <key>CFBundleIdentifier</key><string>com.archrx.topsoil</string>
  <key>CFBundleExecutable</key><string>Topsoil</string>
  <key>CFBundleIconFile</key><string>Topsoil</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$(cat VERSION)</string>
  <key>CFBundleVersion</key><string>$(git rev-list --count HEAD)</string>
  <key>NSHumanReadableCopyright</key><string>Free software under the GPL-3.0. Not affiliated with Mole.</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Mole asks other apps to quit, and uses Finder to move things to the Trash.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>$WHY</string>
  <key>NSDesktopFolderUsageDescription</key><string>$WHY</string>
  <key>NSDocumentsFolderUsageDescription</key><string>$WHY</string>
  <key>NSRemovableVolumesUsageDescription</key><string>$WHY</string>
</dict></plist>
PLIST
sign() { codesign --force --options runtime --entitlements scripts/Topsoil.entitlements "$@" "$APP"; }
identity() { security find-identity -v -p codesigning | awk -F'"' -v kind="$1" '$2 ~ kind {print $2; exit}'; }
if [[ "${1:-}" == "--release" ]]; then
  ID="$(identity "Developer ID Application")"
  [[ -n "$ID" ]] || { echo "A release needs a Developer ID Application certificate." >&2; exit 1; }
  sign --timestamp -s "$ID"
  exit 0
fi
# Signed with this Mac's own development identity, or ad hoc without one.
ID="$(identity "Apple Development")"
sign -s "${ID:--}"
[[ "${1:-}" == "--build-only" ]] && exit 0
ditto "$APP" /Applications/Topsoil.app
codesign --verify --deep --strict /Applications/Topsoil.app
echo "Installed /Applications/Topsoil.app"
