import Phaser from 'phaser'
import { DEPTH, TEX, WORLD_H } from '../config'
import { THEMES, themeTex } from '../data/themes'
import type { ThemeKey } from '../types'

const BIRD_COUNT = 3
const BIRD_FACTOR = 0.15
/** px/s leftward. Faster than the hero's run times BIRD_FACTOR, so a bird never drifts tail-first across the screen. */
const BIRD_SPEED = { min: 16, max: 24 }

interface Bird {
  sprite: Phaser.GameObjects.Sprite
  x: number
  speed: number
}

/** Camera-fixed TileSprite layers plus a few distant birds. */
export class Parallax {
  private layers: { sprite: Phaser.GameObjects.TileSprite; factor: number }[] = []
  private birds: Bird[] = []

  constructor(
    private scene: Phaser.Scene,
    theme: ThemeKey,
  ) {
    const def = THEMES[theme]
    const tex = themeTex(theme)
    scene.cameras.main.setBackgroundColor(def.skyColor)
    def.layers.forEach((layer, i) => {
      const sprite = scene.add
        .tileSprite(0, 0, 1, WORLD_H, tex.layer(i))
        .setOrigin(0)
        .setScrollFactor(0)
        .setDepth(DEPTH.bg + i * 2)
      this.layers.push({ sprite, factor: layer.factor })
    })
    for (let i = 0; i < BIRD_COUNT; i++) {
      const sprite = scene.add
        .sprite(0, 0, TEX.ui, 'bird_0')
        .setScrollFactor(0)
        .setDepth(DEPTH.bg + 1)
        .play({ key: 'bird', startFrame: i % 2 })
      this.birds.push({ sprite, x: Phaser.Math.Between(0, 600), speed: Phaser.Math.Between(BIRD_SPEED.min, BIRD_SPEED.max) })
    }
    this.resize()
  }

  resize() {
    const { width, height } = this.scene.scale
    for (const l of this.layers) l.sprite.setSize(width, WORLD_H).setPosition(0, height - WORLD_H)
    this.birds.forEach((b, i) => b.sprite.setY(Math.max(8, height - WORLD_H + 28 + i * 17)))
  }

  update(dt: number) {
    const cam = this.scene.cameras.main
    for (const l of this.layers) l.sprite.tilePositionX = Math.round(cam.scrollX * l.factor)
    const span = cam.width + 32
    for (const b of this.birds) {
      b.x -= b.speed * dt
      const sx = Phaser.Math.Wrap(b.x - cam.scrollX * BIRD_FACTOR, -16, span - 16)
      b.sprite.setX(Math.round(sx))
    }
  }
}
