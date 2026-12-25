import Phaser from 'phaser'
import { BOT_FRAME, COMBAT, DEPTH, FONT, GROUND_Y, TEX, WORLD_W } from '../config'
import { sfx } from '../audio/Sfx'
import type { CharacterDef, WrongResponse } from '../types'
import type { Fx } from '../systems/Fx'
import type { Bullets } from './Bullets'

/**
 * The letter on the bot's cream screen: the plain 8x8 font at 2x (a solid 14x14 glyph; the outlined big font
 * turns into a blob when tinted dark). x/y place the glyph's top-left relative to the bot centre. Tune with the art.
 */
export const BOT_LETTER = { font: FONT.small, scale: 2, x: -8, y: -5, tint: 0x1a1c2c }
/** Hit box around the bot centre. */
const BOT_HIT = { w: 42, h: 44 }
const SHAKE_MS = 350
const ANGRY_MS = 600
/** 'low' bots float no higher than this (about 60 px above the ground). */
const LOW_TOP_Y = GROUND_Y - 60
/** Extra height a jump from the ground comfortably adds to the shot. */
const GROUND_JUMP_REACH = 40
/** 'ground' bots hover at the standing shot height, but never lower than this above the ground. */
const GROUND_BOT_MIN_UP = 22
/** A platform counts for reach when it is this close horizontally. */
const SHOT_RANGE_X = 150
const FIRST_MIN_X = 110
const LAST_MAX_X = WORLD_W - 220
const ZONE_MARGIN = 20

export class LetterBot {
  readonly sprite: Phaser.GameObjects.Sprite
  readonly label: Phaser.GameObjects.BitmapText
  alive = true
  ox = 0
  oy = 0
  private angle = Math.random() * Math.PI * 2
  state: 'idle' | 'warn' | 'angry' = 'idle'
  stateUntil = 0
  cooldownUntil = 0
  private shakeUntil = 0

  constructor(
    scene: Phaser.Scene,
    readonly letter: string,
    readonly index: number,
    private radius: number,
    private radPerMs: number,
  ) {
    this.sprite = scene.add.sprite(0, 0, TEX.letterbot, 0).setDepth(DEPTH.bot).play({ key: 'bot-hover', startFrame: index % 2 })
    this.label = scene.add
      .bitmapText(0, 0, BOT_LETTER.font, letter)
      .setScale(BOT_LETTER.scale)
      .setTint(BOT_LETTER.tint)
      .setDepth(DEPTH.bot + 1)
  }

  get x(): number {
    return this.sprite.x
  }

  get y(): number {
    return this.sprite.y
  }

  contains(px: number, py: number): boolean {
    return Math.abs(px - this.sprite.x) <= BOT_HIT.w / 2 && Math.abs(py - this.sprite.y) <= BOT_HIT.h / 2
  }

  place(x: number, y: number) {
    this.ox = x
    this.oy = y
    this.step(0, 0)
  }

  shake(now: number) {
    this.shakeUntil = now + SHAKE_MS
  }

  setState(state: LetterBot['state'], until: number) {
    this.state = state
    this.stateUntil = until
    if (state === 'idle') this.sprite.play({ key: 'bot-hover', startFrame: this.index % 2 })
    else this.sprite.stop().setFrame(state === 'warn' ? BOT_FRAME.warn : BOT_FRAME.angry)
  }

  step(now: number, dt: number) {
    this.angle += this.radPerMs * dt
    let x = this.ox + Math.cos(this.angle) * this.radius
    const y = this.oy + Math.sin(this.angle) * this.radius * 0.6
    if (now < this.shakeUntil) x += Math.sin(now * 0.08) * 3
    const rx = Math.round(x)
    const ry = Math.round(y)
    this.sprite.setPosition(rx, ry)
    this.label.setPosition(rx + BOT_LETTER.x, ry + BOT_LETTER.y)
  }

  hide() {
    this.alive = false
    this.sprite.setVisible(false).stop()
    this.label.setVisible(false)
  }
}

/** All letter bots of a level: placement, motion, random shots and retaliation. */
export class LetterBots {
  readonly bots: LetterBot[]
  private surfaces: { left: number; right: number; y: number }[]

  constructor(
    scene: Phaser.Scene,
    letters: string[],
    private rules: CharacterDef['bots'],
    /** How far above the hero's feet a shot flies. */
    private shotUp: number,
    surfaces: { left: number; right: number; y: number }[],
    private fx: Fx,
    private enemyBullets: Bullets,
  ) {
    this.surfaces = surfaces
    const radPerMs = Phaser.Math.DegToRad(rules.orbitDegPerSec) / 1000
    this.bots = letters.map((l, i) => new LetterBot(scene, l, i, rules.orbitRadius, radPerMs))
    this.scatter(this.bots, true)
  }

  update(now: number, dt: number, cam: Phaser.Cameras.Scene2D.Camera, targetX: number, targetY: number) {
    for (const bot of this.bots) {
      if (!bot.alive) continue
      bot.step(now, dt)
      if (bot.state !== 'idle' && now >= bot.stateUntil) {
        if (bot.state === 'warn') {
          this.fireAt(bot, targetX, targetY, COMBAT.enemyRandomBulletSpeed)
          bot.cooldownUntil = now + COMBAT.randomShotCooldownMs
        }
        bot.setState('idle', 0)
      }
      if (this.rules.randomShots && bot.state === 'idle' && now >= bot.cooldownUntil && onScreen(bot, cam)) {
        if (Math.random() < dt / COMBAT.randomShotCooldownMs) {
          bot.setState('warn', now + COMBAT.randomShotWarnMs)
          sfx.play('warn')
        }
      }
    }
  }

  hitAt(x: number, y: number): LetterBot | null {
    for (const bot of this.bots) if (bot.alive && bot.contains(x, y)) return bot
    return null
  }

  pop(bot: LetterBot) {
    this.fx.play('poof', bot.x, bot.y)
    bot.hide()
  }

  retaliate(bot: LetterBot, response: WrongResponse, now: number, targetX: number, targetY: number) {
    if (response === 'shake') {
      bot.shake(now)
      return
    }
    bot.setState('angry', now + ANGRY_MS)
    bot.cooldownUntil = now + COMBAT.randomShotCooldownMs
    if (response === 'horizontal') this.fire(bot, targetX < bot.x ? -COMBAT.enemyBulletSpeed : COMBAT.enemyBulletSpeed, 0)
    else this.fireAt(bot, targetX, targetY, COMBAT.enemyBulletSpeed)
  }

  relocate() {
    const remaining = this.bots.filter((b) => b.alive)
    for (const b of remaining) this.fx.play('poof', b.x, b.y)
    this.scatter(remaining, false)
    for (const b of remaining) this.fx.play('poof', b.x, b.y)
  }

  private fireAt(bot: LetterBot, tx: number, ty: number, speed: number) {
    const a = Math.atan2(ty - bot.y, tx - bot.x)
    this.fire(bot, Math.cos(a) * speed, Math.sin(a) * speed)
  }

  private fire(bot: LetterBot, vx: number, vy: number) {
    if (this.enemyBullets.fire(bot.x, bot.y, vx, vy, 'bullet-enemy', true)) sfx.play('botShoot')
  }

  /** Spreads bots over equal zones in shuffled order; with `firstAlone`, bot 0 gets the first third to itself. */
  private scatter(bots: LetterBot[], firstAlone: boolean) {
    if (bots.length === 0) return
    let rest = bots
    let from = FIRST_MIN_X
    if (firstAlone) {
      this.placeIn(bots[0], FIRST_MIN_X, WORLD_W / 3)
      rest = bots.slice(1)
      from = WORLD_W / 3
    }
    const zoneW = (LAST_MAX_X - from) / Math.max(1, rest.length)
    const order = shuffledNotSorted(rest.length)
    rest.forEach((bot, i) => this.placeIn(bot, from + order[i] * zoneW, from + (order[i] + 1) * zoneW))
  }

  private placeIn(bot: LetterBot, left: number, right: number) {
    const r = this.rules.orbitRadius
    const x = Phaser.Math.Between(Math.ceil(left + ZONE_MARGIN + r), Math.floor(right - ZONE_MARGIN - r))
    bot.place(x, this.pickY(x))
    bot.setState('idle', 0)
  }

  private pickY(x: number): number {
    const v = this.rules.orbitRadius * 0.6
    const standShotY = GROUND_Y - this.shotUp
    const bottom = standShotY + 2 - v
    if (this.rules.height === 'ground') return Math.min(standShotY, GROUND_Y - GROUND_BOT_MIN_UP)
    let top = LOW_TOP_Y
    if (this.rules.height === 'any') {
      top = GROUND_Y - this.shotUp - GROUND_JUMP_REACH
      for (const s of this.surfaces) {
        if (s.right < x - SHOT_RANGE_X || s.left > x + SHOT_RANGE_X) continue
        top = Math.min(top, s.y - this.shotUp)
      }
    }
    top += v
    return top >= bottom ? Math.round((top + bottom) / 2) : Phaser.Math.Between(Math.ceil(top), Math.floor(bottom))
  }
}

function onScreen(bot: LetterBot, cam: Phaser.Cameras.Scene2D.Camera): boolean {
  return bot.x > cam.scrollX + 8 && bot.x < cam.scrollX + cam.width - 8
}

/** A random permutation of 0..n-1 that is not 0,1,2.. (when n > 1). */
function shuffledNotSorted(n: number): number[] {
  const order = Array.from({ length: n }, (_, i) => i)
  if (n < 2) return order
  do Phaser.Utils.Array.Shuffle(order)
  while (order.every((v, i) => v === i))
  return order
}
