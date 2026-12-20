# WidowGlow

WidowGlow is a native macOS lighting controller for the **Razer BlackWidow V3** wired full-size US-QWERTY keyboard (USB VID `0x1532`, PID `0x024E`). It includes a Swift package library, a menu-bar app, a command-line tool, and an interactive terminal UI.

The software talks to the keyboard through IOKit HID feature reports. It does not install a kernel extension, does not require root, and does not disable SIP. Supported systems are macOS 13 or later on Apple Silicon and Intel.

## Features

- Hardware effects: Off, Static, Breathing, Spectrum, Wave, Reactive, Starlight
- Brightness control from 0–100%
- Per-key 6×22 custom frames
- Twelve software patterns, including the flagship **Ripple Explosion**
- Live 6×22 keyboard preview
- Per-key colour editor
- LED diagnostics: full-board red, green, blue, white, and off, plus single-key isolation
- Menu-bar app, CLI, and TUI sharing the same `WidowGlowCore` library

## Requirements

- macOS 13 Ventura or later
- Xcode Command Line Tools or Xcode with a Swift 5.9+ toolchain
- A wired Razer BlackWidow V3 (`1532:024E`)

## Build

From the repository root:

```bash
swift build
swift test
./scripts/build-app.sh
```

`./scripts/build-app.sh` produces a universal `WidowGlow.app` (`arm64` + `x86_64`) in the repository root. Launch it with:

```bash
open WidowGlow.app
```

The app is an `LSUIElement` menu-bar application. Use the keyboard icon in the menu bar to open the lighting panel.

Release CLI binary:

```bash
swift build -c release --product widowglow-cli
.build/release/widowglow-cli status
```

On a universal build the release products may also appear under `.build/apple/Products/Release/`.

## Input Monitoring

Reactive software patterns such as Ripple Explosion, Crosshair Laser, Firework Sparks, Key Trail, and Typing Heatmap listen for key presses through a macOS event tap.

Grant **Input Monitoring** to WidowGlow (or Terminal, if you launch `widowglow-cli`) in:

**System Settings → Privacy & Security → Input Monitoring**

If permission is not granted, patterns still animate. They simply will not react to live typing until access is allowed. Ambient patterns such as Matrix Rain, Fire & Embers, Aurora, Cyberpunk Pulse, Radar Sweep, Raindrops, and Knight Rider do not need this permission.

## Menu-bar app

The menu-bar panel shows:

- Connection status and Refresh
- Brightness slider
- Hardware effects
- All twelve software patterns
- Base and accent colour pickers
- Rainbow toggle, speed slider, and FPS cap
- Presets persisted in `UserDefaults`
- Live 6×22 mini-keyboard preview
- Per-Key Editor window
- LED Diagnostics panel

## CLI

```bash
widowglow-cli status
widowglow-cli brightness 80
widowglow-cli effect static --color FF0000
widowglow-cli effect spectrum
widowglow-cli pattern rippleExplosion --base FF0000 --accent 00FFFF --speed 0.7
widowglow-cli pattern matrixRain --rainbow --fps 30
widowglow-cli key W 00FF00
widowglow-cli diag red
widowglow-cli diag key W green --dim
widowglow-cli tui
```

Running `widowglow-cli` with no arguments in an interactive TTY opens the TUI.

### Software pattern names

| Pattern | CLI name |
| --- | --- |
| Ripple Explosion | `rippleExplosion` |
| Crosshair Laser | `crosshairLaser` |
| Firework Sparks | `fireworkSparks` |
| Key Trail / Afterglow | `keyTrail` |
| Typing Heatmap | `typingHeatmap` |
| Matrix Rain | `matrixRain` |
| Fire & Embers | `fireEmbers` |
| Aurora / Plasma | `auroraPlasma` |
| Cyberpunk Neon Pulse | `cyberpunkPulse` |
| Radar Sweep | `radarSweep` |
| Raindrops / Starburst | `raindrops` |
| Knight Rider Scanner | `knightRider` |

## TUI

```bash
widowglow-cli tui
```

The TUI uses POSIX `termios` raw mode and 24-bit ANSI colour. It shows a live 6×22 preview and three tabs: Lighting, Patterns, and Diagnostics.

- `Tab` or Left/Right switches tabs
- Up/Down moves the selection
- Enter applies the selected item
- `[` / `]` adjusts brightness
- `-` / `=` adjusts pattern speed
- `R` toggles rainbow
- `Q` or Esc quits

The terminal is restored on exit and on `SIGINT`.

## LED diagnostics

Use diagnostics when a key looks dim, stuck, or the wrong colour.

1. Set the board to pure red, green, blue, or white at 100% brightness.
2. Look for keys that stay dark or show the wrong primary.
3. Isolate a single key (`diag key W red`, then green, then blue) to test that switch's R, G, and B sub-LEDs independently.
4. Use Off to clear the board.

In the app, open the Diagnostics tab, run a full-board colour, then click a key in the preview to isolate it.

## Protocol notes

WidowGlow uses the 90-byte Razer HID feature report:

- `SET_REPORT` class request `0x21/0x09`, `wValue=0x0300`, `wIndex=0x03`
- `GET_REPORT` `0xA1/0x01`
- XOR CRC of bytes 2...87 stored at byte 88
- 600 µs delay between packets
- Effects and brightness use transaction ID `0x3F`, command class `0x0F`
- Brightness command `0x04`, size `0x03`, arguments `[0x01, 0x05, 0...255]`
- Per-key rows use command `0x03`, size `0x47`, transaction ID `0x1F`, then custom-frame apply with transaction ID `0x3F`

## Project layout

```
Sources/WidowGlowCore     HID protocol, IOKit transport, keymap, patterns, diagnostics
Sources/WidowGlowApp      SwiftUI menu-bar application
Sources/widowglow-cli     CLI and interactive TUI
Tests/WidowGlowCoreTests  Packet, keymap, pattern, and diagnostics tests
scripts/build-app.sh      Universal WidowGlow.app builder
```

## License

Copyright © 2026 Amir Eslamdoust. All rights reserved.
