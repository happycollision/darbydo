# Credits

## Music

All music by **Drozerix** - Released to Public Domain

- [Drozerix on The Mod Archive](https://modarchive.org/member.php?84702)

### Tracks Used

| Level | Track | Link |
|-------|-------|------|
| 1 | Cabin Fever! | [modarchive.org](https://modarchive.org/module.php?174833) |
| 2 | CHiP_OVERTURE | [modarchive.org](https://modarchive.org/module.php?172185) |
| 3 | Augmented_Emotions | [modarchive.org](https://modarchive.org/module.php?172184) |

From Drozerix's profile: *"Feel free to use my music in whatever (PC game, video, program etc.)"*

The tunes are the tracker modules in `art/music/`, rendered to `apple/Audio/music/` by `tools/audio/render-music.sh`.

Sound effects are synthesized from the recipes in `tools/audio/sfx-recipes.ts` and rendered to `apple/Audio/sfx/` by `tools/audio/render-sfx.sh`.

## Environment Art

Tiles, parallax backgrounds, props, and the poof and explosion effects are by [Luis Zuno (ansimuz)](https://opengameart.org/users/ansimuz), released under [CC0](http://creativecommons.org/publicdomain/zero/1.0/). Credit is not required, and is given gladly. The packs are kept in `art/vendor/`, each with a `SOURCE.md`, and `tools/art/env.py` crops and arranges them without resampling.

- [Sunny Land 2D Pixel Art Pack](https://opengameart.org/content/sunny-land-2d-pixel-art-pack)
- [SunnyLand - Forest](https://opengameart.org/content/sunnyland-forest)
- [SunnyLand Woods](https://opengameart.org/content/sunnyland-woods)
- [SunnyLand Expansion Pack: Trees](https://opengameart.org/content/sunnyland-expansion-pack-trees)
- [SunnyLand Tall Forest Environment](https://opengameart.org/content/sunnyland-tall-forest-environment)
- [SunnyLand Forest of Illusion](https://opengameart.org/content/sunnyland-forest-of-illusion)
- [Animated Explosions](https://opengameart.org/content/animated-explosions)

Only the artwork from these packs is used. The demo music bundled with some Sunny Land archives is not part of the game.

## Font

[Press Start 2P](https://fonts.google.com/specimen/Press+Start+2P), Copyright 2012 The Press Start 2P Project Authors (cody@zone38.net), with Reserved Font Name "Press Start 2P". Licensed under the [SIL Open Font License 1.1](https://openfontlicense.org/); the full text is in `apple/assets/fonts/OFL.txt`. `tools/art/fonts.py` rasterises it into the game's bitmap font sheets.

## Character Art

The heroes, letter robot, gorilla boss, pickups, exit gate, title logo and app icon were generated with an AI image model as high-resolution pixel-art images (`art/raw/`) and converted to true 1:1 pixel art by this repository's `tools/art/build.py`. The small UI sprites (bullets, sparks, hearts, letter slots, buttons) were drawn by hand as ASCII grids in `tools/art/handmade.py`.

## Tools

- [libopenmpt](https://lib.openmpt.org/libopenmpt/), through ffmpeg, decodes the tracker modules when the music files are rendered. The apps themselves use no third-party libraries.
