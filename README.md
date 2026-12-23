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

## Install on your iPhone or iPad

Synthfall is not on the App Store. You build it and install it from a Mac.

You need:

- A Mac with Xcode, and an Apple ID signed in under **Xcode → Settings → Accounts**. A free account works, but the app stops opening after 7 days and must be installed again.
- An iPhone or iPad with iOS or iPadOS 17 or later.

### 1. Set up signing (once)

```bash
cp Local.xcconfig.example Local.xcconfig
```

Edit `Local.xcconfig` and set both values:

- `SYNTHFALL_TEAM`: your Team ID. The example file says where to find it.
- `BUNDLE_ID_PREFIX`: a prefix of your own, such as `com.yourname.synthfall`. A bundle ID can belong to only one Apple account, so the default does not work for other people.

Git ignores this file. Do not set the team in Xcode's Signing pane, because regenerating the project erases it.

### 2. Prepare the device (once)

1. Connect the device to the Mac with a cable, and tap **Trust** on the device if it asks.
2. In Xcode, open **Window → Devices and Simulators** and wait for the device to appear. To install without a cable later, select **Connect via network**.
3. On the device, turn on **Settings → Privacy & Security → Developer Mode**. The device restarts.

### 3. Install

Unlock the device, then run the script for it:

```bash
./iphone-install
```

```bash
./ipad-install
```

The script builds the app, installs it and opens it. Run it again to update the app.

If you have more than one iPhone or iPad, give the name of the one to use:

```bash
./iphone-install "My iPhone"
```

### If it does not work

| Problem | What to do |
| --- | --- |
| "Expected exactly one matching physical iPhone, found 0" | Pair the device in **Devices and Simulators**. If you gave a name, check that it matches exactly. |
| "found 2" or more | Give the device name, as shown above. |
| The build cannot register the bundle identifier | Choose a different `BUNDLE_ID_PREFIX`. |
| The app installs but does not open, on a free account | On the device, open **Settings → General → VPN & Device Management** and trust your developer account. |
| The device is not found or the install stalls | Unlock the device. Connect it with a cable, or put it on the same Wi-Fi network as the Mac. |

## Develop

To run the game in a simulator, open the project, pick a simulator and press Run. This needs no signing setup.

```bash
open Synthfall.xcodeproj
```

The Xcode project is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen). After adding or removing files, run `xcodegen`.

## Change the soundtrack

Put `.mp3` files in `music/`, then map their beats, energy and key:

```bash
python3 Tools/analyze_music.py
```

This needs Python with numpy, plus ffmpeg. A track that has not been analyzed still plays, but the scenery does not follow it and it has no on-beat drops.

The game takes titles and artists from the files' tags. If a file has no artist tag, add it to `UNTAGGED_ARTISTS` in the script. If you add music by someone else, update the credits below and in `CreditsSection` in `Synthfall/UI/Overlays.swift`.

## Credits

Music by [Nihilore](https://www.nihilore.com), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) ([Nihilore's license page](https://www.nihilore.com/license)). The tracks are unmodified:

- Moonlit Skyline
- Oblivious
- Reaching out My Hand I'm Running, Chasing your Shadow
- The Absurd

## License

Copyright © 2026 Rich Fredericks. Synthfall is free software under the GNU General Public License v3.0. See [LICENSE](LICENSE).

The files in `music/` are not covered by that license. They keep their own, listed under Credits.
