import Phaser from 'phaser'
import { BOSS_FRAME, CELL, COMBAT, DEPTH, GROUND_Y, TEX, WORLD_W } from '../config'
import { sfx } from '../audio/Sfx'
import type { Fx } from '../systems/Fx'

/** Physics body inside the 128x128 cell, feet on the bottom row. Tune with the art. */
const BODY = { w: 60, h: 78 }
const WALK_SPEED = 42
const JUMP_VELOCITY = -300
const JUMPS_PER_SEC = 0.35
const SWAT_RANGE = 64
const WINDUP_MS = 300
const SWAT_MS = 260
const SWAT_COOLDOWN_MS = 1100
const HURT_FLASH_MS = 90
/** Swat hit box in front of the body: from the body edge forward, from the feet up. */
const SWAT_BOX = { reach: 50, h: 64 }
const BOOMS = 9
const BOOM_EVERY_MS = 160

type BossState = 'waiting' | 'chase' | 'windup' | 'swat' | 'defeated'

/** The gorilla: waits off-screen, chases, jumps now and then, winds up and swats when close. */
export class Boss extends Phaser.Physics.Arcade.Sprite {
  declare body: Phaser.Physics.Arcade.Body
  hp = COMBAT.bossHp
  revealed = false
  bossState: BossState = 'waiting'
  private stateUntil = 0
  private cooldownUntil = 0
  private flashUntil = 0
  private facing: 1 | -1 = -1
  readonly swatRect = new Phaser.Geom.Rectangle()

  constructor(
    scene: Phaser.Scene,
    private fx: Fx,
  ) {
    super(scene, WORLD_W - 90, GROUND_Y - CELL.gorilla.h / 2, TEX.gorilla, BOSS_FRAME.idle)
    scene.add.existing(this)
    scene.physics.add.existing(this)
    this.setDepth(DEPTH.boss).setFlipX(true)
    this.body.setSize(BODY.w, BODY.h).setOffset((CELL.gorilla.w - BODY.w) / 2, CELL.gorilla.h - BODY.h)
    this.setCollideWorldBounds(true)
  }

  get swatting(): boolean {
    return this.bossState === 'swat'
  }

  get alive(): boolean {
    return this.bossState !== 'defeated'
  }

  contains(px: number, py: number): boolean {
    const b = this.body
    return px >= b.left && px <= b.right && py >= b.top && py <= b.bottom
  }

  update(now: number, dt: number, cam: Phaser.Cameras.Scene2D.Camera, playerX: number) {
    if (!this.alive) return
    if (!this.revealed && this.body.left < cam.scrollX + cam.width) this.revealed = true
    if (!this.revealed) return
    const grounded = this.body.blocked.down
    const dx = playerX - this.body.center.x

    if (this.bossState === 'windup' && now >= this.stateUntil) this.startSwat(now)
    else if (this.bossState === 'swat' && now >= this.stateUntil) {
      this.bossState = 'chase'
      this.cooldownUntil = now + SWAT_COOLDOWN_MS
    }

    if (this.bossState === 'waiting' || this.bossState === 'chase') {
      this.bossState = 'chase'
      if (grounded) this.face(dx < 0 ? -1 : 1)
      const close = Math.abs(dx) < SWAT_RANGE
      if (close && grounded && now >= this.cooldownUntil) {
        this.bossState = 'windup'
        this.stateUntil = now + WINDUP_MS
        this.body.setVelocityX(0)
      } else if (grounded) {
        this.body.setVelocityX(close ? 0 : this.facing * WALK_SPEED)
        if (!close && Math.random() < JUMPS_PER_SEC * dt) this.body.setVelocityY(JUMP_VELOCITY)
      }
    }
    this.animate(now, grounded)
  }

  private startSwat(now: number) {
    this.bossState = 'swat'
    this.stateUntil = now + SWAT_MS
    const b = this.body
    const x = this.facing > 0 ? b.right - 8 : b.left + 8 - SWAT_BOX.reach
    this.swatRect.setTo(x, b.bottom - SWAT_BOX.h, SWAT_BOX.reach, SWAT_BOX.h)
    sfx.play('bossSwat')
  }

  private face(f: 1 | -1) {
    this.facing = f
    this.setFlipX(f < 0)
  }

  private animate(now: number, grounded: boolean) {
    if (now < this.flashUntil) this.setTintFill(0xffffff)
    else this.clearTint()
    if (this.bossState === 'windup') this.stopOn(BOSS_FRAME.windup)
    else if (this.bossState === 'swat') this.stopOn(BOSS_FRAME.swat)
    else if (now < this.flashUntil) this.stopOn(BOSS_FRAME.hurt)
    else if (!grounded) this.stopOn(BOSS_FRAME.jump)
    else if (this.body.velocity.x !== 0) this.play('boss-walk', true)
    else this.stopOn(BOSS_FRAME.idle)
  }

  private stopOn(frame: number) {
    if (this.anims.isPlaying) this.stop()
    this.setFrame(frame)
  }

  /** One bullet hit. Returns true when this hit defeats the boss. */
  hit(now: number, x: number, y: number): boolean {
    this.hp = Math.max(0, this.hp - 1)
    this.flashUntil = now + HURT_FLASH_MS
    this.fx.play('spark', x, y)
    if (this.hp > 0) {
      sfx.play('bossHit')
      return false
    }
    this.defeat()
    return true
  }

  private defeat() {
    this.bossState = 'defeated'
    this.clearTint().stopOn(BOSS_FRAME.defeated)
    this.body.setVelocityX(0)
    sfx.play('bossDown')
    this.scene.time.addEvent({
      delay: BOOM_EVERY_MS,
      repeat: BOOMS - 1,
      callback: () => {
        const b = this.body
        this.fx.play('boom', Phaser.Math.Between(b.left, b.right), Phaser.Math.Between(b.top, b.bottom))
      },
    })
    this.scene.tweens.add({ targets: this, alpha: 0, delay: BOOMS * BOOM_EVERY_MS, duration: 500 })
  }
}
