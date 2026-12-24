import Phaser from 'phaser'
import { DEPTH, GROUND_Y, TEX } from '../config'

/** Off-screen margin before a bullet is recycled. */
const CULL_MARGIN = 16

export class Bullet extends Phaser.GameObjects.Sprite {
  vx = 0
  vy = 0
  /** Player bullets: only this one may trigger a wrong-letter retaliation. */
  retaliates = false
}

/** Fixed pool of bullets moved by hand (no physics bodies). */
export class Bullets {
  readonly items: Bullet[] = []
  alive = 0

  constructor(scene: Phaser.Scene, size: number) {
    for (let i = 0; i < size; i++) {
      const b = new Bullet(scene, 0, 0, TEX.ui, 'px')
      b.setDepth(DEPTH.bullet).setVisible(false).setActive(false)
      scene.add.existing(b)
      this.items.push(b)
    }
  }

  /** frameOrAnim: an atlas frame name, or an animation key when `anim` is true. */
  fire(x: number, y: number, vx: number, vy: number, frameOrAnim: string, anim = false): Bullet | null {
    const b = this.items.find((item) => !item.active)
    if (!b) return null
    b.vx = vx
    b.vy = vy
    b.retaliates = false
    b.setPosition(x, y).setFlipX(vx < 0).setActive(true).setVisible(true)
    if (anim) b.play(frameOrAnim)
    else b.stop().setFrame(frameOrAnim)
    this.alive++
    return b
  }

  kill(b: Bullet) {
    if (!b.active) return
    b.stop()
    b.setActive(false).setVisible(false)
    this.alive--
  }

  killAll() {
    for (const b of this.items) this.kill(b)
  }

  update(dt: number, cam: Phaser.Cameras.Scene2D.Camera) {
    const left = cam.scrollX - CULL_MARGIN
    const right = cam.scrollX + cam.width + CULL_MARGIN
    const top = cam.scrollY - CULL_MARGIN
    const bottom = Math.min(GROUND_Y, cam.scrollY + cam.height + CULL_MARGIN)
    for (const b of this.items) {
      if (!b.active) continue
      b.x += b.vx * dt
      b.y += b.vy * dt
      if (b.x < left || b.x > right || b.y < top || b.y > bottom) this.kill(b)
    }
  }
}
