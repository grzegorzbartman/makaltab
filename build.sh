#!/bin/bash
# Builds build/Makaltab.app with swiftc (no Xcode project).
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Makaltab.app
IDENTITY="${MAKALTAB_SIGN_IDENTITY:-makaltab local signing}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
# shellcheck disable=SC2086 # SWIFT_FLAGS is a list of flags
swiftc -O ${SWIFT_FLAGS:-} -target arm64-apple-macos27 -framework AppKit src/*.swift -o "$APP/Contents/MacOS/Makaltab"

# A stable certificate keeps the Accessibility grant across rebuilds; ad-hoc loses it every time.
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "note: no \"$IDENTITY\" certificate, signing ad-hoc (Accessibility must be re-granted after each build)"
    codesign --force --sign - "$APP"
fi
echo "built $APP"
