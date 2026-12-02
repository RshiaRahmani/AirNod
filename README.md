# iHeadAction

Track AirPods head position & fast directional flicks (`up`, `down`, `left`, `right`) on macOS to trigger media controls, keyboard shortcuts, Apple Shortcuts, or shell commands — available as both a CLI (`ihead-action`) and a menu bar app packaged as a `.dmg` (`iHeadAction.dmg`).

## Requirements

- macOS 14.0+ (Sonoma or newer)
- Compatible AirPods with Spatial Audio / Head Tracking (AirPods Pro, AirPods Max, AirPods 3/4, Beats Fit Pro)
- Swift 6.0+ / Xcode Command Line Tools (to build from source)

## Quick Start (CLI)

Build and run:

```bash
swift build
.build/debug/ihead-action status
.build/debug/ihead-action monitor
.build/debug/ihead-action run
```

### Configure Gestures

Default mappings (`~/.config/ihead-action/config.json`):
- `up` → `media:volume-up`
- `down` → `media:volume-down`
- `left` → `media:prev-track`
- `right` → `media:next-track`

Customize via CLI:

```bash
ihead-action config init
ihead-action config set up "key:cmd+shift+space"
ihead-action config set down "media:play-pause"
ihead-action config set left "shell:open -a Safari"
ihead-action config set right "shortcut:My Shortcut"
```

Test an action without moving your head:

```bash
ihead-action test-gesture up
```

## Build `.app` and `.dmg`

```bash
./scripts/build-dmg.sh
```

This outputs:
- `build/iHeadAction.app` (menu bar app with bundled `ihead-action` CLI)
- `build/iHeadAction.dmg` (drag-and-drop installer with `/Applications` symlink)

From the menu bar app, you can toggle tracking, switch sensitivity presets, edit/reload `~/.config/ihead-action/config.json`, grant Accessibility permissions (for `key:` shortcuts), and install the bundled `ihead-action` CLI to `~/.local/bin/ihead-action`.
