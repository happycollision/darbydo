export type CharacterKey = 'trilby' | 'darby' | 'marvin'
export type ThemeKey = 'hills' | 'forest' | 'jungle'

/** What the hero throws or fires. `acorn` is always available; the others are timed pickups. */
export type Weapon = 'acorn' | 'slingshot' | 'blaster'

/** What a letter bot does when it is hit out of order. */
export type WrongResponse = 'shake' | 'horizontal' | 'aimed'

export interface CharacterDef {
  key: CharacterKey
  /** Display name; its letters are the word to spell. */
  name: string
  blurb: string
  /** 1 (easiest) to 3, shown as stars on the title screen. */
  stars: 1 | 2 | 3
  /** Themes of the levels, in order. A level with `boss: true` has no letters. */
  levels: { theme: ThemeKey; boss?: boolean; music: 1 | 2 | 3 }[]
  hero: {
    /** Collision box, centred on the sprite cell with its bottom on the feet. */
    body: { w: number; h: number }
    /** Where a shot appears for each weapon: px above the feet and px in front of the body centre (for `acorn`, the fingertip of the throwing hand). Measured from the art. */
    muzzle: Record<Weapon, { up: number; forward: number }>
  }
  /** Which platform layout the levels use. */
  platforms: 'none' | 'few' | 'full'
  bots: {
    /** Where bots may float: 'ground' = at standing shot height, 'low' = reachable with a jump, 'any' = anywhere up to the top platforms. */
    height: 'ground' | 'low' | 'any'
    orbitRadius: number // 0 = stationary
    orbitDegPerSec: number
    wrongResponse: WrongResponse
    /** Bots on screen charge up (orange warning) and fire slow aimed shots at random. */
    randomShots: boolean
  }
}

export interface ThemeDef {
  /** Repeating ground strip. The walkable surface is `overhang` px below the image top. */
  ground: { w: number; h: number; overhang: number }
  /** platform.png holds left cap, repeating middle, right cap, each `pieceW` wide. */
  platform: { pieceW: number; h: number; surfaceY: number }
  /** Parallax layers, far to near. Each image is 240 px tall and repeats every `w` px. */
  layers: { file: string; w: number; factor: number }[]
  /** Frame names in the theme's decor atlas. */
  decor: { big: string[]; small: string[] }
  skyColor: string
}

/** Tile coordinates: `x` = left column, `y` = row of the walkable surface, `w` = width in tiles. */
export interface PlatformDef {
  x: number
  y: number
  w: number
}

/** Data passed to GameScene when it starts. */
export interface GameStart {
  character: CharacterKey
  /** 0-based index into the character's levels. Default 0. */
  level?: number
  /** Hearts carried over from the previous level. Default COMBAT.startHealth. */
  health?: number
}

/**
 * Live state the HUD draws. GameScene owns one object, mutates it in place,
 * and hands it to HudScene; the HUD reads it every frame and never writes it.
 */
export interface HudState {
  character: CharacterKey
  letters: string[]
  /** Letters before this index are spelled. */
  nextIndex: number
  health: number
  /** The weapon the hero holds. */
  weapon: Weapon
  /** Milliseconds left on the held weapon; 0 when the weapon is `acorn`. */
  weaponMsLeft: number
  /** Null on letter levels. `visible` turns true when the boss first comes on screen. */
  boss: { hp: number; max: number; visible: boolean } | null
  phase: 'playing' | 'levelComplete' | 'won' | 'dead'
  paused: boolean
  level: number
  levelCount: number
}

/** Payload of EV.fxLetter. x/y are in screen (canvas) pixels. */
export interface FxLetter {
  index: number
  letter: string
  x: number
  y: number
}
