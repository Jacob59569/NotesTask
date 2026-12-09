#!/bin/bash
# Builds a release .dmg for GitHub Releases: open it, drag NotesTask into Applications.
#
#   ./scripts/package_dmg.sh 0.1.0
#
# Result: build/NotesTask-0.1.0.dmg
# Tries a universal app (Apple Silicon + Intel); falls back to this Mac's architecture.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-0.1.0}"
APP="build/NotesTask.app"
DMG="build/NotesTask-${VERSION}.dmg"
STAGE="build/dmg"

echo "→ Building arm64…"
swift build -c release --triple arm64-apple-macosx14.0
ARM_BIN="$(swift build -c release --triple arm64-apple-macosx14.0 --show-bin-path 2>/dev/null)/NotesTask"

BIN="build/NotesTask-bin"
mkdir -p build
echo "→ Building x86_64…"
if swift build -c release --triple x86_64-apple-macosx14.0 >/dev/null 2>&1; then
    X86_BIN="$(swift build -c release --triple x86_64-apple-macosx14.0 --show-bin-path 2>/dev/null)/NotesTask"
    lipo -create "${ARM_BIN}" "${X86_BIN}" -output "${BIN}"
    echo "  universal binary (Apple Silicon + Intel)"
else
    cp "${ARM_BIN}" "${BIN}"
    echo "  Intel build not available here: Apple Silicon only"
fi

echo "→ Packaging ${APP}…"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp Resources/AppIcon.icns "${APP}/Contents/Resources/AppIcon.icns"
cp "${BIN}" "${APP}/Contents/MacOS/NotesTask"
rm -f "${BIN}"

cat > "${APP}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>NotesTask</string>
    <key>CFBundleDisplayName</key><string>NotesTask</string>
    <key>CFBundleIdentifier</key><string>app.notestask.NotesTask</string>
    <key>CFBundleExecutable</key><string>NotesTask</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

codesign --force --sign - "${APP}" >/dev/null

echo "→ Creating ${DMG}…"
rm -rf "${STAGE}" "${DMG}"
mkdir -p "${STAGE}"
cp -R "${APP}" "${STAGE}/"
ln -s /Applications "${STAGE}/Applications"
hdiutil create -volname "NotesTask ${VERSION}" -srcfolder "${STAGE}" -ov -format UDZO "${DMG}" >/dev/null
rm -rf "${STAGE}"

echo "✓ Done: ${DMG}"
echo "  Attach it to the GitHub release v${VERSION}."
