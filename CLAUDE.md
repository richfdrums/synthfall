# Synthfall

Native iOS/iPadOS falling-blocks game. Swift 5 mode, SwiftUI, Metal, AVFoundation. iOS 17+, no dependencies.

## Commands

```bash
xcodegen   # after adding, removing or renaming files, or editing project.yml
xcodebuild test -project Synthfall.xcodeproj -scheme Synthfall -destination 'platform=iOS Simulator,name=iPhone 17'
./iphone-install   # or ./ipad-install: Release build onto a paired physical device
python3 Tools/analyze_music.py   # after changing music/; rewrites Resources/tracks.json (numpy, ffmpeg)
swiftc -o /tmp/make_icon Tools/make_icon.swift && /tmp/make_icon Synthfall/Resources/Shaders.msl Synthfall/Resources/Assets.xcassets/AppIcon.appiconset/icon.png
```

`Synthfall.xcodeproj` and `Synthfall/App/Info.plist` are generated. Edit `project.yml` instead. Signing comes from `Base.xcconfig` and the uncommitted `Local.xcconfig`; never put a team ID in a committed file.

## How it fits together

`Renderer.draw` is the game loop. Each frame it calls `GameSession.frame(dt)`, which polls input, advances `GameEngine`, and passes the drained `GameEvent`s to `SceneFX` (light), `SoundEffects`, `Haptics` and the HUD.

- `Engine/`: all rules, as a value type that imports only Foundation. Keep rendering, audio and wall-clock time out of it. Seeded, so tests are deterministic.
- `Game/`: `GameSession` (flow and event reactions), input, settings, and `Bot` (debug only).
- `Render/`: `SceneFX` turns state into sprites and uniforms; `Renderer` draws them, then bloom and lens effects. `GameLayout` positions everything for both Metal and SwiftUI.
- `Audio/`: `MusicPlayer` reads precomputed beats and band energy from `tracks.json`, with no live analysis. `SoundEffects` synthesizes every effect in code.
- `UI/`: SwiftUI menus and HUD over the Metal view.

## Things to know

- Shaders are in `Resources/Shaders.msl` and compile at launch, so a shader error is a launch crash, not a build error. This avoids needing Xcode's separate Metal Toolchain. Do not rename the file to `.metal`.
- `Uniforms` and `Sprite` are declared in both `Shaders.msl` and `Renderer.swift` and must match. `Tools/make_icon.swift` also fills them by position.
- Board `y` counts up from the floor; screen `y` counts down. Convert with `GameLayout.center(x:y:)`.
- `GameSession` is `@Observable` and runs every frame. Assign observed properties only when they change (see `syncHUD`), and mark the rest `@ObservationIgnored`.
- New flashes or shake must respect `SceneFX.calm`.
- Keep color fringing (`tune.y`) low. Higher values made pieces in the Next panel look like other colors.
- `LayoutTests` covers iPhone SE through 13-inch iPad. iPhone is portrait only; iPad rotates and resizes.

- The code is GPL-3.0. The music is CC BY 4.0 by Nihilore, which requires the credits in the README and in `CreditsSection`. Do not rename or edit the tracks.
- The game is installed with the scripts only. There are no plans for the App Store.

## Playtesting without hands

Debug builds accept launch arguments:

```bash
xcrun simctl launch --terminate-running-process booted com.synthfall.game -autoplay YES -charge YES -seenHelp YES
```

`-autoplay` plays by itself once a game starts, `-charge` starts with a nearly full sun, and `-seenHelp` skips the first-run help. You still have to tap DRIVE. Autoplay scores are saved as best scores on that simulator.

Run one simulator at a time; two at once badly overloaded the Mac this was built on.
