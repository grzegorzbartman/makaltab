#!/bin/bash
# Remove makaltab and give the system ⌘⇥ back.
set -euo pipefail

APP="$HOME/Applications/Makaltab.app"
LABEL="io.github.grzegorzbartman.makaltab"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -x Makaltab 2>/dev/null || true
# Turning the system ⌘⇥ off survives our process, so switch it back on explicitly.
if [ -x "$APP/Contents/MacOS/Makaltab" ]; then "$APP/Contents/MacOS/Makaltab" --restore; fi

rm -rf "$APP" "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -f "$HOME/.local/bin/makaltab-update" "$HOME/.local/bin/makaltab-uninstall"
rm -rf "$HOME/.local/share/makaltab"
echo "makaltab removed."
echo "Optional: remove it from Privacy & Security > Device Control and Data Access, and delete the"
echo "\"makaltab local signing\" certificate in Keychain Access."
