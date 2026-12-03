![AirNod](assets/banner.jpg)

# AirNod

Track AirPods head position & fast directional flicks (`up`, `down`, `left`, `right`, plus optional 45° corners in Advanced Mode) on macOS to trigger media controls, Desktop/Space switching, keyboard shortcuts, Apple Shortcuts, shell commands, or Head Mouse cursor & click control — available as both a CLI (`airnod`) and a native macOS app (`Airnod.app` / `Airnod.dmg`).

## Requirements

- macOS 14.0+ (Sonoma, Sequoia, or newer) — Universal binary (`arm64` Apple Silicon & `x86_64` Intel)
- Compatible AirPods / Beats with Spatial Audio / Head Tracking (AirPods Pro, AirPods Max, AirPods 3/4, Beats Fit Pro)
- Swift 6.0+ / Xcode Command Line Tools (only if building from source)

## How to Install

### Option 1: Download DMG (macOS Universal — `arm64` & `x86_64`)

1. Download **`Airnod.dmg`** from the [Latest GitHub Release](https://github.com/RshiaRahmani/AirNod/releases/latest).
2. Open `Airnod.dmg` and drag **`Airnod.app`** into **Applications**.
3. Launch **Airnod** from Applications, then grant **Motion & Fitness** (and **Accessibility** if you use keyboard/mouse actions).
4. *(Optional)* Open **Preferences** in Airnod and click **Install CLI (`~/.local/bin`)** to use `airnod` from Terminal.

### Option 2: Install via Homebrew

Install the `airnod` CLI and build `Airnod.app` from `main`:

```bash
brew tap rshiarahmani/airnod https://github.com/RshiaRahmani/AirNod
brew install --HEAD rshiarahmani/airnod/airnod
```

To copy the built app into `/Applications`:

```bash
cp -R "$(brew --prefix airnod)/Airnod.app" /Applications/Airnod.app
open /Applications/Airnod.app
```

Or install the prebuilt `.app` + `airnod` CLI via Cask (from a published GitHub Release):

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
