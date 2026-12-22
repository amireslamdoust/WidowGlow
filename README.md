# WidowGlow

WidowGlow is a native macOS lighting controller for the **Razer BlackWidow V3** wired full-size US-QWERTY keyboard (USB VID `0x1532`, PID `0x024E`). It includes a Swift package library, a menu-bar app, a command-line tool, and an interactive terminal UI.

The software talks to the keyboard through IOKit USB control requests (`IOUSBDeviceInterface::DeviceRequest`). It does not install a kernel extension, does not require root, and does not disable SIP. Supported systems are macOS 13 or later on Apple Silicon and Intel.

## Features

- Hardware effects: Off, Static, Breathing, Spectrum, Wave, Reactive, Starlight
- Default lighting is the original hardware Wave effect
- Brightness control from 0–100%; brightness 0 and Off are never restored at launch
- Per-key 6×22 custom frames
- Thirteen software patterns, including the flagship **Ripple Explosion** and **Reactive Burst**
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

The app is an `LSUIElement` menu-bar application. Use the keyboard icon in the menu bar to open the lighting panel. Use **Open Window** for a full resizable window.

## CLI

Until the CLI is installed on your `PATH`, run it from the repository root with `swift run`:

```bash
swift run widowglow-cli --help
swift run widowglow-cli status
swift run widowglow-cli brightness 80
swift run widowglow-cli effect static --color FF0000
swift run widowglow-cli effect spectrum
swift run widowglow-cli pattern rippleExplosion --base FF0000 --accent 00FFFF --speed 0.7
swift run widowglow-cli pattern reactiveBurst --base FF0000 --accent FFFFFF --speed 0.6
swift run widowglow-cli pattern matrixRain --rainbow --fps 30
swift run widowglow-cli key W 00FF00
swift run widowglow-cli diag red
swift run widowglow-cli diag probe
swift run widowglow-cli diag key W green --dim
swift run widowglow-cli tui
```

Running `swift run widowglow-cli` with no arguments in an interactive TTY opens the TUI.

### Install CLI to PATH (optional)

```bash
swift build -c release --product widowglow-cli
sudo cp .build/release/widowglow-cli /usr/local/bin/widowglow-cli
widowglow-cli status
```

On a universal build the release binary may also appear under `.build/apple/Products/Release/widowglow-cli`. After the copy, `widowglow-cli` works from any directory.

### Software pattern names

| Pattern | CLI name |
| --- | --- |
| Ripple Explosion | `rippleExplosion` |
| Reactive Burst | `reactiveBurst` |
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
swift run widowglow-cli tui
```

The TUI uses POSIX `termios` raw mode, the alternate screen, and 24-bit ANSI colour. It draws a title and connection header, a labelled keyboard preview with separated keycaps, and Lighting / Patterns / Diagnostics panels. Effect names and descriptions line up in columns. If the keyboard is not attached, the TUI still opens with a disconnected badge so the preview can be tested. The first launch selects Wave.

- `Tab`, Left/Right, or `1`/`2`/`3` switches tabs
- Up/Down moves the selection
- Enter or Space applies the selected item
- `[` / `]` adjusts brightness
- `-` / `=` adjusts pattern speed
- `b` / `a` cycles base and accent colours
- `r` toggles rainbow
- `c` reconnects to the keyboard
- `Q` or Esc quits

The terminal is restored on exit, `SIGINT`, `SIGTERM`, `SIGHUP`, and resize. Leaving the TUI, quitting the app, or ending a CLI pattern returns the keyboard to hardware Wave at a visible brightness. A helper process does the same if WidowGlow exits unexpectedly.

## Input Monitoring

Reactive software patterns such as Ripple Explosion, Reactive Burst, Crosshair Laser, Firework Sparks, Key Trail, and Typing Heatmap listen for key presses through a macOS event tap.

Grant **Input Monitoring** to WidowGlow (or Terminal, if you launch the CLI) in:

**System Settings → Privacy & Security → Input Monitoring**

If permission is not granted, hardware effects, per-key lighting, diagnostics, and software pattern animation still work. Reactive patterns simply will not follow live typing until access is allowed. Ambient patterns such as Matrix Rain, Fire & Embers, Aurora, Cyberpunk Pulse, Radar Sweep, Raindrops, and Knight Rider do not need this permission.

## Menu-bar app

The menu-bar panel shows:

- Connection status, Reconnect, and Open Window
- Brightness slider
- Hardware effects
- All thirteen software patterns
- Base and accent colour pickers
- Rainbow toggle, speed slider, and FPS cap
- Presets persisted in `UserDefaults`
- Live 6×22 mini-keyboard preview that scales to the popover width
- Per-Key Editor window
- LED Diagnostics panel

## LED diagnostics

Use diagnostics when a key looks dim, stuck, or the wrong colour.

1. Set the board to pure red, green, blue, or white at 100% brightness.
2. Look for keys that stay dark or show the wrong primary.
3. Isolate a single key (`swift run widowglow-cli diag key W red`, then green, then blue) to test that switch's R, G, and B sub-LEDs independently.
4. Use Off to clear the board.
5. If the keyboard is not detected, run `swift run widowglow-cli diag probe` to print the USB match, `USBDeviceOpen` result, and IOReturn codes.

In the app, open the Diagnostics tab, run a full-board colour, then click a key in the preview to isolate it.

## Protocol notes

WidowGlow uses the 90-byte Razer USB control report:

- `SET_REPORT` class request `0x21/0x09`, `wValue=0x0300`, `wIndex=0x03` (falls back to `0x02` and `0x00` if needed)
- `GET_REPORT` `0xA1/0x01`
- XOR CRC of bytes 2...87 stored at byte 88
- 600 µs delay between packets
- Effects and brightness use transaction ID `0x3F`, command class `0x0F`
- Brightness command `0x04`, size `0x03`, arguments `[0x01, 0x05, 0...255]`
- Per-key rows use command `0x03`, size `0x47`, transaction ID `0x1F`, then custom-frame apply with transaction ID `0x3F`
- Hardware Wave matches OpenRazer for BlackWidow V3: storage, backlight `0x05`, effect `0x04`, direction `0x01`, speed `0x28`
- Wave is stored once in the keyboard's persistent store so a later unplug and replug comes up in Wave when WidowGlow is not running
- While WidowGlow is running, a replug restores the effect or pattern selected in the current session

## Project layout

```
Sources/CRazerUSB         IOUSBLib device open and control requests
Sources/WidowGlowCore     Protocol, USB transport, keymap, patterns, diagnostics
Sources/WidowGlowApp      SwiftUI menu-bar application
Sources/widowglow-cli     CLI and interactive TUI
Tests/WidowGlowCoreTests  Packet, keymap, pattern, and diagnostics tests
scripts/build-app.sh      Universal WidowGlow.app builder
```

## License

Copyright © 2026 Amir Eslamdoust. All rights reserved.
