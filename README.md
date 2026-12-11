# External Brightness

A tiny macOS menu bar app that makes your keyboard's brightness keys work on external displays, and adds a brightness slider to the menu bar.

When a Mac is connected to an external monitor, especially with the lid closed, the brightness keys on a Magic Keyboard do nothing. External Brightness catches those keys and dims the display in software instead.

## Features

- **Brightness keys work again.** F1 and F2 dim and brighten the external display under the pointer, in 16 steps like macOS. Hold <kbd>Option</kbd>+<kbd>Shift</kbd> for finer steps.
- **On-screen indicator.** A small brightness HUD appears on the display you're adjusting.
- **Menu bar slider.** One slider per external display.
- **Remembers each monitor.** Levels are saved per monitor and come back after sleep, reconnecting or restarting.
- **Plays nice with the built-in screen.** With the lid open and the pointer on the laptop screen, the keys control it as usual.
- **Open at Login**, from the menu.
- **No dependencies.** About 500 lines of Swift using only AppKit and Core Graphics.

## How it works

External Brightness doesn't change the monitor's own brightness setting. It scales the display's gamma curve, the same technique several other dimming utilities use. That means it works with any monitor and any cable, but:

- it lowers how bright the picture is, not the backlight, so it saves no power;
- the lowest setting is 15%, so the screen can never go fully black by accident;
- quitting the app returns the display to normal immediately;
- other apps that change gamma (Night Shift, calibration tools) may sometimes interfere.

## Requirements

- macOS 13 Ventura or later
- Apple Silicon or Intel
- Xcode or the Xcode Command Line Tools, to build it

## Build and install

```bash
git clone https://github.com/sandermenke/external-brightness.git
cd external-brightness
./build.sh --install
```

This builds a universal app into `build/` and copies it to `/Applications`. Run `./build.sh` without `--install` to only build.

### Allow the brightness keys

The first time it runs, macOS asks to give External Brightness **Accessibility** access. That permission is what lets it see the brightness keys. Turn it on in **System Settings → Privacy & Security → Accessibility**. The slider works without it.

The build is signed ad hoc by default, so macOS treats every rebuild as a new app and you need to switch the permission off and on again. To avoid that, sign with your own certificate:

```bash
security find-identity -v -p codesigning   # list your signing identities
SIGN_ID="Apple Development: Your Name (TEAMID)" ./build.sh --install
```

## Troubleshooting

- **The keys do nothing.** Check that External Brightness is switched on under Accessibility. If it already is, remove it with the minus button and add it again.
- **The keys act as F1/F2.** If "Use F1, F2, etc. keys as standard function keys" is on, hold <kbd>Fn</kbd>.
- **The screen stays dim after quitting.** This shouldn't happen, but turning the display off and on, or logging out, resets it.

## Project layout

| File | What it does |
| --- | --- |
| `Sources/AppDelegate.swift` | App setup, permissions, brightness key handling, reapplying after display changes |
| `Sources/BrightnessKeyTap.swift` | System-wide listener for the brightness keys |
| `Sources/DisplayDimmer.swift` | Finds external displays and dims them through gamma |
| `Sources/BrightnessHUD.swift` | The on-screen brightness indicator |
| `Sources/StatusMenu.swift` | The menu bar menu and sliders |
| `Resources/Info.plist` | App bundle settings |
| `build.sh` | Builds, signs and optionally installs the app |

## License

[MIT](LICENSE)
