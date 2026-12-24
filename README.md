# Darby Do!

Darby Do! is a Mega Man style side-scroller made for three kids: Trilby, Darby and Marvin. Each one plays as themselves and knocks down floating letter robots, by throwing acorns, in the order that spells their name. It is drawn as 16-bit pixel art at a low resolution and scaled up in whole steps, and it is built to be played on an iPad with touch controls.

Play it at https://happycollision.github.io/darbydo/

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

| Action | Keyboard | Touch |
|--------|----------|-------|
| Move | Left/Right arrows or A/D | Left and right buttons, bottom left |
| Jump | Up arrow, W or Z | Jump button, bottom right |
| Throw or fire | Space or X | Shoot button, bottom right |
| Pause | P | Pause button, top right |
| Restart the level | R | Restart button, top left |
| Back to the title | Esc | Exit button, top left |
| Move the remaining letters | T | Shuffle button, top right |

On the title screen, Left/Right and Enter or Space pick a hero, or press 1, 2 or 3. The touch buttons appear after the first touch, and you can hold a move button while pressing jump or shoot.

## Development

```bash
bun install
bun run dev      # dev server
bun run build    # type-check and build to dist/
./deploy.sh      # build and publish to the gh-pages branch
```

The game is Phaser 3.90.0 (pinned), TypeScript and Vite. The published page checks `version.json` every 30 seconds and reloads itself after a new deploy, so iPads pick up updates without a manual refresh.

While developing, `?play=trilby&level=0` (or `darby`, `marvin`, with a 0-based level) skips the title screen, `?touch` shows the touch buttons on a desktop, and `?fps` shows the frame rate. In a game, the 1, 2 and 3 keys jump to that level.

## Art

The heroes (with and without their slingshot and blaster), letter robot, gorilla, pickups, weapons, gate, logo and app icon started as AI-generated images in `art/raw/`. `tools/art/build.py` turns them into true 1:1 pixel art following `art/manifest.json`. The small UI sprites are drawn as ASCII grids in `tools/art/handmade.py`, and `tools/art/fonts.py` makes bitmap fonts from Press Start 2P. Backgrounds, tiles and effects come from free CC0 packs by ansimuz in `art/vendor/` and are assembled by `tools/art/env.py`. Each tool runs with `uv run tools/art/<tool>.py`, and the images in `public/assets/` are their output.

## iOS app

`ios/` holds a small iOS and iPadOS app that runs the same web build offline in a full-screen web view, for private TestFlight builds. See [ios/README.md](ios/README.md) for how to build and upload it.

## Credits

Music by Drozerix, environment art by ansimuz, and the Press Start 2P font. See [CREDITS.md](CREDITS.md) for details and licences.
