# makaltab

A minimal window switcher for macOS 27. Hold **⌘**, press **⇥** to walk through your windows, release **⌘** to
switch. That is the whole app.

- One shortcut: ⌘⇥ (⌘⇧⇥ goes back, ⎋ cancels, ↩ or a click picks, arrows move).
- One list: app icon and window title for every normal window on the current Space, most recent first.
  Minimized, hidden and fullscreen windows are left out.
- One permission: **Device Control and Data Access** (called Accessibility before macOS 27). No screen recording,
  no camera, no microphone. That is why there are no window thumbnails: on macOS 15+ every window snapshot comes
  with a recurring "screen and audio" consent prompt.
- A menu bar icon whose only item is **Quit**. No settings window, no updates framework, no telemetry.
- About 450 lines of Swift, built with `swiftc`, no Xcode project, no dependencies.

Works well with [AeroSpace](https://github.com/nikitabobko/AeroSpace) and
[Makaron](https://github.com/grzegorzbartman/makaron): all AeroSpace workspaces live on one macOS Space, so every
window shows up.

## Install

Requires macOS 27+ on Apple Silicon and the Command Line Tools (`xcode-select --install`).

```bash
curl -fsSL https://raw.githubusercontent.com/grzegorzbartman/makaltab/main/install.sh | bash
```

The installer clones the latest release to `~/.local/share/makaltab`, builds it on your Mac (so there is no
Gatekeeper quarantine and no notarization), copies `Makaltab.app` to `~/Applications` and starts it at login.
Grant it **Privacy & Security > Device Control and Data Access** when macOS asks.

It also creates a local code-signing certificate, "makaltab local signing", in your login keychain. macOS ties
the permission to the app's signature, and this keeps the grant across updates. Set `MAKALTAB_ADHOC=1` to skip
it and re-grant the permission after every update instead.

If AltTab is running, the installer quits it, because only one app can own ⌘⇥.

## Update and uninstall

```bash
makaltab-update      # latest release tag, rebuild, restart
makaltab-uninstall   # remove everything and give the system ⌘⇥ back
```

Both live in `~/.local/bin`.

If makaltab ever crashes and the system ⌘⇥ stops working, turn it back on with
`~/Applications/Makaltab.app/Contents/MacOS/Makaltab --restore`.

## Not planned

Thumbnails, settings, more shortcuts, search, window actions, other styles, app exceptions, windows from other
macOS Spaces, trackpad gestures, localization. **Every new option is a reason to say no.** If you need any of
these, [AltTab](https://github.com/lwouis/alt-tab-macos) does all of them very well.

## Credits

Inspired by [AltTab](https://github.com/lwouis/alt-tab-macos) by lwouis and contributors. makaltab reuses its
sizing values and private API declarations, so it is released under the same license, GPL-3.0.
