import Phaser from 'phaser'
import { CELL, COMBAT, DEPTH, GROUND_Y, PHYS, TEX } from '../config'
import { sfx } from '../audio/Sfx'
import type { Controls } from '../systems/Controls'
import type { CharacterDef, Weapon } from '../types'

const SHOOT_POSE_MS = 160
const HURT_LOCK_MS = 300
const KNOCKBACK = { x: 110, y: -150 }
const FLICKER_MS = 60

/** The hero: run, variable jump with coyote time and buffering, throw/fire pose per weapon, hurt and invulnerability. */
export class Player extends Phaser.Physics.Arcade.Sprite {
  declare body: Phaser.Physics.Arcade.Body
  facing: 1 | -1 = 1
  private invulnerableUntil = 0
  private hurtUntil = 0
  private shootPoseUntil = 0
  private groundedAt = -Infinity
  private jumpPressedAt = -Infinity
  private jumping = false
  private wasGrounded = true
  private celebrating = false
  private down = false
  private readonly muzzle: Phaser.GameObjects.Sprite
  private readonly hero: string
  private readonly muzzles: CharacterDef['hero']['muzzle']
  /** Animation key prefix for the held weapon: the base sheet for acorns, `<hero>-<weapon>` otherwise. */
  private anim: string
  private weapon: Weapon = 'acorn'

  constructor(scene: Phaser.Scene, x: number, character: CharacterDef) {
    super(scene, x, GROUND_Y - CELL.hero.h / 2, character.key, 0)
    this.hero = character.key
    this.anim = character.key
    this.muzzles = character.hero.muzzle
    const size = character.hero.body
    scene.add.existing(this)
    scene.physics.add.existing(this)
    this.setDepth(DEPTH.player)
    this.body.setSize(size.w, size.h)
    this.body.setOffset((CELL.hero.w - size.w) / 2, CELL.hero.h - size.h)
    this.body.setMaxVelocityY(PHYS.maxFall)
    this.setCollideWorldBounds(true)
    this.muzzle = scene.add.sprite(0, 0, TEX.ui, 'muzzle_0').setDepth(DEPTH.bullet + 1).setVisible(false)
    this.muzzle.on(Phaser.Animations.Events.ANIMATION_COMPLETE, () => this.muzzle.setVisible(false))
    this.play(`${this.hero}-idle`)
  }

  get gunX(): number {
    return Math.round(this.body.center.x + this.facing * this.muzzles[this.weapon].forward)
  }

  get gunY(): number {
    return Math.round(this.body.bottom - this.muzzles[this.weapon].up)
  }

  setWeapon(weapon: Weapon) {
    this.weapon = weapon
    this.anim = weapon === 'acorn' ? this.hero : `${this.hero}-${weapon}`
  }

  update(now: number, controls: Controls, canMove: boolean) {
    const grounded = this.body.blocked.down
    if (grounded) this.groundedAt = now
    if (grounded && !this.wasGrounded && this.body.velocity.y >= 0) sfx.play('land')
    this.wasGrounded = grounded

    if (this.down) {
      if (grounded) this.body.setVelocityX(0)
      this.setVisible(true).play(`${this.hero}-${grounded ? 'cry' : 'hurt'}`, true)
      return
    }
    if (this.celebrating) {
      this.body.setVelocityX(0)
      if (grounded) this.body.setVelocityY(PHYS.jumpVelocity * 0.45)
      this.setVisible(true).play(`${this.hero}-win`, true)
      return
    }

    const locked = !canMove || now < this.hurtUntil
    if (!locked) this.move(now, controls, grounded)
    else if (grounded && now >= this.hurtUntil) this.body.setVelocityX(0)

    this.setVisible(now >= this.invulnerableUntil || Math.floor(now / FLICKER_MS) % 2 === 0)
    this.animate(now, grounded)
    if (this.muzzle.visible) this.muzzle.setPosition(this.gunX + this.facing * 2, this.gunY)
  }

  private move(now: number, controls: Controls, grounded: boolean) {
    const dir = (controls.isDown('right') ? 1 : 0) - (controls.isDown('left') ? 1 : 0)
    this.body.setVelocityX(dir * PHYS.runSpeed)
    if (dir !== 0) this.setFacing(dir > 0 ? 1 : -1)

    if (controls.justPressed('jump')) this.jumpPressedAt = now
    const buffered = now - this.jumpPressedAt <= PHYS.jumpBufferMs
    const coyote = now - this.groundedAt <= PHYS.coyoteMs
    if (buffered && coyote && !this.jumping) {
      this.body.setVelocityY(PHYS.jumpVelocity)
      this.jumping = true
      this.jumpPressedAt = -Infinity
      this.groundedAt = -Infinity
      sfx.play('jump')
    }
    if (this.jumping) {
      if (this.body.velocity.y >= 0) this.jumping = false
      else if (!controls.isDown('jump')) {
        this.body.setVelocityY(this.body.velocity.y * PHYS.jumpCutFactor)
        this.jumping = false
      }
    }
    if (grounded && this.body.velocity.y >= 0) this.jumping = false
  }

  private setFacing(f: 1 | -1) {
    this.facing = f
    this.setFlipX(f < 0)
  }

  private animate(now: number, grounded: boolean) {
    const h = this.anim
    if (now < this.hurtUntil) this.play(`${h}-hurt`, true)
    else if (!grounded) this.play(`${h}-jump`, true)
    else if (this.body.velocity.x !== 0) this.play(`${h}-run`, true)
    else if (now < this.shootPoseUntil) this.play(`${h}-shoot`, true)
    else this.play(`${h}-idle`, true)
  }

  /** Called after a shot leaves the hand or the weapon. */
  onShoot(now: number) {
    this.shootPoseUntil = now + SHOOT_POSE_MS
    if (this.weapon !== 'blaster') return
    this.muzzle.setFlipX(this.facing < 0).setVisible(true).play('muzzle')
    this.muzzle.setPosition(this.gunX + this.facing * 2, this.gunY)
  }

  /** Takes a hit from something at `fromX`. Returns false while invulnerable. */
  hurt(now: number, fromX: number, strength = 1): boolean {
    if (now < this.invulnerableUntil) return false
    this.invulnerableUntil = now + COMBAT.iframesMs
    this.hurtUntil = now + HURT_LOCK_MS
    this.jumping = false
    const away = this.x < fromX ? -1 : 1
    this.body.setVelocity(away * KNOCKBACK.x * strength, KNOCKBACK.y * strength)
    return true
  }

  /** Sits down and cries (out of hearts). */
  collapse() {
    this.down = true
    this.invulnerableUntil = Infinity
  }

  celebrate() {
    this.celebrating = true
    this.invulnerableUntil = Infinity
  }
}
