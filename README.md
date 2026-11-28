# makaltab

A minimal window switcher for macOS 27. Hold **⌘**, press **⇥** to walk through your windows, release **⌘** to
switch. That is the whole app.

- **Every window, not just apps.** Four Chrome windows are four rows, each with its own title.
- **One permission.** Only *Device Control and Data Access* (called Accessibility before macOS 27). No screen
  recording, no camera, no microphone. That is why there are no thumbnails.
- **Nothing to configure.** No settings window, no preferences, no updater framework, no telemetry. The menu
  bar icon shows the version, whether an update is available, and **Quit**.
- **Small enough to read.** About 550 lines of Swift, no dependencies, no Xcode project. It is built on your Mac
  from source.

## Usage

| Keys | What happens |
|---|---|
| hold ⌘, press ⇥ | open the list with the previous window selected |
| ⇥ / ⇧⇥ while holding ⌘ | next / previous window |
| ↑ ↓ ← → while holding ⌘ | move the selection |
| release ⌘ | switch to the selected window |
| ↩ or click a row | switch right away |
| ⎋ | close the list, stay where you are |

A quick ⌘⇥ (under 100 ms) switches to the previous window without showing the list.

The list contains normal, visible windows on the current Space, most recently used first. Minimized windows,
hidden apps (⌘H), fullscreen windows and apps without windows are left out.

It works well with [AeroSpace](https://github.com/nikitabobko/AeroSpace) and
[Makaron](https://github.com/grzegorzbartman/makaron). All AeroSpace workspaces live on one macOS Space, so every
window shows up, and switching to a window on another workspace takes you there.

## Requirements

- macOS 27 or later on Apple Silicon
- Command Line Tools for Xcode: `xcode-select --install` (full Xcode works too)

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/grzegorzbartman/makaltab/main/install.sh | bash
```

The installer does five things:

1. Clones the latest release to `~/.local/share/makaltab`.
2. Creates a code-signing certificate, **"makaltab local signing"**, in your login keychain (first install only).
3. Builds `Makaltab.app` from source and signs it with that certificate.
4. Installs it to `~/Applications` and starts it at login (a LaunchAgent that also restarts it after a crash).
5. Links `makaltab-update` and `makaltab-uninstall` into `~/.local/bin`.

The app is built on your Mac, so Gatekeeper never quarantines it and no Apple notarization is needed.

### Why a local certificate

macOS ties the permission to the app's signature. Without a stable signature, every update would look like a
new app, and you would have to grant the permission again. The certificate is created on your Mac, never leaves
it, and only signs Makaltab. On the first build macOS may ask whether `codesign` may use it. Choose
**Always Allow**.

To skip the certificate, install with `MAKALTAB_ADHOC=1`. You will then re-grant the permission after every
update.

### Grant the permission

On first launch macOS asks for access. Open **System Settings → Privacy & Security → Device Control and Data
Access** and turn **Makaltab** on. The app notices within two seconds, so there is no need to restart it.

If AltTab is running, the installer quits it, because only one app can own ⌘⇥. Turn off AltTab's "Start at
login" or remove it.

## Update

```bash
makaltab-update
```

The menu bar icon turns into a download arrow when a newer release exists, and **Update to vX.Y.Z…** in its menu
runs `makaltab-update` in Terminal. To check, Makaltab runs `git fetch --tags` in `~/.local/share/makaltab` at
launch, every 6 hours, after wake and when you open the menu. That is its only network access.

`makaltab-update` fetches tags, checks out the newest `vX.Y.Z` release, rebuilds, reinstalls and restarts. If you are already
on the latest release, it says so and does nothing. Thanks to the local certificate the permission stays granted.

## Uninstall

```bash
makaltab-uninstall
```

It stops the app, turns the system ⌘⇥ back on, and removes the app, the LaunchAgent, the source checkout and the
two commands. Two leftovers are yours to remove if you want: the Makaltab entry in Device Control and Data
Access, and the "makaltab local signing" certificate in Keychain Access.

## Troubleshooting

**⌘⇥ does nothing, or shows the system app switcher.** Makaltab is not running or has no permission. Check
the menu bar icon and the permission switch. The log is in `~/Library/Logs/Makaltab.log`. "waiting for
Accessibility permission" means the permission is still missing.

**The switch is on, but the log keeps waiting for permission.** The switch belongs to an older build with a
different signature. Reset it and start Makaltab again:

```bash
tccutil reset Accessibility io.github.grzegorzbartman.makaltab
launchctl kickstart -k gui/$(id -u)/io.github.grzegorzbartman.makaltab
```

**The system ⌘⇥ no longer works after Makaltab crashed or was removed by hand.** Makaltab turns the system
shortcut off while it runs and back on when it quits. If it could not, turn it back on:

```bash
~/Applications/Makaltab.app/Contents/MacOS/Makaltab --restore
```

**A window is missing from the list.** Only windows on the current macOS Space are listed, and minimized,
hidden and fullscreen windows are left out on purpose. To see what Makaltab sees:

```bash
~/Applications/Makaltab.app/Contents/MacOS/Makaltab --list
```

## Build from a checkout

```bash
git clone https://github.com/grzegorzbartman/makaltab.git
cd makaltab
./build.sh                    # → build/Makaltab.app
./install.sh                  # install this checkout as it is
```

See [AGENTS.md](AGENTS.md) for the code layout and the rules for changes.

## Not planned

Thumbnails, settings, other shortcuts, search, window actions (close, minimize, quit), other layouts, app
exceptions, windows from other macOS Spaces, trackpad gestures, translations, a Homebrew cask or an App Store
version. **Every new option is a reason to say no.** Bug fixes and macOS compatibility are welcome. If you need
more, [AltTab](https://github.com/lwouis/alt-tab-macos) does all of it very well.

## Credits and license

Inspired by [AltTab](https://github.com/lwouis/alt-tab-macos) by lwouis and contributors. makaltab reuses its
sizing values and private API declarations, so it is released under the same license,
[GPL-3.0](LICENSE).
