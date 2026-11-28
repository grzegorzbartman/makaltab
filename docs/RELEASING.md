# Releasing makaltab

A release is a git tag named `vX.Y.Z`. There are no binary artifacts. The installer and `makaltab-update`
build the latest tag on the user's Mac.

## Prepare `main`

Never change `CFBundleIdentifier`. If it changes, macOS drops every user's permission grant.

1. Check that CI is green on `main`.
2. On `main`, bump `CFBundleShortVersionString` in `Info.plist` to the new version.

## Choose the version number

Pick the part of the semver number to bump:

| Part | When to bump it |
|---|---|
| patch | Bug fixes and macOS compatibility |
| minor | A rare change in behavior |
| major | Probably never |

## Cut the release

Create the tag and the GitHub release from `main`:

```bash
gh release create vX.Y.Z --target main --generate-notes
```

## Verify the release

On a Mac with makaltab installed, run `makaltab-update` twice:

```bash
makaltab-update   # reports the new tag, rebuilds, restarts
makaltab-update   # "Already up to date"
```

Check that the permission is still granted with no new prompt, and that ⌘⇥ works.
