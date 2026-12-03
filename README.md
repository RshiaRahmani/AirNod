# Airnod

Track AirPods head position & fast directional flicks (`up`, `down`, `left`, `right`, plus optional 45° corners in Advanced Mode) on macOS to trigger media controls, Desktop/Space switching, keyboard shortcuts, Apple Shortcuts, shell commands, or Head Mouse cursor & click control — available as both a CLI (`airnod`) and a native macOS app (`Airnod.app` / `Airnod.dmg`).

## Requirements

- macOS 14.0+ (Sonoma or newer)
- Compatible AirPods / Beats with Spatial Audio / Head Tracking (AirPods Pro, AirPods Max, AirPods 3/4, Beats Fit Pro)
- Swift 6.0+ / Xcode Command Line Tools (to build from source)

## Install via Homebrew

Install the `airnod` CLI (and build `Airnod.app`) from GitHub:

```bash
brew tap rshiarahmani/airnod https://github.com/RshiaRahmani/AirNod
brew install --HEAD rshiarahmani/airnod/airnod
```

Or install the prebuilt `.app` + `airnod` CLI via Cask (once a GitHub Release with `Airnod.dmg` is published):

```bash
brew tap rshiarahmani/airnod https://github.com/RshiaRahmani/AirNod
brew install --cask rshiarahmani/airnod/airnod
```

## Quick Start (CLI)

Build and run:

```bash
swift build
.build/debug/airnod status
.build/debug/airnod monitor
.build/debug/airnod run
```

### Configure Gestures

Default mappings (`~/.config/airnod/config.json`):
- `up` → `media:volume-up`
- `down` → `media:volume-down`
- `left` → `media:prev-track`
- `right` → `media:next-track`

Customize via CLI:

```bash
airnod config init
airnod config advanced on
airnod config set up "key:cmd+shift+space"
airnod config set up-right "system:next-space"
airnod config set down "media:play-pause"
airnod config set left "shell:open -a Safari"
airnod config set right "shortcut:My Shortcut"
```

Test an action without moving your head:

```bash
airnod test-gesture up
```

## Build `.app` and `.dmg`

```bash
./scripts/build-dmg.sh
```

This outputs:
- `build/Airnod.app` (macOS app with bundled `airnod` CLI)
- `build/Airnod.dmg` (drag-and-drop installer with `/Applications` symlink)

From **Preferences** inside `Airnod.app`, you can configure Dock & Menu Bar visibility, Open at Login, sound feedback, and install the bundled `airnod` CLI to `~/.local/bin/airnod`.
