# Happy Bus

A calm game for children aged 3–6. A yellow bus drives over soft hills, picks up passengers at stops and collects notes. You can't lose. This is the MVP from the spec: level 1, "Колёса крутятся", as one route from the start station to the finish station, plus the horn from level 2.

## Run

1. Open `HappyBus.xcodeproj` in Xcode 16 or newer.
2. Under Signing & Capabilities, choose your team. If the bundle ID `com.example.happybus` is taken, change it.
3. Pick your iPhone or iPad, or a simulator, and press Run.

No CocoaPods or SPM. Requires iOS 16+. Landscape only.

In the simulator you can pass launch arguments (Edit Scheme → Arguments): `-autodrive YES` drives for you (gas down, let go near each stop), `-skipstops YES` together with it keeps the gas down past every stop, `-autoplay YES` presses Play on the splash screen by itself, `-autobus london` picks a bus in the garage and drives off by itself, `-autosettings YES` opens the sound settings from the garage, `-autoloc london` makes the map drive to a place by itself, and `-startx 16200` starts the bus just before the finish with three passengers. In Debug builds the console logs each stop and the finish time (`[stop]`, `[route]`).

## Startup

1. **iOS launch screen**: a static picture of the bus stop from the loading splash: logo, the New York bus with riders in the windows, three passengers waving (`Support/Info.plist`, `LaunchLogo`, drawn by `Tools/build_assets.swift`).
2. **Loading splash** (`SplashScene`, design "Happy Bus: варианты заставки и загрузки", variant 4): the bus waits at the stop with its doors open. With the real loading progress (textures, sound, the first road pieces) five passengers hop in one by one, and a circle under the logo lights up for each. Then the doors close, the riders show in the windows, and a Play button pops up at the empty stop; Play makes the bus honk and drive off. It stays at least 1.5 s.
3. **Garage** (`GarageScene`, design "Happy Bus: выбор автобуса"): opens when Play is tapped. No words: the yellow arrows, a swipe or the little buses along the bottom change the bus; it drives out, the next one rolls in and opens its door. Tapping the bus honks; the red button drives off to the map. There are 10 buses: a school bus (the default, first in the strip), a European and an American coach, an open-top sightseeing bus, a New York bus, a zebra safari bus, a Paris bus, a Tokyo minibus, a camper, and a London double-decker. The choice is remembered between launches. The back button returns to the splash; the gear next to it opens the sound settings.
   - **Sound settings** (`SettingsScene`, design "Экран настроек игры"): the side window of a big bus with three sliders, each a road with a little bus for the knob: music, coins (the collected notes) and effects (horn, doors, dings…), 0–100 in steps of 5. A switch under the gear turns all sound off (the headlamp goes dark, the sliders go grey); moving a slider turns sound back on. Kept between launches; the back arrow returns to the garage.
4. **Island map** (`MapScene`, design "Happy Bus: карта островов"): opens after the garage. Four islands with 10 places (village, London, New York, snow forest, Kyiv, Malaga, safari, Italy, France, Japan) on a ring road with bridges, starting at the bus depot. There are no names: the place the bus stands on is in the spotlight (design "Happy Bus: активная локация на карте"): its badge is bigger, sits on a yellow rim and gently breathes, and the other badges are smaller and paler. The bus on the map is the one picked in the garage (its preview with passengers). Tap a badge: the bus drives there along the roads by the shortest way, and the place's level starts. Tapping the place the bus already stands on starts it at once. The bus's place is remembered between launches. The back button returns to the garage.
5. **Game** (`GameScene`): the route of the chosen place. Every place has its own start and finish stations, three kinds of stops (a red phone box in London, an igloo in the snow forest, a gelato stand in Italy…), big roadside objects (safari animals, a double-decker, a yellow taxi, palms, a snowman, chestnut trees) and its earth colour (cobbles in Kyiv), from the design "Happy Bus: уровни по локациям". The village keeps its hills, clouds and a plain round sun; every other place has a wide panorama with its landmarks (Big Ben, the Statue of Liberty at night, the Eiffel Tower, Mount Fuji…) that slides by once over the whole route. The route:
   - **Start:** the bus waits under the start station canopy. The traffic light goes red, yellow, green, the barrier lifts, and the bus may go.
   - **Route:** long stretches of hills with 7 stops (the place's three stop kinds in turn), 3 passengers at each: up to 21 passengers. With every stop taken the route lasts about 2 minutes.
   - **Finish:** the bus drives under the chequered arch and breaks the ribbon; confetti flies. The bus drives itself to the platform, the doors open, every passenger gets off and waves. Then two buttons pop up: replay (the same place again) and the depot (back to the map).

## Controls

| Control | Where | What it does |
|---|---|---|
| Brake | left half of the screen | slows down smoothly; once stopped, backs up slowly |
| Gas | right half of the screen | speeds up smoothly to 240 pt/s |
| Horn (yellow circle) | left of the gas pedal | "beep-beep" |
| Pause | top left | hold for 1 second; tap anywhere to resume, or the depot button to go back to the map |

Multitouch works, so you can hold the gas and press the horn at the same time.

## Structure

```
HappyBus/
  App/            AppDelegate + SceneDelegate, GameViewController (scene is 390 pt tall, width follows the screen)
  Game/
    SplashScene   loading splash: passengers board the bus as the progress, Play button
    SettingsScene sound settings: music / coins / effects volume, all sound off
    MapScene      island map: badges, the bus driving along the ring road, place picking
    GarageScene   choosing the bus: turntable, arrows, swipe, strip of little buses
    Buses         the 10 bus models (layers, door, windows) and BusArt, which builds a bus picture from them
    Locations     the 10 places (sky, panorama, ground, stations, stops, roadside objects) and the map's road graph
    GameScene     main loop: level phases, driving, stop assist, boarding, notes, camera, road chunks
    Stations      start station (light, barrier), finish arch (ribbon), confetti
    Bus           chassis + 2 wheels on SKPhysicsJointPin with the chosen bus's picture, doors, windows, visual suspension
    Terrain       road profile (sum of sines, flat at both stations, level hollows at stops)
    RoadChunk     1024-pt road pieces: texture (drawn in the background), edgeChain physics, props
    Stop          stop types, passengers and their state
    Parallax      village: sky, round sun, clouds, hills; other places: sky, earth and the sliding panorama
    HUD           buttons and counters (no text)
    Sound         AVAudioEngine, .ambient category, the song's melody for the notes; AudioSettings (volumes, all sound off)
    Art           textures from the asset catalog + sizes from art.json, the note drawn in code
  Resources/      Assets.xcassets (PNG @2x/@3x, AppIcon), art.json, Sounds/*.wav, Sounds/music_wheels.m4a
Design/svg/       source SVGs from the design previews (badge_* and map_* are copied from Design/map; bus_* and garage_bg are the garage design's layers)
Design/map/       the island map design: badges, map background, map bus, depot
Tools/            asset and sound generators
```

## Rebuilding assets

```sh
python3 Tools/make_locations.py  # Design/map → badges and map pieces in Design/svg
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
