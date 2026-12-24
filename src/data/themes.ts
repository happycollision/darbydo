import type { ThemeDef, ThemeKey } from '../types'
import themesJson from './themes.json'

/** Written by tools/art/env.py together with the images in public/assets/env/. */
export const THEMES = themesJson as Record<ThemeKey, ThemeDef>

/** Texture keys for a theme's images. BootScene loads them under these names. */
export const themeTex = (theme: ThemeKey) => ({
  ground: `env-${theme}-ground`,
  platform: `env-${theme}-platform`, // spritesheet: frames 0 left cap, 1 middle, 2 right cap
  decor: `env-${theme}-decor`, // atlas
  layer: (index: number) => `env-${theme}-bg${index}`,
})
