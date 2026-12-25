# Darby Do for iPhone, iPad and Apple TV

Two native apps built from one Swift and SpriteKit codebase: `DarbyDo-iOS` (iPhone and iPad) and `DarbyDo-tvOS` (Apple TV). They are for private TestFlight builds for family, not for App Store release. Both use the bundle ID `com.happycollision.darbydo`, so they are one app in App Store Connect with two platforms.

The game is a port of the web game in `src/`. It uses the same art (`public/assets/`), the same theme data (`src/data/themes.json`) and the same rules and numbers. The older `ios/` folder is a different app: a web view around the web game. It has the same bundle ID, so upload only one of the two iOS apps to TestFlight.

Requirements: Xcode with the iOS and tvOS simulators, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). There are no other dependencies.

## Build and run

```bash
cd apple
xcodegen            # writes DarbyDo.xcodeproj from project.yml
open DarbyDo.xcodeproj
```

Pick the `DarbyDo-iOS` or `DarbyDo-tvOS` scheme and run. The project file and the two `Info-*.plist` files are generated and not committed; change `project.yml` instead.

From the command line, `sim.sh` builds for a simulator, runs the app with launch arguments and takes a screenshot:

```bash
./sim.sh build tvos
./sim.sh run tvos title 4                       # screenshot in /tmp/shots/title.png after 4 s
./sim.sh run ios boss 5 -play marvin -level 2   # IOS_DEVICE="iPhone 17 Pro" picks another device
```

## Controls

| Action | Game controller | Siri Remote | Keyboard | Touch (iPhone, iPad) |
|--------|-----------------|-------------|----------|----------------------|
| Move | D-pad or left stick | Thumb on the left or right of the clickpad | Arrows, A and D | Arrow buttons |
| Jump | A | Click the clickpad | Up, W, Z, Return | Red button |
| Shoot | X or B, right shoulder, right trigger | Play/Pause | Space, X | Green button |
| Pause | Menu | Back | P, Esc | Pause button |

Pausing opens a menu (RESUME, RESTART, MOVE ROBOTS, EXIT). Up and down move through it, and jump or shoot chooses. On the title screen left and right pick a hero, and the remote's Back button leaves the app.

The touch buttons never show on Apple TV. On iPhone and iPad they show while no game controller is connected; with one connected they show from a touch until the controller is used again.

## Layout

- `project.yml`: the XcodeGen project. Both targets bundle `../public/assets` as `assets/`, `../src/data/themes.json`, and `Audio/`.
- `App/`: app delegate, `GameViewController` (the pixel-perfect view sizing from `src/main.ts`, safe-area insets, scene switching) and `GameView` (finger tracking for the touch pad).
- `Game/Engine/`: the small layer that lets game code read like the web code: `PixelScene` (origin top-left, y down), `Sprite`, `BitmapText`, `Assets`, `Geometry`.
- `Game/Config.swift`, `Types.swift`, `Data/`: ports of `src/config.ts`, `src/types.ts` and `src/data/`.
- `Game/Scenes/`, `Entities/`, `Systems/`, `UI/`: ports of the web files with the same names. `UI/Hud.swift` is `HudScene.ts` plus the pause menu.
- `Game/Input/`: `Controls` merges every source into one per-frame state. Sources: `GamepadSource` (controllers and the Siri Remote), `KeyboardSource`, the touch pad, and `ScriptSource` for tests.
- `Game/Audio/`: `Sfx` and `Music` play the files in `Audio/`. They use the ambient audio session, as games usually do: on iPhone and iPad, Silent Mode silences the game, and it plays along with the user's own music instead of stopping it.
- `Audio/`: music (`music/track1-3.m4a`) and sound effects (`sfx/*.wav`), rendered from the web game by `tools/audio/render-music.sh` and `tools/audio/render-sfx.sh`. Rerun them after changing a tune or a recipe in `src/audio/Sfx.ts`.
- `tvOS/Assets.xcassets`: the Apple TV layered icon and Top Shelf images, written by `uv run tools/art/tvos.py`. The iPhone and iPad icon comes from `../ios/DarbyDo/Assets.xcassets`, written by `tools/art/build.py`.

## Launch arguments for testing

Pass these after the bundle ID to `xcrun simctl launch`, or after the wait time to `sim.sh run`. They set up the first level only.

- `-play <trilby|darby|marvin>` and `-level <0-based>`: skip the title screen.
- `-weapon <slingshot|blaster>`, `-spell <n>` (first n letters already spelled), `-health <n>`, `-at <x>` (hero's world x).
- `-touch 1`: show the touch buttons. `-fps 1`: frame counter. `-mute 1`: no sound.
- `-script "<steps>"`: scripted input. Steps are separated by `;`: `wait:<ms>`, `down:<action>`, `up:<action>`, `tap:<action>`, `hold:<action>:<ms>`. Actions are `left`, `right`, `up`, `down`, `jump`, `shoot`, `pause`. Example: `-script "wait:1500;down:right;wait:1200;tap:jump;tap:shoot;up:right"`.

The simulator always reports a connected gamepad, so there the touch buttons appear only after a touch or with `-touch 1`.

## TestFlight

The app record is "Darby Do" (App Store Connect app ID 6851879585) with the iOS and tvOS platforms. Each platform has its own build numbers, and both go to the internal TestFlight group "Family". `ITSAppUsesNonExemptEncryption` is already set to false, so builds do not wait on the export compliance question.

Archive unsigned and let the export step sign and upload. A signed archive fails while the team has no registered devices, because Xcode then cannot make a development profile; the App Store profile that the export uses needs no devices.

```bash
xcodegen -q
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

# iPhone and iPad. For Apple TV use -scheme DarbyDo-tvOS and -destination 'generic/platform=tvOS'.
xcodebuild archive -project DarbyDo.xcodeproj -scheme DarbyDo-iOS -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/archives/DarbyDo-iOS.xcarchive \
  CURRENT_PROJECT_VERSION=<next build number> \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
xcodebuild -exportArchive -archivePath build/archives/DarbyDo-iOS.xcarchive \
  -exportOptionsPlist export.plist -exportPath build/export-ios $AUTH
```

`export.plist` holds `method` `app-store-connect`, `destination` `upload`, `signingStyle` `automatic` and `teamID` `9BUYLGNR2B`. Apple allows about 20 uploads per app per day.
