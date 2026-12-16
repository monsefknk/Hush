# Hush — one key mutes every microphone

[![CI](https://github.com/monsefknk/Hush/actions/workflows/ci.yml/badge.svg)](https://github.com/monsefknk/Hush/actions/workflows/ci.yml)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![macOS 14](https://img.shields.io/badge/macOS-14%2B-000?logo=apple)
![License](https://img.shields.io/badge/license-MIT-lightgrey)

Every call app has its own mute button, in a different place, and none of them help when you're in
the wrong window. **Hush** mutes your Mac's microphones at the system level with one global shortcut,
and its menu bar icon shows which apps are listening right now.

- **Tap** ⌃⌥M to mute or unmute.
- **Hold** it to flip only while held: push-to-talk when muted, a cough button when live.

| Muted: apps still connected, hearing silence | Live |
|---|---|
| ![](screenshots/muted-light.png) | ![](screenshots/live-dark.png) |

<p align="center"><img src="screenshots/hud-dark.png" width="420" alt="The Muted and Live badges"></p>

<!-- A short GIF of tapping the shortcut during a call goes here: screenshots/demo.gif -->

## Features

- **System-wide mute.** Hush mutes the input *devices*, so it works in Zoom, Meet, Teams, FaceTime,
  Discord, Slack huddles and browsers at once, and it covers apps you forgot were listening.
- **Every microphone.** Built-in, USB and Bluetooth mics are all muted together. Plug in a headset
  while muted and it's muted too.
- **Stays muted.** If a call app turns the mic back on behind your back, Hush notices the change and
  mutes it again within a moment.
- **Who's listening.** The menu lists the apps reading from a microphone right now (macOS 14.4+),
  with browser and Electron helpers folded into their app.
- **Feedback you can't miss:** a Muted/Live badge near the bottom of the screen, an optional sound,
  and the menu bar icon (`mic.slash` muted, `mic.fill` live and in use).
- **Exact restore.** Mics without a mute switch are silenced by setting their input volume to zero,
  and their previous level is restored when you unmute.
- **Never stuck muted, never overrides you.** Quitting Hush (including `kill` or logging out) unmutes
  what Hush muted. Hush only ever reverses its own changes, so a mic you muted yourself, or with a
  headset button, stays muted when Hush goes live.
- Shortcut presets (⌃⌥M, ⌃⌥Space, ⇧⌘0, F5, F19), "start muted", open at login, no Dock icon.

## Install

**Download:** get `Hush.zip` from the [latest release](https://github.com/monsefknk/Hush/releases/latest),
unzip it and move **Hush.app** to Applications. The app isn't notarized yet, so the first time macOS
will block it: open **System Settings → Privacy & Security** and click **Open Anyway** (see Known limitations).

**Homebrew:** a cask is on the roadmap.

## Usage

Press **⌃⌥M** anywhere. Click the microphone in the menu bar to see who's listening, switch shortcut,
or change settings.

Two terminal modes help with bug reports:

```bash
/Applications/Hush.app/Contents/MacOS/Hush -status     # devices, their controls, and who's listening
/Applications/Hush.app/Contents/MacOS/Hush -selftest   # mute, verify silence, unmute, verify restore
```

```
MacBook Air Microphone: muted ✓, restored ✓
```

## How it works

- **Muting** uses the CoreAudio HAL's input-scope `kAudioDevicePropertyMute` when a device has a
  settable mute switch, and `kAudioDevicePropertyVolumeScalar` otherwise. Hush never reads audio, so it
  needs **no microphone permission**.
- **Enforcement** is a pure planning function, `MuteBook.plan(devices)`: given the devices' current
  state, it returns the changes needed. While muted it silences everything and records each switch it
  flips. When going live it reverses only those, so it never unmutes a mic someone else muted. It's idempotent, so Hush runs it after *every* device,
  mute or volume change notification. A raised volume gets lowered again, and a new device gets
  muted. Volumes Hush lowered are saved by device UID (stable across reconnects), so a crash can't lose them.
- **Who's listening** reads the HAL's process objects (`kAudioHardwarePropertyProcessObjectList`,
  `kAudioProcessPropertyIsRunningInput`), refreshed when any device's "running somewhere" state
  changes. The executable path is walked up to the outermost `.app`, so "Google Chrome Helper
  (Renderer)" shows as Google Chrome.
- **The shortcut** is a Carbon hot key with both press and release events, so it needs no
  Accessibility permission. A small state machine (`HotkeyGesture`) flips on key-down, so you're
  heard instantly, and the release decides whether the flip sticks. Key-repeat is ignored.

The logic lives in `HushKit`. **19 tests** cover it:

```bash
cd HushKit && swift test
```

## Build from source

Requires Xcode 16 or later and macOS 14.4+ for the listener list (muting works on 14.0).

```bash
brew install xcodegen
xcodegen generate
open Hush.xcodeproj
```

`Hush -snapshot <folder>` renders the README screenshots from sample data and exits.

## Roadmap

- [ ] Record any shortcut, not just presets
- [ ] Auto-mute when a call app starts listening ("join muted, everywhere")
- [ ] Per-app indicator history ("Slack used the mic 3 times today")
- [ ] Homebrew cask

## Known limitations

- **Not signed or notarized.** CI builds are ad-hoc signed, so Gatekeeper warns on first launch:
  use **Open Anyway** in System Settings → Privacy & Security, or run `xattr -dr com.apple.quarantine /Applications/Hush.app`.
  Notarization needs a paid Apple Developer account.
- **Some devices can't be muted.** Continuity (iPhone) microphones expose neither a mute switch nor
  an input volume. Hush lists them as "can't be muted" rather than pretending.
- macOS's own orange privacy dot still appears while an app holds the microphone, even when Hush
  has muted it. That's expected: the app is still connected, it just hears silence.
- The listener list needs macOS 14.4 or later.

## Contributing

Issues and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). If a microphone doesn't
mute, please include the output of `Hush -status`.

## License

MIT © Monsef Kounka
