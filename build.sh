#!/bin/sh
# Builds "NBA Scores.app" and copies it to /Applications.
set -e
cd "$(dirname "$0")"
APP="build/NBA Scores.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -o "$APP/Contents/MacOS/NBAScores" Sources/*.swift -framework Cocoa
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>NBA Scores</string>
  <key>CFBundleIdentifier</key><string>com.nbascores.app</string>
  <key>CFBundleExecutable</key><string>NBAScores</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
# Copy to /Applications (or ~/Applications if /Applications isn't writable).
DIR=/Applications
[ -w "$DIR" ] || { DIR="$HOME/Applications"; mkdir -p "$DIR"; }
rm -rf "$DIR/NBA Scores.app" && ditto "$APP" "$DIR/NBA Scores.app"
printf '%s\n' "$DIR/NBA Scores.app" > build/installed-path
echo "Installed $DIR/NBA Scores.app"
