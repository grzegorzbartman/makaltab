#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Makaltab.app
IDENTITY="${MAKALTAB_SIGN_IDENTITY:-makaltab local signing}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
read -ra extra_flags <<< "${SWIFT_FLAGS:-}"
swiftc -O ${extra_flags[@]+"${extra_flags[@]}"} -target arm64-apple-macos27 -framework AppKit \
    -F /System/Library/PrivateFrameworks -framework SkyLight src/*.swift -o "$APP/Contents/MacOS/Makaltab"

if grep -q "\"$IDENTITY\"" <<< "$(security find-identity -p codesigning)"; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "note: no \"$IDENTITY\" certificate, signing ad-hoc (Accessibility must be re-granted after each build)"
    codesign --force --sign - "$APP"
fi
echo "built $APP"
