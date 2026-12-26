# Darby Do!

Darby Do! is a Mega Man style side-scroller made for three kids: Trilby, Darby and Marvin. Each one plays as themselves and knocks down floating letter robots, by throwing acorns, in the order that spells their name. It is drawn as 16-bit pixel art at a low resolution and scaled up in whole steps. It runs on iPhone and iPad with touch buttons and on Apple TV with the Siri Remote or a game controller, and reaches the family through TestFlight.

## Characters

Pick a hero on the title screen.

| Hero | Difficulty | Levels | What changes |
|------|------------|--------|--------------|
| Trilby | No jumping | 2 | No platforms. The robots float at standing height and stay still. A wrong letter only makes the robot shake. |
| Darby | Easy | 2 | A few low platforms. The robots drift in small circles and shoot straight back after a wrong letter. |
| Marvin | Hard | 3 | Platforms everywhere. The robots fly in wider circles, shoot at you after a wrong letter, and sometimes flash orange and fire on their own. The last level is a gorilla boss. |

## How to play

Hit the letters in order. Each correct letter flies up into its slot at the top of the screen. When the name is spelled, the gate at the end of the level opens; walk into it to go to the next level. Spelling the name on the last level (or beating the gorilla) wins the game.

You have 3 hearts and lose one each time something hits you, followed by a second of safety. Hearts and big hearts along the way give more. If you run out, the level starts again with 3 hearts. You throw acorns, one per press. Two weapons wait along each letter level, and each lasts 15 seconds: the slingshot fires five acorns in a fan, and the toy blaster fires fast laser bolts and keeps firing while you hold the button. Laser bolts never make a robot angry, even on a wrong letter. You cannot fire again while 3 of your shots are still on screen.

## Controls

| Action | Game controller | Siri Remote | Keyboard | Touch (iPhone, iPad) |
|--------|-----------------|-------------|----------|----------------------|
| Move | D-pad or left stick | Thumb on the left or right of the clickpad | Arrows, A and D | Arrow buttons |
| Jump | A | Click the clickpad | Up, W, Z, Return | Red button |
| Shoot | X or B, right shoulder, right trigger | Play/Pause | Space, X | Green button |
| Pause | Menu | Back | P, Esc | Pause button |

Pausing opens a menu: resume, restart the level, move the remaining robots, or exit to the title. On the title screen, left and right pick a hero. On iPhone and iPad you can hold a move button while pressing jump or shoot.

## Development

The game is Swift and SpriteKit with no third-party libraries, in `apple/`. It needs a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
cd apple
xcodegen
open DarbyDo.xcodeproj    # schemes DarbyDo-iOS and DarbyDo-tvOS
```

See [apple/README.md](apple/README.md) for the simulator script, the launch arguments for testing and the TestFlight upload.

The game started as a web game written in TypeScript with Phaser. That version was retired; its last commit is `fb36462`.

## Art

The heroes (with and without their slingshot and blaster), letter robot, gorilla, pickups, weapons, gate, logo and app icon started as AI-generated images in `art/raw/`. `tools/art/build.py` turns them into true 1:1 pixel art following `art/manifest.json`. The small UI sprites are drawn as ASCII grids in `tools/art/handmade.py`, and `tools/art/fonts.py` makes bitmap fonts from Press Start 2P. Backgrounds, tiles and effects come from free CC0 packs by ansimuz in `art/vendor/` and are assembled by `tools/art/env.py`. Each tool runs with `uv run tools/art/<tool>.py`, and the images in `apple/assets/` are their output. `tools/art/tvos.py` composes the Apple TV icon and Top Shelf pictures from them.

## Credits

Music by Drozerix, environment art by ansimuz, and the Press Start 2P font. See [CREDITS.md](CREDITS.md) for details and licences.
