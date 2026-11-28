# AGENTS.md

Instructions for AI agents working on makaltab. Read all of it before changing anything.

makaltab is a deliberately tiny ⌘⇥ window switcher for macOS 27: hold ⌘, press ⇥, pick a window from a list
(app icon and window title), release ⌘. The value of the project is that it stays small, readable and asks for
exactly one permission. A change that makes it bigger, more configurable or more clever is a regression, even
when it works.

## What kind of work is welcome

- **Bug fixes**, with the smallest change that fixes the cause.
- **macOS compatibility**, when a new macOS version breaks something.
- **Simplifications** that delete code without changing behavior.

Everything else is out of scope: settings, preferences, new shortcuts, thumbnails, search, window actions,
other layouts, app exceptions, other macOS Spaces, gestures, localization, updater frameworks, analytics,
distribution channels other than building from source. If you are asked for one of these, say it conflicts with
this file and ask the maintainer to confirm before writing code.

## Hard rules

1. **One permission: Accessibility** (System Settings → Privacy & Security → *Device Control and Data Access* on
   macOS 27). Never add screen capture (ScreenCaptureKit, `CGWindowListCreateImage`, `screencapture`), camera,
   microphone or audio APIs, and never add `NS…UsageDescription` keys to `Info.plist`.
   `scripts/check-permissions.sh` enforces this and runs in CI. Do not weaken it.
2. **Always give the system ⌘⇥ back.** `setSystemCommandTab(enabled: false)` outlives the process. Every exit
   path must re-enable it: `atexit`, the signal handlers in `main.swift`, `--restore`, `uninstall.sh`. Any new
   exit path must do the same.
3. **The event tap callback must stay fast and side-effect free.** It runs for every key press on the system.
   No I/O, no logging, no AX calls inside `Hotkey.handle`. Swallow only ⌘⇥ / ⌘⇧⇥, and the session keys
   (⎋ ↩ arrows) while a session is active. Never swallow `flagsChanged`. Keep the `tapDisabledByTimeout`
   re-enable.
4. **macOS 27, Apple Silicon only.** No `#available` checks, no code paths for older systems.
5. **No dependencies and no build system.** `build.sh` compiles `src/*.swift` with `swiftc`. No Xcode project,
   SwiftPM, CocoaPods, Makefile or third-party code.
6. **Main thread only.** AppKit, the event tap and the AX calls all run on the main run loop. The only exception
   is the update check in `Menu.swift`, which runs `git` on a global queue and hands the result back to the main
   queue. Do not add more background work, `async`/`await`, actors or Swift 6 strict concurrency.
7. **Private APIs live only in `src/Private.swift`.** Adding one needs a strong reason, a note on who else
   uses it (AltTab, AeroSpace, yabai) and a check that it does not need SIP disabled or another permission.
8. **Never change `CFBundleIdentifier`** (`io.github.grzegorzbartman.makaltab`). macOS keys the permission to
   it, and every user would lose their grant.
9. **All tunable values live in `src/Config.swift`.** They mirror AltTab's "Titles" style at size "Small". Do
   not scatter magic numbers.
10. **Size budget: about 600 lines of Swift in total** (`wc -l src/*.swift`, about 550 today). Prefer deleting
    code to adding it. Do not add files unless one of the existing ones clearly does not fit.

## Code map

| File | Responsibility |
|---|---|
| `src/main.swift` | Entry point, `--list` / `--restore`, exit handling, permission wait, wiring |
| `src/Menu.swift` | Menu bar icon: version, update status (`git fetch --tags` in the install checkout, like makaron), Update…, Quit |
| `src/Hotkey.swift` | Session event tap: ⌘⇥ session start, moves, commit on ⌘ release, cancel |
| `src/Windows.swift` | Window list (CGWindowList for order, AX for titles and elements) and focusing a window |
| `src/Panel.swift` | Non-activating `NSPanel` with the list, layout and highlight, delayed show |
| `src/Config.swift` | Every size, delay and ratio |
| `src/Private.swift` | `_AXUIElementGetWindow`, `CGSSetSymbolicHotKeyEnabled` |
| `build.sh` | Compile, assemble `build/Makaltab.app`, sign (local certificate if present, else ad-hoc) |
| `install.sh` | Clone or use a checkout, certificate, build, install to `~/Applications`, LaunchAgent, links |
| `bin/makaltab-update` | Fetch tags, check out the newest `vX.Y.Z`, re-run `install.sh` |
| `uninstall.sh` | Stop, `--restore`, remove everything |
| `scripts/signing-cert.sh` | Create the "makaltab local signing" certificate in the login keychain |
| `scripts/check-permissions.sh` | Guard for rule 1 |

Data flow for one ⌘⇥ session: `Hotkey.onStart` → `Windows.list()` → `Panel.show` (shown after
`Config.showDelay`) → `onMove` → `Panel.select` → ⌘ released → `onCommit` → `Panel.hide` + `Windows.focus`.

## Facts learned the hard way

Each of these cost time to find. Do not "fix" them away.

- **No titles without AX.** `kCGWindowName` is empty unless the app has Screen Recording, so titles come from
  `kAXTitleAttribute`. With no permission, `Windows.list()` falls back to app names.
- **No focusing without AX.** Tested on macOS 27.2: without the permission, neither the private
  `_SLPSSetFrontProcessWithOptions` path nor `NSRunningApplication.activate()` brought a specific window
  forward. `Windows.focus` uses AX (`kAXFrontmostAttribute`, `kAXMainAttribute`, `kAXRaiseAction`).
- **No thumbnails on purpose.** Since macOS 15, every pixel capture through ScreenCaptureKit triggers a
  recurring "bypass the system private window picker … screen and audio" consent, on top of Screen Recording.
- **The AX timeout is global.** `main.swift` sets 0.1 s on the system-wide element, which covers every AX call.
  A timeout set on one app element does not cover the window elements read from it, so a hung app could block
  a title read for the 6 s default.
- **The first `Windows.list()` costs about 350 ms**, later calls 2 to 20 ms. `startTap` does a warm-up call.
- **The permission is tied to the signature.** An ad-hoc build gets a new signature every time, so a rebuild
  silently revokes the permission. The local certificate keeps the signature stable. Verified on macOS 27.2.1:
  with the certificate, a rebuild and reinstall went straight to "ready", with no new prompt.
- **A stale permission entry looks granted but is not.** After any signature change (an ad-hoc rebuild, or the
  first install with the certificate after running ad-hoc builds from `build/`), *Device Control and Data
  Access* still shows Makaltab switched on. That entry belongs to the old signature. The new build gets no
  permission, and macOS does **not** prompt again because it thinks the app is already listed. The symptom is a
  log that keeps saying "waiting for Accessibility permission" while the switch is on. Toggling the switch does
  not help. Fix: `tccutil reset Accessibility io.github.grzegorzbartman.makaltab`, then
  `launchctl kickstart -k gui/$(id -u)/io.github.grzegorzbartman.makaltab` (or relaunch the app). macOS then
  prompts fresh, and the human grants it once. `install.sh` resets automatically only when it sees the old
  `~/Applications/Makaltab.app` with a different signature. It cannot see builds run from `build/`, so after
  development runs the human may still need this reset. Ask before running `tccutil`.
- **The panel must not activate the app.** It is a `.nonactivatingPanel` at `.popUpMenu` level, so the window
  the user came from keeps focus until ⌘ is released, and AeroSpace does not tile it.
- **macOS 27.3 splits *Device Control and Data Access*** into *System & App Protection Override* and
  *Accessibility*. When that ships, check which one Makaltab needs and update README and install messages. A
  possible follow-up is moving the hotkey to Carbon `RegisterEventHotKey` plus `CGEventSource.flagsState`
  polling, so the app no longer reads the key stream. It is not done yet.

## How to verify a change

What you can run yourself:

```bash
SWIFT_FLAGS=-warnings-as-errors ./build.sh            # must build with no warnings
scripts/check-permissions.sh                          # must print "ok"
shellcheck --severity=warning build.sh install.sh uninstall.sh bin/makaltab-update scripts/*.sh
build/Makaltab.app/Contents/MacOS/Makaltab --list     # window list and timing
wc -l src/*.swift                                     # stay within budget
```

What you cannot do, so ask the human for it:

- **Press keys.** Synthetic key events from the agent shell are blocked (`osascript` has no Accessibility), and
  the agent cannot see the screen. Ask the human to run the manual checklist below and report back.
- **Grant permissions.** Never toggle privacy settings, approve dialogs, or run `tccutil`, `security`,
  `scripts/signing-cert.sh`, `install.sh`, `uninstall.sh` or `launchctl` against the user's real setup
  without asking first. They change the keychain, privacy grants or login items.
- **Quit other apps.** Ask before quitting AltTab or anything else.

Warn the human before rebuilding a build they are running from `build/` with an ad-hoc signature: the rebuild
revokes its permission.

Manual checklist (macOS 27, after granting the permission):

1. ⌘⇥ shows the list after about 100 ms, and the system app switcher does not appear.
2. A quick ⌘⇥ switches to the previous window with no list.
3. ⇥, ⇧⇥ and arrows move the selection. Releasing ⌘ focuses exactly that window, including one of two
   windows of the same app.
4. ⎋ closes the list without switching. ↩ and a click switch right away.
5. The list is readable in light and dark mode, and shows on the screen of the frontmost window.
6. The menu bar menu shows the version and "Up to date" (or "Update to vX.Y.Z…" with a download icon when a
   newer tag exists). Quit Makaltab, then the system ⌘⇥ works again.
7. With AeroSpace: windows from other workspaces are listed, and picking one switches workspace.

## Code style

- Swift 5 language mode, plain AppKit. Small free functions and `enum` namespaces over class hierarchies.
- Comments explain *why* (platform quirks, invariants), not what the next line does.
- No force unwraps except where the API guarantees a value (the event tap `refcon`).
- User-facing strings, code, comments and docs are in English.
- Keep the shell scripts POSIX-friendly bash with `set -euo pipefail`, and clean under `shellcheck`.

## Git and releases

- One logical change per commit, with a short imperative subject and a body that says why. Run the checks above
  first.
- Never commit `build/` or `tmp/`. `tmp/` holds a reference checkout of AltTab and planning notes, not project
  code.
- Do not push, tag, create releases or open pull requests unless asked.
- Releases follow `docs/RELEASING.md`: bump `CFBundleShortVersionString`, tag `vX.Y.Z` on `main`, and users get it
  through `makaltab-update`.

## Reference

AltTab's source is in `tmp/alt-tab-macos` (gitignored) when present. Use it to see how a mature switcher
handles a platform quirk, then port the smallest piece that solves your problem. Do not port features.
