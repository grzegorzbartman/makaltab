# Rules for AI agents working on makaltab

This file has the rules and the reference for AI agents that work on makaltab. Read all of it before you change
anything.

makaltab is a deliberately small ⌘⇥ window switcher for macOS 27. The user holds ⌘, presses ⇥, picks a window
from a list of app icons and window titles, and releases ⌘. The project is worth having because it stays small,
stays readable, and asks for exactly one permission. A change that makes it bigger, more configurable, or more
clever is a regression, even when it works.

## Welcome work

- **Bug fixes**, with the smallest change that fixes the cause.
- **macOS compatibility**, when a new macOS version breaks something.
- **Simplifications** that delete code without changing behavior.

Everything else is out of scope: settings, preferences, new shortcuts, thumbnails, search, window actions,
other layouts, app exceptions, gestures, localization, updater frameworks, analytics, and
distribution channels other than building from source. If someone asks for one of these, say that it conflicts
with this file. Ask the maintainer to confirm before you write code.

## Hard rules

1. **Ask for one permission, Accessibility.** On macOS 27 it is **System Settings → Privacy & Security → Device
   Control and Data Access**. Never add screen capture (ScreenCaptureKit, `CGWindowListCreateImage`,
   `screencapture`), camera, microphone, or audio APIs. Never add `NS…UsageDescription` keys to `Info.plist`.
   `scripts/check-permissions.sh` enforces this rule and runs in CI. Do not weaken it.
2. **Always give the system ⌘⇥ back.** The effect of `setSystemCommandTab(enabled: false)` stays after the
   process exits. Every exit path must turn the system ⌘⇥ back on: `atexit`, the signal handlers in
   `main.swift`, `--restore`, and `uninstall.sh`. Any new exit path must do the same.
3. **Keep the event tap callback fast and free of side effects.** It runs for every key press on the system.
   Do no I/O, no logging, and no AX calls inside `Hotkey.handle`. Swallow ⌘⇥ and ⌘⇧⇥. While a session is
   active, also swallow the session keys ⎋, ↩, and the arrow keys. Swallow nothing else, and never swallow
   `flagsChanged`. Keep the `tapDisabledByTimeout` re-enable.
4. **Support macOS 27 on Apple Silicon only.** Add no `#available` checks and no code paths for older systems.
5. **Add no dependencies and no build system.** `build.sh` compiles `src/*.swift` with `swiftc`. Do not add an
   Xcode project, SwiftPM, CocoaPods, a Makefile, or third-party code.
6. **Run everything on the main thread.** AppKit, the event tap, and the AX calls all run on the main run loop.
   The only exception is the update check in `Menu.swift`. It runs `git` on a global queue and returns the
   result on the main queue. Do not add more background work, `async`/`await`, actors, or Swift 6 strict
   concurrency.
7. **Keep private APIs in `src/Private.swift` only.** To add one, you need a strong reason. In the commit
   message, name who else uses it, such as AltTab, AeroSpace, or yabai. Check that it does not need SIP disabled or
   another permission.
8. **Never change `CFBundleIdentifier`** (`io.github.grzegorzbartman.makaltab`). macOS keys the permission to
   it, and every user would lose their grant.
9. **Keep all tunable values in `src/Config.swift`.** They mirror AltTab's "Titles" style at size "Small".
   Put no magic numbers in other files.
10. **Keep the Swift code to about 900 lines in total.** `wc -l src/*.swift` counts them, and the count is
    about 850 today. Prefer deleting code to adding it. Add a file only when the code does not fit any
    existing file.

## Code map

| File | Responsibility |
|---|---|
| `src/main.swift` | Entry point, `--list` and `--restore`, exit handling, permission wait, wiring |
| `src/Menu.swift` | Menu bar icon: version, update status (`git fetch --tags` in the install checkout, like makaron), Update…, Quit |
| `src/Hotkey.swift` | Session event tap: ⌘⇥ session start, moves, commit on ⌘ release, cancel |
| `src/Windows.swift` | Window list (CGWindowList for order, AX for titles and elements, the WindowServer for other Spaces) and focusing a window |
| `src/Panel.swift` | Non-activating `NSPanel` with the list, layout, highlight, Desktop badges, delayed show |
| `src/Config.swift` | Every size, delay, and ratio, and `Setting`: the three menu toggles (`showAllSpaces`, `showMinimizedWindows`, `showWindowlessApps`), stored in UserDefaults under their raw values |
| `src/Private.swift` | `_AXUIElementGetWindow`, `CGSSetSymbolicHotKeyEnabled`, the `SLSWindowQuery` calls for other Spaces, and `_AXUIElementCreateWithRemoteToken` for their AX element (linked from `SkyLight.framework`) |
| `build.sh` | Compile, assemble `build/Makaltab.app`, sign (local certificate if present, else ad-hoc) |
| `install.sh` | Clone or use a checkout, certificate, build, install to `~/Applications`, LaunchAgent, links |
| `bin/makaltab-update` | Fetch tags, check out the newest `vX.Y.Z`, re-run `install.sh` |
| `uninstall.sh` | Stop, `--restore`, remove everything |
| `scripts/signing-cert.sh` | Create the "makaltab local signing" certificate in the login keychain |
| `scripts/check-permissions.sh` | Guard for rule 1 |

One ⌘⇥ session calls these in order:

1. The session starts with `Hotkey.onStart`, then `Windows.list()`, then `Panel.show`. The panel appears
   after `Config.showDelay`.
2. Each move calls `onMove`, then `Panel.select`.
3. Releasing ⌘ calls `onCommit`, then `Panel.hide` and `Windows.focus`.

## Facts learned the hard way

Each of these facts cost time to find. Do not "fix" them away.

- **No titles without AX.** `kCGWindowName` is empty unless the app has Screen Recording, so titles come from
  `kAXTitleAttribute`. With no permission, `Windows.list()` falls back to app names.
- **No focusing without AX.** Tested on macOS 27.2. Without the permission, neither the private
  `_SLPSSetFrontProcessWithOptions` path nor `NSRunningApplication.activate()` brought a specific window
  forward. `Windows.focus` uses AX (`kAXFrontmostAttribute`, `kAXMainAttribute`, `kAXRaiseAction`).
- **No thumbnails on purpose.** Since macOS 15, every pixel capture through ScreenCaptureKit triggers a
  recurring "bypass the system private window picker … screen and audio" consent. That consent comes in
  addition to Screen Recording.
- **The AX timeout is global.** `main.swift` sets 0.1 s on the system-wide element, and that timeout covers
  every AX call. A timeout set on one app element does not cover the window elements read from it. A hung app
  could then block a title read for the default 6 s.
- **Other Spaces come from the WindowServer, not AX.** `kAXWindows` returns windows on the current Space only.
  Window titles from the WindowServer need Screen Recording, so titles come from AX too. Measured on
  macOS 27.2.1: a window ordered in on another Space keeps attribute bit `0x2` in `SLSWindowQueryWindows`.
  Minimized windows, hidden apps, and inactive native tabs clear it. `CGSCopySpacesForWindows` is not enough,
  because inactive tabs and minimized windows keep their Space. `Windows.list` finds each other-Space window's
  AX element by walking the app's element ids through `_AXUIElementCreateWithRemoteToken` (AltTab's brute
  force, 250 ms budget per app, 2 to 5 ms measured). It caches the element per window id, so a window is looked
  up once. The element gives the title, and raising it with AX switches Space. Measured:
  `_SLPSSetFrontProcessWithOptions` alone made the app frontmost but did not switch Space, so it is not used.
- **The z-order is not the most recently used order.** Activating an app brings all of its windows forward, so
  with two Todoist windows a ⌘⇥ from Todoist landed on the other Todoist window instead of the previous app.
  `Windows` keeps its own most recently used list. A window moves to its front when Makaltab focuses it, when its
  app activates (`didActivateApplicationNotification`, then the app's focused window), and at the start of
  every list. Windows the list has not seen yet keep their z-order after the known ones. With all Spaces on,
  windows from every Space share one most recently used list. Desktop sections were tried in v0.2.0 and
  dropped in v0.2.3: they put the current Desktop first, so a quick ⌘⇥ could not go back to a window on another
  Desktop. The first selection is `Windows.previousWindowIndex`, the most recently used window other than the
  focused one.
- **One WindowServer query classifies every off-screen window.** `offscreenStates` reads the minimized tag bit
  (`1 << 60`, from AltTab) and the ordered-in attribute: minimized, on another Space, or on a fullscreen Space.
  A minimized tab group tags every tab, so a minimized window is listed only when `kAXWindows` has it, which
  keeps one row per window. An app counts as windowless when none of its windows is on screen or in one of
  those states, and hidden (⌘H) apps never count. Picking a windowless app calls
  `NSWorkspace.openApplication`, which sends the reopen event a Dock click sends.
- **The first `Windows.list` call is slow.** It takes about 350 ms, and later calls take 2 to 20 ms.
  `startTap` makes a warm-up call.
- **The permission is tied to the signature.** An ad-hoc build gets a new signature every time, so a rebuild
  silently revokes the permission. The local certificate keeps the signature stable. Verified on macOS 27.2.1.
  With the certificate, a rebuild and reinstall went straight to "ready" with no new prompt.
- **A stale permission entry looks granted but is not.** A signature change can be an ad-hoc rebuild, or the
  first install with the certificate after ad-hoc builds ran from `build/`. After any signature change,
  **Device Control and Data Access** still shows Makaltab switched on. That entry belongs to the old signature.
  The new build gets no permission. macOS does **not** prompt again, because it thinks the app is already
  listed. The symptom is a log that keeps saying "waiting for Accessibility permission" while the switch is on.
  Toggling the switch does not help. To fix it, run
  `tccutil reset Accessibility io.github.grzegorzbartman.makaltab`. Then run
  `launchctl kickstart -k gui/$(id -u)/io.github.grzegorzbartman.makaltab` or relaunch the app. macOS then
  shows a new prompt, and the human grants the permission once. `install.sh` resets the permission
  automatically when the signature of `~/Applications/Makaltab.app` changes, and on a first install.
  `install.sh` cannot see builds run from `build/`, so after development runs the human may still need this
  reset. Ask before you run `tccutil`.
- **The panel must not activate the app.** The panel is a `.nonactivatingPanel` at `.popUpMenu` level. The
  window the user came from keeps focus until ⌘ is released, and AeroSpace does not tile the panel.
- **macOS 27.3 splits Device Control and Data Access** into **System & App Protection Override** and
  **Accessibility**. When macOS 27.3 ships, check which one Makaltab needs, and update the README and the
  install messages. A possible follow-up is to move the hotkey to Carbon `RegisterEventHotKey` with
  `CGEventSource.flagsState` polling, so the app no longer reads the key stream. That follow-up is not done yet.

## How to verify a change

Run these checks yourself:

```bash
SWIFT_FLAGS=-warnings-as-errors ./build.sh            # must build with no warnings
scripts/check-permissions.sh                          # must print "ok"
shellcheck --severity=warning build.sh install.sh uninstall.sh bin/makaltab-update scripts/*.sh
build/Makaltab.app/Contents/MacOS/Makaltab --list     # window list and timing
wc -l src/*.swift                                     # stay within budget
```

You cannot do the following, so ask the human:

- **Press keys.** The system blocks synthetic key events from the agent shell, because `osascript` has no
  Accessibility permission. The agent also cannot see the screen. Ask the human to run the
  [manual checklist](#manual-checklist) and report back.
- **Grant permissions.** Ask before you toggle privacy settings or approve dialogs. Also ask before you run
  `tccutil`, `security`, `scripts/signing-cert.sh`, `install.sh`, `uninstall.sh`, or `launchctl` against the
  user's real setup. These commands change the keychain, privacy grants, or login items.
- **Quit other apps.** Ask before you quit AltTab or any other app.

If the human runs an ad-hoc signed build from `build/`, warn them before you rebuild it. The rebuild revokes
that build's permission.

### Manual checklist

The human runs these checks on macOS 27 after granting the permission:

1. ⌘⇥ shows the list after about 100 ms, and the system app switcher does not appear.
2. A quick ⌘⇥ switches to the previous window with no list, also when that window is on another Desktop and
   **Show Windows from All Spaces** is on.
3. ⇥, ⇧⇥, and the arrow keys move the selection. Releasing ⌘ focuses exactly that window, including one of
   two windows of the same app.
4. ⎋ closes the list without switching. ↩ and a click switch right away.
5. The list is readable in light and dark mode, and shows on the screen of the frontmost window.
6. The menu bar menu shows the version and "Up to date". When a newer tag exists, the menu shows "Update to
   vX.Y.Z…" and the icon is a download arrow. After you quit Makaltab, the system ⌘⇥ works again.
7. With AeroSpace, windows from other workspaces are listed, and picking one switches workspace.
8. With **Show Windows from All Spaces** on, windows from all Desktops share one list, most recently used
   first. Each row has a small badge with its Desktop number (Mission Control order) on the right, shown only
   when the list spans more than one Desktop. Other-Space windows have their real titles. Picking one switches
   to its Space and that exact window. Minimized windows, inactive tabs, and hidden apps from other Spaces stay
   out of the list. With the option off, the list is as before.
9. With **Show Minimized Windows** on, minimized windows come after all normal windows, gray, with a minus
   mark. Picking one restores it from the Dock. A minimized Safari window with several tabs is one row.
10. With **Show Apps Without Windows** on, running apps with no window (not hidden with ⌘H) come last, gray,
    with a dashed app mark. Picking one opens a window, like a Dock click. A quick ⌘⇥ never lands on rows from
    items 9 and 10.

## Code style

- Use Swift 5 language mode and plain AppKit. Prefer small free functions and `enum` namespaces to class
  hierarchies.
- Write a comment only for platform behavior we cannot change (macOS, AppKit, AX, TCC, launchd) that the code
  cannot show. Put everything else in names: rename, extract, or add a type until the comment is unnecessary.
- Use no force unwraps except where the API guarantees a value, such as the event tap `refcon`.
- Write user-facing strings, code, comments, and docs in English.
- Write the shell scripts in POSIX-friendly bash with `set -euo pipefail`. Keep them clean under `shellcheck`.

## Git and releases

- Make one logical change per commit. Give it a short imperative subject and a body that says why. Run the
  checks in [How to verify a change](#how-to-verify-a-change) first.
- Never commit `build/` or `tmp/`. `tmp/` holds a reference checkout of AltTab and planning notes, not project
  code.
- Do not push, tag, create releases, or open pull requests unless asked.
- To release, follow [docs/RELEASING.md](docs/RELEASING.md). Bump `CFBundleShortVersionString` and tag
  `vX.Y.Z` on `main`. Users get the release through `makaltab-update`.

## Reference

When present, `tmp/alt-tab-macos` holds AltTab's source, and git ignores it. Use it to see how a mature switcher
handles a platform quirk. Then port the smallest piece that solves your problem. Do not port features.
