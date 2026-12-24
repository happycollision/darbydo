import Phaser from 'phaser'
import { CELL, DEPTH, GROUND_Y, TEX, TILE, WORLD_H, WORLD_W } from '../config'
import { THEMES, themeTex } from '../data/themes'
import type { PlatformDef, ThemeKey } from '../types'

/** Thickness of a platform's one-way collision strip. */
const PLATFORM_BODY_H = 6
/** Left of the touch buttons that cover the bottom-right corner when the camera reaches the world's end. */
const GATE_X = WORLD_W - 152
/** Decor is kept away from the gate and the hero's start. */
const DECOR_MIN_X = 20
const DECOR_MAX_X = GATE_X - CELL.door.w / 2 - 12

/** The flat world: ground strip, one-way platforms, decor props and the exit gate. */
export class Level {
  readonly ground: Phaser.GameObjects.Zone
  readonly platforms: Phaser.GameObjects.Zone[] = []
  readonly gate: Phaser.GameObjects.Sprite
  readonly gateRect: Phaser.Geom.Rectangle
  /** Walkable surface y of each platform, in world pixels, with its x span. */
  readonly surfaces: { left: number; right: number; y: number }[] = []

  constructor(
    private scene: Phaser.Scene,
    theme: ThemeKey,
    layout: PlatformDef[],
    /** False on a character's last level, which ends with the win screen instead of a gate. */
    hasGate: boolean,
  ) {
    const def = THEMES[theme]
    const tex = themeTex(theme)
    scene.add
      .tileSprite(0, GROUND_Y - def.ground.overhang, WORLD_W, def.ground.h, tex.ground)
      .setOrigin(0)
      .setDepth(DEPTH.ground)
    this.ground = scene.add.zone(0, GROUND_Y, WORLD_W, WORLD_H - GROUND_Y).setOrigin(0)
    scene.physics.add.existing(this.ground, true)

    for (const p of layout) this.addPlatform(p, tex.platform, def.platform.pieceW, def.platform.surfaceY)
    this.scatterDecor(theme, tex.decor, def.decor)

    this.gate = scene.add.sprite(GATE_X, GROUND_Y, TEX.door, 0).setOrigin(0.5, 1).setDepth(DEPTH.door).setVisible(hasGate)
    this.gateRect = new Phaser.Geom.Rectangle(GATE_X - 12, GROUND_Y - 56, 24, 56)
  }

  get solids(): Phaser.GameObjects.GameObject[] {
    return [this.ground, ...this.platforms]
  }

  openGate() {
    this.gate.setFrame(1)
  }

  private addPlatform(p: PlatformDef, key: string, pieceW: number, surfaceY: number) {
    const left = p.x * TILE
    const width = p.w * TILE
    const surface = p.y * TILE
    const top = surface - surfaceY
    const add = this.scene.add
    add.image(left, top, key, 0).setOrigin(0).setDepth(DEPTH.platform)
    const midW = width - pieceW * 2
    if (midW > 0) add.tileSprite(left + pieceW, top, midW, 0, key, 1).setOrigin(0).setDepth(DEPTH.platform)
    add.image(left + width - pieceW, top, key, 2).setOrigin(0).setDepth(DEPTH.platform)

    const zone = add.zone(left, surface, width, PLATFORM_BODY_H).setOrigin(0)
    this.scene.physics.add.existing(zone, true)
    const body = zone.body as Phaser.Physics.Arcade.StaticBody
    body.checkCollision.down = false
    body.checkCollision.left = false
    body.checkCollision.right = false
    this.platforms.push(zone)
    this.surfaces.push({ left, right: left + width, y: surface })
  }

  private scatterDecor(theme: ThemeKey, key: string, decor: { big: string[]; small: string[] }) {
    const rnd = new Phaser.Math.RandomDataGenerator([theme])
    const place = (frames: string[], step: number, chance: number, depthOffset: number) => {
      if (frames.length === 0) return
      for (let x = DECOR_MIN_X + rnd.between(0, step); x < DECOR_MAX_X; x += step + rnd.between(-step / 3, step / 3)) {
        if (rnd.frac() > chance) continue
        const img = this.scene.add.image(Math.round(x), GROUND_Y, key, rnd.pick(frames)).setOrigin(0.5, 1)
        if (img.x + img.width / 2 > DECOR_MAX_X) {
          img.destroy()
          continue
        }
        img.setFlipX(rnd.frac() < 0.5).setDepth(DEPTH.decorBack + depthOffset)
      }
    }
    place(decor.big, 190, 0.7, 0)
    place(decor.small, 70, 0.75, 1)
  }
}
