#!/bin/bash
# Builds NotesTask.app into ./build. Needs Xcode or the Command Line Tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/NotesTask.app"

echo "→ Building (${CONFIG})…"
swift build -c "${CONFIG}"
BIN="$(swift build -c "${CONFIG}" --show-bin-path 2>/dev/null)/NotesTask"

echo "→ Packaging ${APP}…"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp Resources/AppIcon.icns "${APP}/Contents/Resources/AppIcon.icns"
cp "${BIN}" "${APP}/Contents/MacOS/NotesTask"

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
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

# Ad-hoc signature so macOS runs the locally built app.
codesign --force --sign - "${APP}" >/dev/null
echo "✓ Done: ${APP}"
echo "  Run:     open ${APP}"
echo "  Install: cp -R ${APP} /Applications/"
