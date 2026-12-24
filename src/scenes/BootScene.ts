import Phaser from 'phaser'
import { ARMED_FRAME, BOSS_FRAME, CELL, FONT, HERO_FRAME, SCENE, TEX } from '../config'
import { CHARACTERS } from '../data/characters'
import { THEMES, themeTex } from '../data/themes'
import type { CharacterKey, GameStart, ThemeKey, Weapon } from '../types'

const HEROES: CharacterKey[] = ['trilby', 'darby', 'marvin']
/** Weapons with their own hero sheet; `acorn` uses the base sheet. */
const ARMED: Exclude<Weapon, 'acorn'>[] = ['slingshot', 'blaster']
const FONT_CELLS: Record<string, number> = { [TEX.font8]: 8, [TEX.font8o]: 10, [TEX.font16o]: 18 }
const BAR_W = 96

/** Loads the ui atlas first (for the loading bar), then everything else; registers fonts and global animations. */
export class BootScene extends Phaser.Scene {
  constructor() {
    super(SCENE.boot)
  }

  preload() {
    this.load.atlas(TEX.ui, 'assets/sprites/ui.png', 'assets/sprites/ui.json')
  }

  create() {
    const { width, height } = this.scale
    const x = Math.round((width - BAR_W) / 2)
    const y = Math.round(height / 2)
    this.add.image(x - 1, y - 1, TEX.ui, 'px').setOrigin(0).setDisplaySize(BAR_W + 2, 6).setTint(0x5d5d6e)
    this.add.image(x, y, TEX.ui, 'px').setOrigin(0).setDisplaySize(BAR_W, 4).setTint(0x1a1c2c)
    const fill = this.add.image(x, y, TEX.ui, 'px').setOrigin(0).setDisplaySize(0, 4).setTint(0xffcd75)
    this.load.on(Phaser.Loader.Events.PROGRESS, (p: number) => fill.setDisplaySize(Math.round(BAR_W * p), 4))
    this.load.once(Phaser.Loader.Events.COMPLETE, () => this.finish())
    this.queueAssets()
    this.load.start()
  }

  private queueAssets() {
    const sheet = (key: string, file: string, cell: { w: number; h: number }) =>
      this.load.spritesheet(key, `assets/sprites/${file}`, { frameWidth: cell.w, frameHeight: cell.h })
    for (const hero of HEROES) {
      sheet(hero, `${hero}.png`, CELL.hero)
      for (const weapon of ARMED) sheet(`${hero}-${weapon}`, `${hero}-${weapon}.png`, CELL.hero)
    }
    sheet(TEX.letterbot, 'letterbot.png', CELL.letterbot)
    sheet(TEX.gorilla, 'gorilla.png', CELL.gorilla)
    sheet(TEX.pickups, 'pickups.png', CELL.pickups)
    sheet(TEX.weapons, 'weapons.png', CELL.weapons)
    sheet(TEX.door, 'door.png', CELL.door)
    sheet(TEX.poof, 'poof.png', CELL.poof)
    sheet(TEX.boom, 'boom.png', CELL.boom)
    this.load.image(TEX.logo, 'assets/sprites/logo.png')
    for (const key of [TEX.font8, TEX.font8o, TEX.font16o]) this.load.image(key, `assets/fonts/${key}.png`)
    for (const theme of Object.keys(THEMES) as ThemeKey[]) {
      const def = THEMES[theme]
      const tex = themeTex(theme)
      const dir = `assets/env/${theme}`
      this.load.image(tex.ground, `${dir}/ground.png`)
      this.load.spritesheet(tex.platform, `${dir}/platform.png`, { frameWidth: def.platform.pieceW, frameHeight: def.platform.h })
      this.load.atlas(tex.decor, `${dir}/decor.png`, `${dir}/decor.json`)
      def.layers.forEach((layer, i) => this.load.image(tex.layer(i), `${dir}/${layer.file}`))
    }
  }

  private finish() {
    this.registerFonts()
    this.createAnimations()
    const start = devStart()
    if (start) this.scene.start(SCENE.game, start)
    else this.scene.start(SCENE.title)
  }

  private registerFonts() {
    for (const key of [FONT.small, FONT.smallOutline, FONT.big]) {
      const cell = FONT_CELLS[key]
      const entry = Phaser.GameObjects.RetroFont.Parse(this, {
        image: key,
        width: cell,
        height: cell,
        chars: Phaser.GameObjects.RetroFont.TEXT_SET1,
        charsPerRow: 16,
        'spacing.x': 0,
        'spacing.y': 0,
        'offset.x': 0,
        'offset.y': 0,
        lineSpacing: 0,
      })
      this.cache.bitmapFont.add(key, entry)
    }
  }

  private createAnimations() {
    const a = this.anims
    const frames = (key: string, list: readonly number[]) => a.generateFrameNumbers(key, { frames: [...list] })
    const still = (key: string, texture: string, frame: number) => a.create({ key, frames: frames(texture, [frame]) })
    for (const hero of HEROES) {
      still(`${hero}-idle`, hero, HERO_FRAME.idle)
      a.create({ key: `${hero}-run`, frames: frames(hero, HERO_FRAME.run), frameRate: 10, repeat: -1 })
      still(`${hero}-jump`, hero, HERO_FRAME.jump)
      still(`${hero}-shoot`, hero, HERO_FRAME.shoot)
      still(`${hero}-hurt`, hero, HERO_FRAME.hurt)
      still(`${hero}-cry`, hero, HERO_FRAME.cry)
      still(`${hero}-win`, hero, HERO_FRAME.win)
      for (const weapon of ARMED) {
        const tex = `${hero}-${weapon}`
        still(`${tex}-idle`, tex, ARMED_FRAME.idle)
        a.create({ key: `${tex}-run`, frames: frames(tex, ARMED_FRAME.run), frameRate: 10, repeat: -1 })
        still(`${tex}-jump`, tex, ARMED_FRAME.jump)
        still(`${tex}-shoot`, tex, ARMED_FRAME.shoot)
        still(`${tex}-hurt`, tex, ARMED_FRAME.hurt)
      }
    }
    a.create({ key: 'bot-hover', frames: frames(TEX.letterbot, [0, 1]), frameRate: 4, repeat: -1 })
    a.create({ key: 'boss-walk', frames: frames(TEX.gorilla, [BOSS_FRAME.walkA, BOSS_FRAME.walkB]), frameRate: 5, repeat: -1 })
    a.create({ key: 'poof', frames: a.generateFrameNumbers(TEX.poof), frameRate: 20 })
    a.create({ key: 'boom', frames: a.generateFrameNumbers(TEX.boom), frameRate: 18 })
    const ui = (key: string, prefix: string, end: number, frameRate: number, repeat = 0) =>
      a.create({ key, frames: a.generateFrameNames(TEX.ui, { prefix, start: 0, end }), frameRate, repeat })
    ui('spark', 'spark_', 2, 20)
    ui('star', 'star_', 3, 12)
    ui('star-loop', 'star_', 3, 10, -1)
    ui('muzzle', 'muzzle_', 1, 24)
    ui('acorn', 'acorn_', 3, 14, -1)
    ui('bullet-enemy', 'bullet_enemy_', 1, 10, -1)
    ui('bird', 'bird_', 1, 4, -1)
  }
}

function devStart(): GameStart | null {
  const params = new URLSearchParams(window.location.search)
  const play = params.get('play')
  if (play !== 'trilby' && play !== 'darby' && play !== 'marvin') return null
  const max = CHARACTERS[play].levels.length - 1
  const level = Phaser.Math.Clamp(Number(params.get('level') ?? 0) || 0, 0, max)
  return { character: play, level }
}
