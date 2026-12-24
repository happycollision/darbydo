// Shared constants. This file mirrors src/config.ts of the web game, name for name;
// change a number in both places. All distances are in game pixels and all
// durations are in milliseconds, as in the web game.

import CoreGraphics

let TILE: CGFloat = 16
let WORLD_ROWS: CGFloat = 15
let WORLD_H: CGFloat = TILE * WORLD_ROWS // 240
let WORLD_W: CGFloat = TILE * 80 // 1280
/// Walkable ground surface. The ground fills GROUND_Y..WORLD_H.
let GROUND_Y: CGFloat = TILE * 12 // 192

/// View size limits used by the pixel-perfect scaler in GameViewController.
enum VIEW {
  static let minH: CGFloat = 208
  static let maxH: CGFloat = WORLD_H
  static let minW: CGFloat = 256
  static let maxW: CGFloat = 512
}

enum PHYS {
  static let gravity: CGFloat = 900
  static let runSpeed: CGFloat = 90
  static let jumpVelocity: CGFloat = -330 // about 60 px, 3.75 tiles
  static let jumpCutFactor: CGFloat = 0.4 // velocity kept when the jump button is released early
  static let maxFall: CGFloat = 420
  static let coyoteMs: Double = 80
  static let jumpBufferMs: Double = 100
}

enum COMBAT {
  static let maxPlayerBullets = 3
  static let bulletSpeed: CGFloat = 220 // acorns, single and slingshot
  static let laserSpeed: CGFloat = 400 // blaster bolts, about 1.8x an acorn
  static let laserRepeatMs: Double = 160 // blaster auto-fire while shoot is held
  static let enemyBulletSpeed: CGFloat = 110 // wrong-letter retaliation
  static let enemyRandomBulletSpeed: CGFloat = 60 // Marvin mode random shots
  static let randomShotWarnMs: Double = 500
  static let randomShotCooldownMs: Double = 8000
  static let iframesMs: Double = 1000
  static let startHealth = 3
  static let maxHealth = 10
  static let weaponMs: Double = 15000 // how long a slingshot or blaster pickup lasts
  static let slingshotAngles: [CGFloat] = [-20, -10, 0, 10, 20] // slingshot fan, degrees
  static let bossHp = 21
}

/// Spritesheet cell sizes. Every sheet is a single row of equal cells.
enum CELL {
  static let hero = CGSize(width: 64, height: 64)
  static let letterbot = CGSize(width: 64, height: 64)
  static let gorilla = CGSize(width: 128, height: 128)
  static let pickups = CGSize(width: 32, height: 32)
  static let weapons = CGSize(width: 32, height: 32)
  static let door = CGSize(width: 96, height: 96)
  static let poof = CGSize(width: 40, height: 41)
  static let boom = CGSize(width: 128, height: 80)
}

/// Frames of `<hero>.png`.
enum HERO_FRAME {
  static let idle = 0
  static let run = [1, 2, 3, 4]
  static let jump = 5
  static let shoot = 6
  static let hurt = 7
  static let cry = 8
  static let win = 9
}

/// Frames of the armed hero sheets `<hero>-slingshot.png` and `<hero>-blaster.png` (7 cells).
enum ARMED_FRAME {
  static let idle = 0
  static let run = [1, 2, 3, 2]
  static let jump = 4
  static let shoot = 5
  static let hurt = 6
}

enum BOT_FRAME {
  static let hoverA = 0
  static let hoverB = 1
  static let warn = 2
  static let angry = 3
}

enum BOSS_FRAME {
  static let idle = 0
  static let walkA = 1
  static let walkB = 2
  static let jump = 3
  static let windup = 4
  static let swat = 5
  static let hurt = 6
  static let defeated = 7
}

/// Sheet and image keys understood by `Assets`.
enum TEX {
  static let ui = "ui" // atlas, see tools/art/handmade.py
  static let letterbot = "letterbot"
  static let gorilla = "gorilla"
  static let pickups = "pickups"
  static let weapons = "weapons"
  static let door = "door"
  static let poof = "poof"
  static let boom = "boom"
  static let logo = "logo"
}

/// zPosition of world nodes. The HUD sits above all of them at `DEPTH.hud`.
enum DEPTH {
  static let bg: CGFloat = -100 // parallax layers: DEPTH.bg + index
  static let decorBack: CGFloat = -10
  static let ground: CGFloat = 0
  static let platform: CGFloat = 1
  static let door: CGFloat = 5
  static let pickup: CGFloat = 10
  static let bot: CGFloat = 20
  static let boss: CGFloat = 25
  static let player: CGFloat = 30
  static let bullet: CGFloat = 40
  static let fx: CGFloat = 50
  static let hud: CGFloat = 1000
}
