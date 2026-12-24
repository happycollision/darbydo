import Phaser from 'phaser'
import { DEPTH, TEX } from '../config'

const POOL_SIZE = 32

/** Pooled one-shot effect sprites (sparks, poofs, explosions, sparkles). */
export class Fx {
  private pool: Phaser.GameObjects.Sprite[] = []
  private next = 0

  constructor(scene: Phaser.Scene) {
    for (let i = 0; i < POOL_SIZE; i++) {
      const s = scene.add.sprite(0, 0, TEX.ui, 'px').setDepth(DEPTH.fx).setVisible(false).setActive(false)
      s.on(Phaser.Animations.Events.ANIMATION_COMPLETE, () => s.setVisible(false).setActive(false))
      this.pool.push(s)
    }
  }

  play(anim: string, x: number, y: number, flipX = false): Phaser.GameObjects.Sprite {
    let i = 0
    while (i < POOL_SIZE - 1 && this.pool[(this.next + i) % POOL_SIZE].active) i++
    const s = this.pool[(this.next + i) % POOL_SIZE]
    this.next = (this.next + i + 1) % POOL_SIZE
    s.setPosition(Math.round(x), Math.round(y)).setFlipX(flipX).setVisible(true).setActive(true)
    s.play(anim)
    return s
  }
}
