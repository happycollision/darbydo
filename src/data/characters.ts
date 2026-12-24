import type { CharacterDef, CharacterKey } from '../types'

/** Title screen order: easiest first. */
export const CHARACTER_ORDER: CharacterKey[] = ['trilby', 'darby', 'marvin']

export const CHARACTERS: Record<CharacterKey, CharacterDef> = {
  trilby: {
    key: 'trilby',
    name: 'TRILBY',
    blurb: 'NO JUMPING',
    stars: 1,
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
    levels: [
      { theme: 'hills', music: 1 },
      { theme: 'forest', music: 2 },
      { theme: 'jungle', boss: true, music: 3 },
    ],
    platforms: 'full',
    bots: { height: 'any', orbitRadius: 40, orbitDegPerSec: 48, wrongResponse: 'aimed', randomShots: true },
  },
}
