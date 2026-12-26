<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

# Edgewise

Hold one key and slide along the edges of your Mac's trackpad to control volume, brightness and more.
Let go, and it is a trackpad again. Free and open source, in English and Italian.

![The on-screen map](docs/map.png)

Hold **right ⌘**, then:

| Where | Gesture | What it does |
|---|---|---|
| Left edge | Slide up or down | Brightness |
| Right edge | Slide up or down | Volume |
| Bottom edge | Slide left or right | Back or forward in a video |
| Top edge | Tap | Five buttons of your choice |

- **Precise.** Slide slowly for 1% steps, quickly for big jumps.
- **Out of the way.** The map shrinks to a small bar while you slide. The pointer stays still and
  accidental clicks are caught. Shortcuts such as right ⌘ + C keep working.
- **No permission needed to start.** Only the video zone needs one, and it is optional.
- **Yours.** In **Settings…** choose what the top buttons do (including opening any app), the hold key,
  the slide speed, where the map appears, and whether the trackpad clicks under your finger.

## Install

1. Download the zip from [Releases](https://github.com/ilyasKerrouche/Edgewise/releases/latest) and unzip it.
2. Move **Edgewise** to your Applications folder and open it.
3. macOS blocks it the first time, because the app is not verified by Apple. If you trust it, open
   **System Settings > Privacy & Security**, scroll down and choose **Open Anyway**.

A short guide then shows the basic gestures. If you prefer, [build it yourself](#build) instead.

Requires macOS 13 or later, on Apple silicon or Intel. So far it has been tested only on an Apple silicon
MacBook Air with macOS 26: reports from other Macs are welcome.

## Permission and privacy

Edgewise makes no network connections and never looks at which keys you type.

Everything except moving through videos works without any special permission. The video zone presses the
arrow keys, and macOS allows that only with the **Accessibility** permission; the settings have a button
for it. With the permission the app also blocks clicks and scrolling completely while you use the zones.
Without it, a small invisible window under the pointer catches them.

After an update, macOS ignores the old permission even though the switch still looks on. Run this, then
allow the app again:

```bash
tccutil reset Accessibility io.github.ilyaskerrouche.edgewise
```

## Good to know

- Video seeking presses the ← and → keys, so it works in players that support them.
- Brightness controls the built-in display only.
- If you connect a trackpad while the app is running, turn **Enabled** off and on in the menu.
- Some outputs, such as HDMI monitors, have no volume control.
- While you hold right ⌘, clicks from the trackpad are blocked. Use left ⌘ for ⌘-click, or pick
  another hold key in the settings.
- Finger positions, brightness, playback, Show Desktop and Mission Control use undocumented macOS
  functions. A macOS update may break them, and the app cannot be on the Mac App Store.

## Build

You need the Xcode Command Line Tools (`xcode-select --install`), not Xcode.

```bash
./scripts/build-app.sh
open build/Edgewise.app
```

To keep the Accessibility permission across rebuilds, sign with your own certificate:
`SIGN_IDENTITY="Your certificate" ./scripts/build-app.sh`.

## Development

```bash
./scripts/test.sh
CONFIG=debug ./scripts/build-app.sh
```

- `Sources/TrackpadCore`: zones, gestures and hold-key rules. No system calls, unit-tested.
- `Sources/Edgewise`: trackpad reading, input blocking, system controls, map, menu and windows.
- `scripts/make-icon.swift`: draws the app icon.

When reporting a bug, include the output of
`/Applications/Edgewise.app/Contents/MacOS/Edgewise --diagnose`.

## License

Created by [ilyasKerrouche](https://github.com/ilyasKerrouche). Released under the [MIT license](LICENSE):
you can use, change and share it, as long as you keep the copyright notice.
