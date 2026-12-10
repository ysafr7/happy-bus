# Happy Bus

A calm game for children aged 3–6. A yellow bus drives over soft hills, picks up passengers at stops and collects notes. You can't lose. This is the MVP from the spec: level 1, "Колёса крутятся", as an endless drive, plus the horn from level 2.

## Run

1. Open `HappyBus.xcodeproj` in Xcode 16 or newer.
2. Under Signing & Capabilities, choose your team. If the bundle ID `com.example.happybus` is taken, change it.
3. Pick your iPhone or iPad, or a simulator, and press Run.

No CocoaPods or SPM. Requires iOS 16+. Landscape only.

In the simulator you can pass launch arguments (Edit Scheme → Arguments): `-autodrive YES` holds the gas pedal for you, and `-autoplay YES` presses Play on the splash screen by itself.

## Startup

1. **iOS launch screen**: a static picture of sky, logo and bus (`Support/Info.plist`, `LaunchLogo`).
2. **Loading splash** (`SplashScene`): the loading bar is a road. The bus drives along it with the real loading progress (textures, sound, the first road pieces), stops at the bus stop, the bunny and the girl get on, and a Play button pops up. It stays at least 1.5 s.
3. **Game** (`GameScene`): opens when Play is tapped.

## Controls

| Control | Where | What it does |
|---|---|---|
| Brake | left half of the screen | slows down smoothly; once stopped, backs up slowly |
| Gas | right half of the screen | speeds up smoothly to 240 pt/s |
| Horn (yellow circle) | above the gas pedal | "beep-beep" |
| Pause | top left | hold for 2 seconds; tap anywhere to resume |

Multitouch works, so you can hold the gas and press the horn at the same time.

## Structure

```
HappyBus/
  App/            AppDelegate + SceneDelegate, GameViewController (scene is 390 pt tall, width follows the screen)
  Game/
    SplashScene   loading splash: rays, hills, logo, bus as the progress bar, Play button
    GameScene     main loop: driving, stop assist, boarding, notes, camera, road chunks
    Bus           chassis + 2 wheels on SKPhysicsJointPin, doors, windows, visual suspension
    Terrain       road profile (sum of sines, flat start, level hollows at stops)
    RoadChunk     1024-pt road pieces: texture (drawn in the background), edgeChain physics, props
    Stop          stop types, passengers and their state
    Parallax      4 background layers
    HUD           buttons and counters (no text)
    Sound         AVAudioEngine, .ambient category, the song's melody for the notes
    Art           textures from the asset catalog + sizes from art.json, the note drawn in code
  Resources/      Assets.xcassets (PNG @2x/@3x, AppIcon), art.json, Sounds/*.wav
Design/svg/       source SVGs from the design preview
Tools/            asset and sound generators
```

## Rebuilding assets

```sh
swift Tools/build_assets.swift   # SVG → PNG @2x/@3x, art.json, AppIcon
python3 Tools/make_sounds.py     # synthesized WAVs (MVP placeholders)
```

## Decisions on the spec's open questions

- **Stop assist:** on. From about 240 pt out, the bus slows down on its own so that the door stops at the stop.
- **Level length:** the road is endless in the MVP; there is no end after 5 stops.
- **Progress:** progress is not saved, and the menu, garage and reward screen are not built (outside the MVP).
