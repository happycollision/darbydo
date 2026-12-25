// The three heroes. Mirrors src/data/characters.ts of the web game; change both.

import CoreGraphics

/// Title screen order: easiest first.
let CHARACTER_ORDER: [CharacterKey] = [.trilby, .darby, .marvin]

let CHARACTERS: [CharacterKey: CharacterDef] = [
  .trilby: CharacterDef(
    key: .trilby,
    name: "TRILBY",
    blurb: "NO JUMPING",
    stars: 1,
    levels: [LevelDef(theme: .hills, music: 1), LevelDef(theme: .forest, music: 2)],
    body: CGSize(width: 14, height: 30),
    // Fingertip, fork centre and barrel tip, measured on the throw and fire frames.
    muzzle: [
      .acorn: Muzzle(up: 18, forward: 14),
      .slingshot: Muzzle(up: 24, forward: 17),
      .blaster: Muzzle(up: 21, forward: 21),
    ],
    platforms: .none,
    bots: BotRules(height: .ground, orbitRadius: 0, orbitDegPerSec: 0, wrongResponse: .shake, randomShots: false)
  ),
  .darby: CharacterDef(
    key: .darby,
    name: "DARBY",
    blurb: "EASY",
    stars: 2,
    levels: [LevelDef(theme: .hills, music: 1), LevelDef(theme: .forest, music: 2)],
    body: CGSize(width: 14, height: 38),
    muzzle: [
      .acorn: Muzzle(up: 23, forward: 20),
      .slingshot: Muzzle(up: 27, forward: 17),
      .blaster: Muzzle(up: 24, forward: 24),
    ],
    platforms: .few,
    bots: BotRules(height: .low, orbitRadius: 20, orbitDegPerSec: 30, wrongResponse: .horizontal, randomShots: false)
  ),
  .marvin: CharacterDef(
    key: .marvin,
    name: "MARVIN",
    blurb: "HARD",
    stars: 3,
    levels: [
      LevelDef(theme: .hills, music: 1),
      LevelDef(theme: .forest, music: 2),
      LevelDef(theme: .jungle, boss: true, music: 3),
    ],
    body: CGSize(width: 14, height: 46),
    muzzle: [
      .acorn: Muzzle(up: 28, forward: 23),
      .slingshot: Muzzle(up: 33, forward: 23),
      .blaster: Muzzle(up: 30, forward: 30),
    ],
    platforms: .full,
    bots: BotRules(height: .any, orbitRadius: 40, orbitDegPerSec: 48, wrongResponse: .aimed, randomShots: true)
  ),
]
