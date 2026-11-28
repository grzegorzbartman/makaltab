# Releasing makaltab

Releases are git tags (`vX.Y.Z`). There are no binary artifacts: the installer and `makaltab-update` build from
the latest tag on the user's Mac.

## Before tagging

- CI is green on `main`.
- Bump `CFBundleShortVersionString` in `Info.plist` to the new version, on `main`.
- Never change `CFBundleIdentifier`: macOS would drop every user's permission grant.

## Semver

- **patch**: bug fixes and macOS compatibility.
- **minor**: a rare change in behavior.
- **major**: probably never.

## Cut the release

```bash
gh release create v0.1.0 --target main --generate-notes
```

## Verify

On an installed Mac:

```bash
makaltab-update   # reports the new tag, rebuilds, restarts
makaltab-update   # "Already up to date"
```

Then check that the permission is still granted (no prompt) and that ⌘⇥ works.
