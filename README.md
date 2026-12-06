# makaltab

makaltab is a minimal window switcher for macOS 27. Hold ⌘ and press ⇥ to move through your windows. Release ⌘
to switch.

![The makaltab switcher: one list of windows with a Desktop number on each row, a Safari window on Desktop 2 selected](docs/images/makaltab-switcher.png)

*Illustration with sample windows. The real panel uses smaller text and icons.*

- **One row per window.** Four Chrome windows are four rows, each with its own title.
- **One permission.** makaltab needs only **Device Control and Data Access**, which was called Accessibility
  before macOS 27. It needs no screen recording, camera, or microphone access. Thumbnails would need screen
  recording, so there are none.
- **Three switches, no settings window.** There is no updater framework and no telemetry. The menu bar icon
  has a menu with the version, the update status, three options that are off by default, and **Quit Makaltab**.
- **Small enough to read.** makaltab is about 850 lines of Swift, counted with `wc -l src/*.swift`. It has no
  dependencies and no Xcode project. The installer builds it from source on your Mac.

## Usage

| Keys | What happens |
|---|---|
| hold ⌘, press ⇥ | open the list with the previous window selected |
| ⇥ or ⇧⇥ while holding ⌘ | select the next or previous window |
| ↑ ↓ ← → while holding ⌘ | move the selection |
| release ⌘ | switch to the selected window |
| ↩ or click a row | switch right away |
| ⎋ | close the list without switching |

If you release ⌘ within 100 ms, ⌘⇥ switches to the previous window without showing the list.

The list shows normal, visible windows on the current Space, most recently used first. It leaves out minimized
windows, apps hidden with ⌘H, fullscreen windows, and apps without windows.

To also list windows from your other Spaces, turn on **Show Windows from All Spaces** in the menu bar menu. It
is off by default. Windows from all Spaces then share one list, most recently used first, and each row shows
its Desktop number in a small badge on the right. Each row shows the window title, such as the page in Safari.
When you pick a window on another Space, macOS switches to that Space.

Two more menu options add rows at the end of the list, after all normal windows, so a quick ⌘⇥ never lands on
them. Their titles are gray and a small mark on the right says what they are.

- **Show Minimized Windows** lists windows that are minimized to the Dock. Picking one restores it.
- **Show Apps Without Windows** lists running apps whose last window you closed. Picking one acts like a Dock
  click, so most apps open a new window.

makaltab works with [AeroSpace](https://github.com/nikitabobko/AeroSpace) and
[Makaron](https://github.com/grzegorzbartman/makaron). All AeroSpace workspaces are on one macOS Space, so every
window is in the list. When you pick a window on another workspace, you switch to that workspace.

## Requirements

- macOS 27 or later on Apple Silicon.
- Command Line Tools for Xcode, installed with `xcode-select --install`. Full Xcode works too.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/grzegorzbartman/makaltab/main/install.sh | bash
```

The installer does five things:

1. Clones the latest release to `~/.local/share/makaltab`.
2. On the first install, creates a code-signing certificate named "makaltab local signing" in your login
   keychain.
3. Builds `Makaltab.app` from source and signs it with that certificate.
4. Installs the app to `~/Applications` and adds a LaunchAgent that starts it at login and restarts it after a
   crash.
5. Links `makaltab-update` and `makaltab-uninstall` into `~/.local/bin`.

The app is built on your Mac, so Gatekeeper never quarantines it and it needs no Apple notarization.

Only one app can own ⌘⇥, so the installer quits AltTab if it is running. Turn off AltTab's **Start at login**
setting or remove AltTab.

### Why a local certificate

macOS ties the permission to the app's signature. Without a stable signature, every update looks like a new app,
and you have to grant the permission again. The certificate is created on your Mac, never leaves it, and signs
only Makaltab.

If macOS asks on the first build whether `codesign` may use the certificate, choose **Always Allow**.

To skip the certificate, install with `MAKALTAB_ADHOC=1`. You then grant the permission again after every
update.

### Grant the permission

On first launch, macOS asks for access.

1. Open **System Settings → Privacy & Security → Device Control and Data Access**.
2. Turn on **Makaltab**.

The app notices the change within two seconds. You do not need to restart it.

## Update

```bash
makaltab-update
```

`makaltab-update` fetches tags, checks out the newest `vX.Y.Z` release, rebuilds, reinstalls, and restarts the
app. If you already have the latest release, it says so and does nothing. With the local certificate, the
permission stays granted.

When a newer release exists, the menu bar icon changes to a download arrow. Choose **Update to vX.Y.Z…** in its
menu to run `makaltab-update` in Terminal.

To check for a release, Makaltab runs `git fetch --tags` in `~/.local/share/makaltab` at launch, every 6 hours,
after wake, and when you open the menu. That check is its only network access.

## Uninstall

```bash
makaltab-uninstall
```

`makaltab-uninstall` stops the app and turns the system ⌘⇥ back on. It removes the app, the LaunchAgent, the
source checkout, and the two commands.

It leaves two items, which you can remove by hand if you want:

- The Makaltab entry in **Device Control and Data Access**.
- The "makaltab local signing" certificate in **Keychain Access**.

## Troubleshooting

**⌘⇥ does nothing, or shows the system app switcher.** Makaltab is not running or has no permission. Check the
menu bar icon and the permission switch. The log is in `~/Library/Logs/Makaltab.log`. If the log says "waiting
for Accessibility permission", the permission is still missing.

**The switch is on, but the log keeps waiting for permission.** The switch belongs to an older build with a
different signature. Reset the permission and start Makaltab again:

```bash
tccutil reset Accessibility io.github.grzegorzbartman.makaltab
launchctl kickstart -k gui/$(id -u)/io.github.grzegorzbartman.makaltab
```

**The system ⌘⇥ no longer works after Makaltab crashed or was removed by hand.** Makaltab turns the system
shortcut off while it runs and turns it back on when it quits. If Makaltab could not turn it back on, run:

```bash
~/Applications/Makaltab.app/Contents/MacOS/Makaltab --restore
```

**A window is missing from the list.** By default, Makaltab lists only windows on the current macOS Space. Turn
on **Show Windows from All Spaces** to include the other Spaces. Minimized windows and apps without windows
appear only with their menu options on. Makaltab always leaves out apps hidden with ⌘H and fullscreen windows. To see the windows that Makaltab sees, run:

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

For the code layout and the rules for changes, read [AGENTS.md](AGENTS.md).

## Not planned

These features are not planned: thumbnails, settings, other shortcuts, search, window actions (close, minimize,
quit), other layouts, app exceptions, trackpad gestures, translations, a
Homebrew cask, and an App Store version. A new option is a reason to decline a change. Bug fixes and macOS
compatibility work are welcome. If you need more, [AltTab](https://github.com/lwouis/alt-tab-macos) has all of
these features.

## Credits and license

makaltab is inspired by [AltTab](https://github.com/lwouis/alt-tab-macos) by lwouis and contributors. makaltab
reuses AltTab's sizing values and private API declarations, so makaltab is released under the same license,
[GPL-3.0](LICENSE).
