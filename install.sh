#!/bin/sh
# One-command install: builds NBA Scores, puts it in Applications, starts it now and at every login.
set -e
cd "$(dirname "$0")"

if ! sysctl -n hw.model | grep -q "MacBookPro"; then
  echo "Note: NBA Scores needs a MacBook Pro with a Touch Bar."
fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "The Swift compiler is missing. Install Apple's free Command Line Tools, then run ./install.sh again:"
  echo "  xcode-select --install"
  exit 1
fi

./build.sh
APP_PATH="$(cat build/installed-path)"

# Start at login (a LaunchAgent: a small file that tells macOS to open the app when you log in).
AGENT="$HOME/Library/LaunchAgents/com.nbascores.app.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.nbascores.app</string>
  <key>ProgramArguments</key><array><string>$APP_PATH/Contents/MacOS/NBAScores</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST

# (Re)start it now.
launchctl bootout "gui/$(id -u)/com.nbascores.app" 2>/dev/null || true
pkill -x NBAScores 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "Done. The NBA logo is now on the left of your Touch Bar. Tap it for today's games."
