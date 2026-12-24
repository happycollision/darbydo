import type { CharacterDef, CharacterKey } from '../types'

/** Title screen order: easiest first. */
export const CHARACTER_ORDER: CharacterKey[] = ['trilby', 'darby', 'marvin']

export const CHARACTERS: Record<CharacterKey, CharacterDef> = {
  trilby: {
    key: 'trilby',
    name: 'TRILBY',
    blurb: 'NO JUMPING',
    stars: 1,
    hero: {
      body: { w: 14, h: 34 },
      muzzle: {
        // Fingertip, fork centre and barrel tip, measured on the throw and fire frames.
        acorn: { up: 22, forward: 17 },
        slingshot: { up: 26, forward: 18 },
        blaster: { up: 23, forward: 24 },
      },
    },
    levels: [
      { theme: 'hills', music: 1 },
      { theme: 'forest', music: 2 },
    ],
    platforms: 'none',
    bots: { height: 'ground', orbitRadius: 0, orbitDegPerSec: 0, wrongResponse: 'shake', randomShots: false },
  },
  darby: {
    key: 'darby',
    name: 'DARBY',
    blurb: 'EASY',
    stars: 2,
    hero: {
      body: { w: 14, h: 38 },
      muzzle: {
        // Fingertip, fork centre and barrel tip, measured on the throw and fire frames.
        acorn: { up: 23, forward: 20 },
        slingshot: { up: 27, forward: 17 },
        blaster: { up: 24, forward: 24 },
      },
    },
    levels: [
      { theme: 'hills', music: 1 },
      { theme: 'forest', music: 2 },
    ],
    platforms: 'few',
    bots: { height: 'low', orbitRadius: 20, orbitDegPerSec: 30, wrongResponse: 'horizontal', randomShots: false },
  },
  marvin: {
    key: 'marvin',
    name: 'MARVIN',
    blurb: 'HARD',
    stars: 3,
    hero: {
      body: { w: 14, h: 40 },
      muzzle: {
        // Fingertip, fork centre and barrel tip, measured on the throw and fire frames.
        acorn: { up: 27, forward: 19 },
        slingshot: { up: 31, forward: 21 },
        blaster: { up: 26, forward: 26 },
      },
    },
    levels: [
      { theme: 'hills', music: 1 },
      { theme: 'forest', music: 2 },
      { theme: 'jungle', boss: true, music: 3 },
    ],
    platforms: 'full',
    bots: { height: 'any', orbitRadius: 40, orbitDegPerSec: 48, wrongResponse: 'aimed', randomShots: true },
  },
}
