// Shared constants: the single home for sizes, physics numbers, depths, and keys.
// All distances are in game pixels at the internal (SNES-like) resolution.

export const TILE = 16
export const WORLD_ROWS = 15
export const WORLD_H = TILE * WORLD_ROWS // 240
export const WORLD_W = TILE * 80 // 1280
/** Walkable ground surface. The ground fills GROUND_Y..WORLD_H. */
export const GROUND_Y = TILE * 12 // 192

/** View size limits used by the pixel-perfect scaler in main.ts. */
export const VIEW = { minH: 208, maxH: WORLD_H, minW: 256, maxW: 512 }

export const PHYS = {
  gravity: 900,
  runSpeed: 90,
  jumpVelocity: -330, // about 60 px, 3.75 tiles
  jumpCutFactor: 0.4, // velocity kept when the jump button is released early
  maxFall: 420,
  coyoteMs: 80,
  jumpBufferMs: 100,
}

export const COMBAT = {
  maxPlayerBullets: 3,
  bulletSpeed: 220, // acorns, single and slingshot
  laserSpeed: 400, // blaster bolts, about 1.8x an acorn
  laserRepeatMs: 160, // blaster auto-fire while shoot is held
  enemyBulletSpeed: 110, // wrong-letter retaliation
  enemyRandomBulletSpeed: 60, // Marvin mode random shots
  randomShotWarnMs: 500,
  randomShotCooldownMs: 8000,
  iframesMs: 1000,
  startHealth: 3,
  maxHealth: 10,
  weaponMs: 15000, // how long a slingshot or blaster pickup lasts
  slingshotAngles: [-20, -10, 0, 10, 20], // slingshot fan
  bossHp: 21,
}

/** Spritesheet cell sizes. Every sheet is a single row of equal cells. */
export const CELL = {
  hero: { w: 64, h: 64 }, // <hero>.png: 0 idle, 1-4 run, 5 jump, 6 throw, 7 hurt, 8 cry, 9 win; <hero>-<weapon>.png: see ARMED_FRAME; faces right; feet on the bottom row
  letterbot: { w: 64, h: 64 }, // 0 hover a, 1 hover b, 2 warn (charging), 3 angry
  gorilla: { w: 128, h: 128 }, // 0 idle, 1 walk a, 2 walk b, 3 jump, 4 windup, 5 swat, 6 hurt, 7 defeated; faces right
  pickups: { w: 32, h: 32 }, // 0 heart (+1), 1 big heart (+2)
  weapons: { w: 32, h: 32 }, // 0 slingshot pickup, 1 blaster pickup
  door: { w: 96, h: 96 }, // 0 closed, 1 open; base on the bottom row
  poof: { w: 40, h: 41 }, // enemy pop, 6 frames
  boom: { w: 128, h: 80 }, // boss explosion, 10 frames
}

export const HERO_FRAME = { idle: 0, run: [1, 2, 3, 4], jump: 5, shoot: 6, hurt: 7, cry: 8, win: 9 } as const
/** Frames of the armed hero sheets `<hero>-slingshot.png` and `<hero>-blaster.png` (7 cells). */
export const ARMED_FRAME = { idle: 0, run: [1, 2, 3, 2], jump: 4, shoot: 5, hurt: 6 } as const
export const BOT_FRAME = { hoverA: 0, hoverB: 1, warn: 2, angry: 3 } as const
export const BOSS_FRAME = { idle: 0, walkA: 1, walkB: 2, jump: 3, windup: 4, swat: 5, hurt: 6, defeated: 7 } as const

/** Texture keys. BootScene loads every one of these. */
export const TEX = {
  ui: 'ui', // atlas: acorns, lasers, enemy bullets, sparks, hearts, slots, weapon icons, buttons (see tools/art/handmade.py)
  letterbot: 'letterbot',
  gorilla: 'gorilla',
  pickups: 'pickups',
  weapons: 'weapons',
  door: 'door',
  poof: 'poof',
  boom: 'boom',
  logo: 'logo',
  font8: 'font8', // 8x8 cells, white
  font8o: 'font8o', // 10x10 cells, white with dark outline
  font16o: 'font16o', // 18x18 cells, 2x glyphs, outline, shaded
} as const

/** Bitmap font keys registered by BootScene via RetroFont. */
export const FONT = { small: 'font8', smallOutline: 'font8o', big: 'font16o' } as const

export const SCENE = { boot: 'Boot', title: 'Title', game: 'Game', hud: 'Hud' } as const

export const DEPTH = {
  bg: -100, // parallax layers: DEPTH.bg + index
  decorBack: -10,
  ground: 0,
  platform: 1,
  door: 5,
  pickup: 10,
  bot: 20,
  boss: 25,
  player: 30,
  bullet: 40,
  fx: 50,
}

/** Events on `game.events`. HUD buttons send commands; GameScene sends one-shot effects. */
export const EV = {
  cmdPause: 'cmd:pause', // toggle
  cmdReset: 'cmd:reset', // restart the current level
  cmdExit: 'cmd:exit', // back to the title screen
  cmdRelocate: 'cmd:relocate', // move the remaining letter bots
  /** payload: FxLetter. A correct letter was hit; the HUD flies it to its slot. */
  fxLetter: 'fx:letter',
  /** No payload. A wrong letter was hit; the HUD nudges the wanted slot. */
  fxWrong: 'fx:wrong',
} as const
