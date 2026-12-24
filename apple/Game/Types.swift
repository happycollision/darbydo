// Shared types. Mirrors src/types.ts of the web game.

import CoreGraphics

enum CharacterKey: String, CaseIterable {
  case trilby, darby, marvin
}

enum ThemeKey: String, CaseIterable {
  case hills, forest, jungle
}

/// What the hero throws or fires. `acorn` is always available; the others are timed pickups.
enum Weapon: String, CaseIterable {
  case acorn, slingshot, blaster
}

/// What a letter bot does when it is hit out of order.
enum WrongResponse {
  case shake, horizontal, aimed
}

enum PlatformKind {
  case none, few, full
}

/// Where bots may float: `ground` = standing shot height, `low` = reachable with a jump, `any` = up to the top platforms.
enum BotHeight {
  case ground, low, any
}

struct LevelDef {
  let theme: ThemeKey
  var boss = false
  /// Music track 1 to 3.
  let music: Int
}

/// Where a shot appears: px above the feet and px in front of the body centre.
struct Muzzle {
  let up: CGFloat
  let forward: CGFloat
}

struct BotRules {
  let height: BotHeight
  let orbitRadius: CGFloat // 0 = stationary
  let orbitDegPerSec: CGFloat
  let wrongResponse: WrongResponse
  /// Bots on screen charge up (orange warning) and fire slow aimed shots at random.
  let randomShots: Bool
}

struct CharacterDef {
  let key: CharacterKey
  /// Display name; its letters are the word to spell.
  let name: String
  let blurb: String
  /// 1 (easiest) to 3, shown as stars on the title screen.
  let stars: Int
  /// Levels in order. A level with `boss` has no letters.
  let levels: [LevelDef]
  /// Collision box, centred on the sprite cell with its bottom on the feet.
  let body: CGSize
  let muzzle: [Weapon: Muzzle]
  let platforms: PlatformKind
  let bots: BotRules
}

/// One entry of themes.json, written by tools/art/env.py.
struct ThemeDef: Decodable {
  struct Ground: Decodable {
    let w: CGFloat
    let h: CGFloat
    /// The walkable surface is `overhang` px below the image top.
    let overhang: CGFloat
  }
  /// platform.png holds left cap, repeating middle, right cap, each `pieceW` wide.
  struct Platform: Decodable {
    let pieceW: CGFloat
    let h: CGFloat
    let surfaceY: CGFloat
  }
  /// A parallax layer image, 240 px tall, repeating every `w` px.
  struct Layer: Decodable {
    let file: String
    let w: CGFloat
    let factor: CGFloat
  }
  struct Decor: Decodable {
    let big: [String]
    let small: [String]
  }
  let ground: Ground
  let platform: Platform
  /// Far to near.
  let layers: [Layer]
  let decor: Decor
  let skyColor: String
}

/// Tile coordinates: `x` = left column, `y` = row of the walkable surface, `w` = width in tiles.
struct PlatformDef {
  let x: Int
  let y: Int
  let w: Int
}

/// What a GameScene starts with.
struct GameStart {
  var character: CharacterKey
  /// 0-based index into the character's levels.
  var level = 0
  /// Hearts carried over from the previous level.
  var health = COMBAT.startHealth
}

enum GamePhase {
  case playing, levelComplete, won, dead
}

struct BossBar {
  var hp: Int
  var max: Int
  /// Turns true when the boss first comes on screen.
  var visible: Bool
}

/// Live state the HUD draws. GameScene owns one object and mutates it in place;
/// the HUD reads it every frame and never writes it.
final class HudState {
  let character: CharacterKey
  let letters: [String]
  /// Letters before this index are spelled.
  var nextIndex = 0
  var health: Int
  var weapon: Weapon = .acorn
  /// Milliseconds left on the held weapon; 0 when the weapon is `acorn`.
  var weaponMsLeft: Double = 0
  /// Nil on letter levels.
  var boss: BossBar?
  var phase: GamePhase = .playing
  var paused = false
  let level: Int
  let levelCount: Int

  init(character: CharacterKey, letters: [String], health: Int, boss: BossBar?, level: Int, levelCount: Int) {
    self.character = character
    self.letters = letters
    self.health = health
    self.boss = boss
    self.level = level
    self.levelCount = levelCount
  }
}

/// A correct letter was hit; the HUD flies it to its slot. `x`/`y` are screen pixels (y down).
struct FxLetter {
  let index: Int
  let letter: String
  let x: CGFloat
  let y: CGFloat
}

/// What the HUD's buttons and pause menu ask GameScene to do.
enum HudCommand {
  case pause // toggle
  case reset // restart the current level with 3 hearts
  case exit // back to the title screen
  case relocate // move the remaining letter bots
}
