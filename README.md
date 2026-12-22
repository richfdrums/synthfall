# Synthfall

A falling-blocks game for iPhone and iPad with a synthwave heart. The scenery moves to the music, and the setting sun is your power meter.

<p>
  <img src="docs/screenshots/iphone-menu.jpg" width="32%" alt="Title screen: a striped sun setting over a neon grid">
  <img src="docs/screenshots/iphone-play.jpg" width="32%" alt="Mid-game, with blocks stacked in front of the sun">
  <img src="docs/screenshots/iphone-overdrive.jpg" width="32%" alt="Rows dissolving into sparks during Overdrive">
</p>
<img src="docs/screenshots/ipad-landscape.jpg" width="98%" alt="Playing in landscape on iPad, with side panels">

## The game

**Drive** has modern rules: hold, ghost piece, piece previews, wall kicks, T-spins, combos and back-to-back bonuses.

**Classic** has one preview and no hold, ghost, wall kicks or Overdrive.

**Overdrive** is the twist in Drive. Clearing lines lights the sun from the bottom up. When it is full, trigger Overdrive for 12 seconds of slow gravity and double points. During it, every clear also vaporizes your lowest unfinished row.

**Drop on the beat** in Drive to charge the sun faster and score extra.

## Controls

| Action | Touch | Keyboard | Controller |
| --- | --- | --- | --- |
| Move | Drag sideways | ← → or A D | D-pad or left stick |
| Rotate right / left | Tap right / left half | ↑, W or X / Z | A / B |
| Fall faster | Drag down | ↓ or S | Down |
| Drop | Flick down | Space | D-pad up |
| Hold | Flick up, or tap Hold | C or left Shift | X or a shoulder button |
| Overdrive | Tap Overdrive, or two-finger tap | Return or V | Y or right trigger |
| Pause | Pause button | Esc or P | Menu |

Keyboard and controller support has not been tested yet.

**Calm visuals** in Settings removes flashes and shake.

## Build and run

You need Xcode and iOS 17 or later. The project has no package dependencies.

```bash
open Synthfall.xcodeproj
```

Pick a simulator and press Run.

### Install on your iPhone or iPad

1. Copy `Local.xcconfig.example` to `Local.xcconfig` and set your Team ID. Use that file, not Xcode's Signing pane.
2. Connect the device by cable, or pair it over Wi-Fi in **Window → Devices and Simulators**. Turn on **Settings → Privacy & Security → Developer Mode** on the device.
3. Unlock the device, then run one of these:

```bash
./iphone-install
```

```bash
./ipad-install
```

Each script builds the app, installs it and opens it. If you have several devices of one type, name one: `./iphone-install "My iPhone"`. With a free Apple account, run it again every 7 days.

### Change the project

The Xcode project is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen). After adding or removing files, run `xcodegen`.

## Change the soundtrack

Put `.mp3` files in `music/`, then map their beats, energy and key:

```bash
python3 Tools/analyze_music.py
```

This needs Python with numpy, plus ffmpeg. A track that has not been analyzed still plays, but the scenery does not follow it and it has no on-beat drops.

## Music

| Track | Artist |
| --- | --- |
| Moonlit Skyline | Nihilore |
| The Absurd | Nihilore |
| Oblivious | Not tagged in the file |
| Reaching out My Hand I'm Running, Chasing your Shadow | Not tagged in the file |

The music belongs to its creators. Check each track's license before you distribute the game or this repository.
