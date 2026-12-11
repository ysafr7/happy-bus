# Happy Bus

A calm game for children aged 3–6. A yellow bus drives over soft hills, picks up passengers at stops and collects notes. You can't lose. This is the MVP from the spec: level 1, "Колёса крутятся", as one route from the start station to the finish station, plus the horn from level 2.

## Run

1. Open `HappyBus.xcodeproj` in Xcode 16 or newer.
2. Under Signing & Capabilities, choose your team. If the bundle ID `com.example.happybus` is taken, change it.
3. Pick your iPhone or iPad, or a simulator, and press Run.

No CocoaPods or SPM. Requires iOS 16+. Landscape only.

In the simulator you can pass launch arguments (Edit Scheme → Arguments): `-autodrive YES` drives for you (gas down, let go near each stop), `-skipstops YES` together with it keeps the gas down past every stop, `-autoplay YES` presses Play on the splash screen by itself, and `-startx 16200` starts the bus just before the finish with three passengers. In Debug builds the console logs each stop and the finish time (`[stop]`, `[route]`).

## Startup

1. **iOS launch screen**: a static picture of sky, logo and bus (`Support/Info.plist`, `LaunchLogo`).
2. **Loading splash** (`SplashScene`): the loading bar is a road. The bus drives along it with the real loading progress (textures, sound, the first road pieces), stops at the bus stop, the bunny and the girl get on, and a Play button pops up. It stays at least 1.5 s.
3. **Game** (`GameScene`): opens when Play is tapped. The route:
   - **Start:** the bus waits under the start station canopy. The traffic light goes red, yellow, green, the barrier lifts, and the bus may go.
   - **Route:** long stretches of hills with 7 stops (shelter, mushroom, farm, beach, sign), 3 passengers at each: up to 21 passengers. With every stop taken the route lasts about 2 minutes.
   - **Finish:** the bus drives under the chequered arch and breaks the ribbon; confetti flies. The bus drives itself to the platform, the doors open, every passenger gets off and waves. Then a replay button pops up and starts the route again.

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
    GameScene     main loop: level phases, driving, stop assist, boarding, notes, camera, road chunks
    Stations      start station (light, barrier), finish arch (ribbon), confetti
    Bus           chassis + 2 wheels on SKPhysicsJointPin, doors, windows, visual suspension
    Terrain       road profile (sum of sines, flat at both stations, level hollows at stops)
    RoadChunk     1024-pt road pieces: texture (drawn in the background), edgeChain physics, props
    Stop          stop types, passengers and their state
    Parallax      4 background layers and the sun
    HUD           buttons and counters (no text)
    Sound         AVAudioEngine, .ambient category, the song's melody for the notes
    Art           textures from the asset catalog + sizes from art.json, the note drawn in code
  Resources/      Assets.xcassets (PNG @2x/@3x, AppIcon), art.json, Sounds/*.wav, Sounds/music_wheels.m4a
Design/svg/       source SVGs from the design preview
Tools/            asset and sound generators
```

## Rebuilding assets

```sh
swift Tools/build_assets.swift   # SVG → PNG @2x/@3x, art.json, AppIcon
python3 Tools/make_sounds.py     # synthesized WAVs (MVP placeholders)
# background song: AAC from the source MP3
afconvert -f m4af -d aac -b 160000 <song>.mp3 HappyBus/Resources/Sounds/music_wheels.m4a
```

## Decisions on the spec's open questions

- **Music:** "The Wheels on the Bus" (AudioJungle, audiopuppy, item 22881653) plays while the bus drives. It fades out and pauses when the bus stands still (light, stops, finish, pause) and carries on from the same spot. The file in the repo is the store **preview**; replace it with the licensed track before release.
- **Stop assist:** on, but only when the gas is let go. Within about 240 pt of a stop, releasing the gas makes the bus roll on and stop with the door at the stop. Holding the gas drives past the stop without picking anyone up; the stop stays open, so you can back up to it. With `-autodrive` the gas is released near each open stop.
- **Level length:** one route with 7 stops about 2450 pt apart, about 2 minutes and up to 21 passengers, from the start station to the finish station (design "Happy Bus: старт и финиш"). Measured with `-autodrive`: finish at 118 s from the scene start, 21 passengers.
- **Progress:** progress is not saved, and the menu and garage are not built (outside the MVP). The finish celebration (ribbon, confetti, passengers waving) stands in for the reward screen.
