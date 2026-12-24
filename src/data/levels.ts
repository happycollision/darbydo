import type { CharacterDef, PlatformDef, ThemeKey } from '../types'

// Ground surface is row 12. A jump clears 3 rows, so every platform is at most
// 3 rows above the ground or above a platform it overlaps or nearly touches.
const FEW: Record<ThemeKey, PlatformDef[]> = {
  hills: [
    { x: 11, y: 9, w: 5 },
    { x: 27, y: 9, w: 6 },
  ],
  forest: [
    { x: 15, y: 9, w: 6 },
    { x: 33, y: 9, w: 4 },
  ],
  jungle: [
    { x: 13, y: 9, w: 5 },
    { x: 30, y: 9, w: 5 },
  ],
}

const FULL: Record<ThemeKey, PlatformDef[]> = {
  hills: [
    { x: 8, y: 9, w: 6 },
    { x: 13, y: 6, w: 5 },
    { x: 19, y: 5, w: 4 },
    { x: 28, y: 9, w: 5 },
    { x: 33, y: 6, w: 6 },
    { x: 45, y: 9, w: 6 },
    { x: 50, y: 6, w: 4 },
    { x: 55, y: 5, w: 5 },
    { x: 64, y: 9, w: 5 },
  ],
  forest: [
    { x: 10, y: 9, w: 4 },
    { x: 15, y: 7, w: 4 },
    { x: 20, y: 9, w: 5 },
    { x: 31, y: 9, w: 7 },
    { x: 34, y: 6, w: 4 },
    { x: 38, y: 5, w: 5 },
    { x: 52, y: 9, w: 5 },
    { x: 57, y: 7, w: 4 },
    { x: 61, y: 5, w: 6 },
  ],
  jungle: [
    { x: 14, y: 9, w: 6 },
    { x: 24, y: 9, w: 5 },
    { x: 27, y: 6, w: 6 },
    { x: 40, y: 9, w: 6 },
    { x: 52, y: 9, w: 5 },
    { x: 55, y: 6, w: 4 },
  ],
}

export function platformLayout(kind: CharacterDef['platforms'], theme: ThemeKey): PlatformDef[] {
  if (kind === 'few') return FEW[theme]
  if (kind === 'full') return FULL[theme]
  return []
}
