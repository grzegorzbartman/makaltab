# AGENTS.md

makaltab is a deliberately tiny ⌘⇥ window switcher for macOS 27. Keep it that way.

## Rules

- **No new options or features.** No settings UI, no preferences, no extra shortcuts, no thumbnails. Every value
  lives in `src/Config.swift`. Bug fixes and macOS compatibility only.
- **One permission: Accessibility (Device Control and Data Access).** Never add screen capture, camera, microphone
  or audio APIs, and never add `NS…UsageDescription` keys. `scripts/check-permissions.sh` enforces this in CI.
- **No dependencies, no Xcode project.** `build.sh` compiles `src/*.swift` with `swiftc`. Target is macOS 27 on
  arm64 only, so no `#available` branches.
- Private APIs are limited to the ones in `src/Private.swift`. Adding one needs a strong reason.
- The system ⌘⇥ is switched off with `CGSSetSymbolicHotKeyEnabled`, and that outlives the process. Every exit
  path must switch it back on (`atexit`, signal handlers, `--restore`, `uninstall.sh`).

## Layout

- `src/main.swift`: startup, permission wait, menu bar Quit item, wiring.
- `src/Hotkey.swift`: session event tap for ⌘⇥ and the keys used while ⌘ is held.
- `src/Windows.swift`: window list (CGWindowList for order, AX for titles) and focusing.
- `src/Panel.swift`: the list panel.
- `src/Config.swift`, `src/Private.swift`.
- `install.sh`, `uninstall.sh`, `bin/makaltab-update`, `scripts/signing-cert.sh`: install and update flow.

## Checks

```bash
./build.sh
scripts/check-permissions.sh
shellcheck build.sh install.sh uninstall.sh bin/makaltab-update scripts/*.sh
build/Makaltab.app/Contents/MacOS/Makaltab --list
```

Releasing: see `docs/RELEASING.md`.
