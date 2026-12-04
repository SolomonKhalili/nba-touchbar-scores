#!/bin/sh
# Removes NBA Scores: stops it, removes the start-at-login file and the app.
launchctl bootout "gui/$(id -u)/com.nbascores.app" 2>/dev/null || true
pkill -x NBAScores 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/com.nbascores.app.plist"
rm -rf "/Applications/NBA Scores.app" "$HOME/Applications/NBA Scores.app"
echo "NBA Scores removed."
