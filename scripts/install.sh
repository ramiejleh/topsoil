#!/usr/bin/env bash
# Builds Burrow and installs it as /Applications/Burrow.app. Run it again after any change.
#   scripts/install.sh --build-only   builds build/Burrow.app without installing it
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE"
swift build -c release
BIN="$(swift build -c release --show-bin-path)"
APP="$HERE/build/Burrow.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Burrow" "$APP/Contents/MacOS/Burrow"
if [[ ! -f build/Burrow.icns || scripts/make-icon.swift -nt build/Burrow.icns || Sources/Burrow/MoleFigure.swift -nt build/Burrow.icns ]]; then
  swiftc -parse-as-library -o build/make-icon scripts/make-icon.swift Sources/Burrow/MoleFigure.swift
  build/make-icon build/Burrow.iconset
  iconutil -c icns build/Burrow.iconset -o build/Burrow.icns
fi
cp build/Burrow.icns "$APP/Contents/Resources/Burrow.icns"
WHY="Mole measures and cleans files here, only after you approve a preview."
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Burrow</string>
  <key>CFBundleDisplayName</key><string>Burrow</string>
  <key>CFBundleIdentifier</key><string>com.archrx.burrow</string>
  <key>CFBundleExecutable</key><string>Burrow</string>
  <key>CFBundleIconFile</key><string>Burrow</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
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
# Signed with this Mac's own development identity, or ad hoc without one.
ID="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')"
codesign --force --options runtime --entitlements scripts/Burrow.entitlements -s "${ID:--}" "$APP"
[[ "${1:-}" == "--build-only" ]] && exit 0
ditto "$APP" /Applications/Burrow.app
codesign --verify --deep --strict /Applications/Burrow.app
echo "Installed /Applications/Burrow.app"
