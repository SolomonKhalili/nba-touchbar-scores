#!/bin/sh
# Test the Touch Bar layout with made-up games.
#   ./mock.sh 1      show 1 made-up game (any number from 0 to 15)
#   ./mock.sh off    back to the real scores
set -e
cd "$(dirname "$0")"
APP="$(cat build/installed-path 2>/dev/null || echo "/Applications/NBA Scores.app")/Contents/MacOS/NBAScores"
AGENT="$HOME/Library/LaunchAgents/com.nbascores.app.plist"
launchctl bootout "gui/$(id -u)/com.nbascores.app" 2>/dev/null || true
pkill -x NBAScores 2>/dev/null || true
sleep 1
if [ "$1" = "off" ] || [ -z "$1" ]; then
  launchctl bootstrap "gui/$(id -u)" "$AGENT"
  echo "Back to real scores."
else
  nohup "$APP" --mock "$1" >/dev/null 2>&1 &
  echo "Showing $1 made-up game(s). Tap the NBA logo to see them. Run ./mock.sh off when you're done."
fi
