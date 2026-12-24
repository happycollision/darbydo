import Phaser from 'phaser'
import { COMBAT, DEPTH, EV, FONT, SCENE, TEX, WORLD_H, WORLD_W } from '../config'
import { CHARACTERS } from '../data/characters'
import { platformLayout } from '../data/levels'
import { gameMusic } from '../audio/music'
import { sfx } from '../audio/Sfx'
import { Controls } from '../systems/Controls'
import { Fx } from '../systems/Fx'
import { Level } from '../systems/Level'
import { Parallax } from '../systems/Parallax'
import { Player } from '../entities/Player'
import { Bullets } from '../entities/Bullets'
import { LetterBots, type LetterBot } from '../entities/LetterBot'
import { Boss } from '../entities/Boss'
import { Pickup, spawnPickups } from '../entities/Pickup'
import type { CharacterDef, FxLetter, GameStart, HudState, Weapon } from '../types'

const START_X = 40
const MAX_FRAME_MS = 50
/** Camera deadzone as fractions of the view width. */
const CAM_ZONE = { left: 0.35, right: 0.5 }
const DEATH_RESTART_MS = 1500
const WIN_EXIT_DELAY_MS = 2000
const ENEMY_BULLET_HALF = 3
const PLAYER_BULLET_POOL = COMBAT.maxPlayerBullets - 1 + COMBAT.slingshotAngles.length
const ENEMY_BULLET_POOL = 12
const SHAKE = { hurt: { ms: 140, k: 0.012 }, bossHit: { ms: 60, k: 0.004 } }
const DEV_LEVEL_KEYS = ['ONE', 'TWO', 'THREE']

export class GameScene extends Phaser.Scene {
  private character!: CharacterDef
  private levelIndex = 0
  private startHealth: number = COMBAT.startHealth
  private state!: HudState
  private controls!: Controls
  private level!: Level
  private parallax!: Parallax
  private fx!: Fx
  private player!: Player
  private shots!: Bullets
  private enemyShots!: Bullets
  private bots: LetterBots | null = null
  private boss: Boss | null = null
  private pickups: Pickup[] = []
  private stars: Phaser.GameObjects.Particles.ParticleEmitter | null = null
  private fpsText: Phaser.GameObjects.BitmapText | null = null
  private clock = 0
  private wonAt = 0
  private leaving = false
  private nextLaserAt = 0

  constructor() {
    super(SCENE.game)
  }

  init(data: GameStart) {
    this.character = CHARACTERS[data.character]
    this.levelIndex = Phaser.Math.Clamp(data.level ?? 0, 0, this.character.levels.length - 1)
    this.startHealth = data.health ?? COMBAT.startHealth
    this.clock = 0
    this.wonAt = 0
    this.leaving = false
    this.nextLaserAt = 0
    this.bots = null
    this.boss = null
    this.stars = null
    this.fpsText = null
  }

  create() {
    const levelDef = this.character.levels[this.levelIndex]
    const theme = levelDef.theme
    const isBoss = levelDef.boss === true
    this.state = {
      character: this.character.key,
      letters: isBoss ? [] : this.character.name.split(''),
      nextIndex: 0,
      health: this.startHealth,
      weapon: 'acorn',
      weaponMsLeft: 0,
      boss: isBoss ? { hp: COMBAT.bossHp, max: COMBAT.bossHp, visible: false } : null,
      phase: 'playing',
      paused: false,
      level: this.levelIndex,
      levelCount: this.character.levels.length,
    }

    this.physics.world.setBounds(0, 0, WORLD_W, WORLD_H)
    this.physics.world.setBoundsCollision(true, true, false, true)
    this.parallax = new Parallax(this, theme)
    const isLast = this.levelIndex === this.character.levels.length - 1
    this.level = new Level(this, theme, platformLayout(this.character.platforms, theme), !isLast)
    this.fx = new Fx(this)
    this.shots = new Bullets(this, PLAYER_BULLET_POOL)
    this.enemyShots = new Bullets(this, ENEMY_BULLET_POOL)
    this.player = new Player(this, START_X, this.character)
    this.physics.add.collider(this.player, this.level.solids)

    if (isBoss) {
      this.boss = new Boss(this, this.fx)
      this.physics.add.collider(this.boss, this.level.ground)
    } else {
      this.bots = new LetterBots(this, this.state.letters, this.character.bots, this.character.hero.muzzle.acorn.up, this.level.surfaces, this.fx, this.enemyShots)
    }
    this.pickups = spawnPickups(this, this.character.bots.height !== 'ground', this.level.surfaces, !isBoss)

    const cam = this.cameras.main
    cam.setBounds(0, 0, WORLD_W, WORLD_H)
    this.layout()

    this.controls = new Controls(this)
    this.scene.launch(SCENE.hud, { state: this.state, controls: this.controls })
    this.listen()
    if (new URLSearchParams(window.location.search).has('fps')) {
      this.fpsText = this.add.bitmapText(2, 0, FONT.small, '').setScrollFactor(0).setDepth(DEPTH.fx + 10)
    }
    gameMusic.play(levelDef.music)
  }

  update(_time: number, delta: number) {
    this.controls.poll()
    if (this.fpsText) this.fpsText.setText(`${Math.round(this.game.loop.actualFps)}`).setY(this.scale.height - 8)
    if (this.state.paused) return
    const dt = Math.min(delta, MAX_FRAME_MS)
    this.clock += dt
    const now = this.clock
    const s = dt / 1000
    const cam = this.cameras.main
    const p = this.state.phase
    const active = p === 'playing' || p === 'levelComplete'

    this.player.update(now, this.controls, active && !this.leaving)
    if (p === 'playing') this.updateShooting(now)
    this.shots.update(s, cam)
    this.enemyShots.update(s, cam)
    this.bots?.update(now, dt, cam, this.player.x, this.player.body.center.y)
    this.updateBoss(now, s, cam)
    for (const pk of this.pickups) if (!pk.taken) pk.update(now)
    this.checkHits(now)
    this.checkPickups()
    this.tickWeapon(dt)
    this.checkGate()
    if (p === 'won' && now - this.wonAt > WIN_EXIT_DELAY_MS && (this.controls.justPressed('shoot') || this.controls.justPressed('jump'))) this.exit()
    this.followCamera()
    this.parallax.update(s)
  }

  private listen() {
    const ev = this.game.events
    ev.on(EV.cmdPause, this.togglePause, this)
    ev.on(EV.cmdReset, this.reset, this)
    ev.on(EV.cmdExit, this.exit, this)
    ev.on(EV.cmdRelocate, this.relocate, this)
    this.scale.on(Phaser.Scale.Events.RESIZE, this.layout, this)
    DEV_LEVEL_KEYS.forEach((key, i) => this.input.keyboard?.on(`keydown-${key}`, () => this.goToLevel(i)))
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => {
      ev.off(EV.cmdPause, this.togglePause, this)
      ev.off(EV.cmdReset, this.reset, this)
      ev.off(EV.cmdExit, this.exit, this)
      ev.off(EV.cmdRelocate, this.relocate, this)
      this.scale.off(Phaser.Scale.Events.RESIZE, this.layout, this)
      this.anims.resumeAll()
      this.controls.destroy()
      this.scene.stop(SCENE.hud)
    })
  }

  private layout() {
    const cam = this.cameras.main
    cam.setScroll(cam.scrollX, WORLD_H - cam.height)
    this.parallax.resize()
    this.followCamera()
  }

  private followCamera() {
    const cam = this.cameras.main
    const x = this.player.x
    let scroll = cam.scrollX
    if (x > scroll + cam.width * CAM_ZONE.right) scroll = x - cam.width * CAM_ZONE.right
    else if (x < scroll + cam.width * CAM_ZONE.left) scroll = x - cam.width * CAM_ZONE.left
    cam.scrollX = Math.round(Phaser.Math.Clamp(scroll, 0, WORLD_W - cam.width))
    cam.scrollY = WORLD_H - cam.height
  }

  /** One shot per press; the blaster also repeats while the button is held. */
  private updateShooting(now: number) {
    const c = this.controls
    const repeat = this.state.weapon === 'blaster' && c.isDown('shoot') && now >= this.nextLaserAt
    if (c.justPressed('shoot') || repeat) this.shoot(now)
  }

  private shoot(now: number) {
    if (this.shots.alive >= COMBAT.maxPlayerBullets) return
    const { gunX: x, gunY: y, facing } = this.player
    const weapon = this.state.weapon
    if (weapon === 'slingshot') {
      for (const deg of COMBAT.slingshotAngles) {
        const a = Phaser.Math.DegToRad(deg)
        const b = this.shots.fire(x, y, Math.cos(a) * COMBAT.bulletSpeed * facing, Math.sin(a) * COMBAT.bulletSpeed, 'acorn', true)
        if (b) b.retaliates = deg === 0
      }
      sfx.play('slingshot')
    } else if (weapon === 'blaster') {
      this.shots.fire(x, y, COMBAT.laserSpeed * facing, 0, 'laser')
      this.nextLaserAt = now + COMBAT.laserRepeatMs
      sfx.play('laser')
    } else {
      const b = this.shots.fire(x, y, COMBAT.bulletSpeed * facing, 0, 'acorn', true)
      if (b) b.retaliates = true
      sfx.play('shoot')
    }
    this.player.onShoot(now)
  }

  private setWeapon(weapon: Weapon) {
    this.state.weapon = weapon
    this.state.weaponMsLeft = weapon === 'acorn' ? 0 : COMBAT.weaponMs
    this.player.setWeapon(weapon)
  }

  private tickWeapon(dt: number) {
    if (this.state.weapon === 'acorn') return
    this.state.weaponMsLeft = Math.max(0, this.state.weaponMsLeft - dt)
    if (this.state.weaponMsLeft === 0) this.setWeapon('acorn')
  }

  private checkHits(now: number) {
    for (const b of this.shots.items) {
      if (!b.active) continue
      const bot = this.bots?.hitAt(b.x, b.y)
      if (bot) {
        this.shots.kill(b)
        this.onBotHit(bot, b.retaliates, now)
      } else if (this.boss?.alive && this.boss.revealed && this.boss.contains(b.x, b.y)) {
        this.shots.kill(b)
        this.onBossHit(now, b.x, b.y)
      }
    }
    const body = this.player.body
    for (const e of this.enemyShots.items) {
      if (!e.active) continue
      const h = ENEMY_BULLET_HALF
      if (e.x + h > body.left && e.x - h < body.right && e.y + h > body.top && e.y - h < body.bottom) {
        this.enemyShots.kill(e)
        this.fx.play('spark', e.x, e.y)
        this.damage(now, e.x)
      }
    }
    const boss = this.boss
    if (!boss?.alive || !boss.revealed) return
    if (boss.swatting && Phaser.Geom.Intersects.RectangleToValues(boss.swatRect, body.left, body.right, body.top, body.bottom)) {
      this.damage(now, boss.x, 1.8)
    } else if (boss.body.right > body.left && boss.body.left < body.right && boss.body.bottom > body.top && boss.body.top < body.bottom) {
      this.damage(now, boss.x, 1.4)
    }
  }

  private onBotHit(bot: LetterBot, retaliates: boolean, now: number) {
    const st = this.state
    if (st.phase !== 'playing') return
    if (bot.index === st.nextIndex) {
      const cam = this.cameras.main
      const payload: FxLetter = { index: bot.index, letter: bot.letter, x: Math.round(bot.x - cam.scrollX), y: Math.round(bot.y - cam.scrollY) }
      this.bots?.pop(bot)
      st.nextIndex++
      this.game.events.emit(EV.fxLetter, payload)
      sfx.play('letter')
      if (st.nextIndex >= st.letters.length) this.complete()
      return
    }
    this.fx.play('spark', bot.x - this.player.facing * 12, bot.y)
    if (!retaliates) return
    this.game.events.emit(EV.fxWrong)
    sfx.play('wrong')
    this.bots?.retaliate(bot, this.character.bots.wrongResponse, now, this.player.x, this.player.body.center.y)
  }

  private updateBoss(now: number, s: number, cam: Phaser.Cameras.Scene2D.Camera) {
    const boss = this.boss
    const st = this.state.boss
    if (!boss || !st) return
    boss.update(now, s, cam, this.player.x)
    st.visible = boss.revealed
  }

  private onBossHit(now: number, x: number, y: number) {
    if (!this.boss || !this.state.boss) return
    const defeated = this.boss.hit(now, x, y)
    this.state.boss.hp = this.boss.hp
    this.cameras.main.shake(SHAKE.bossHit.ms, SHAKE.bossHit.k)
    if (defeated) this.time.delayedCall(1500, () => this.complete())
  }

  private checkPickups() {
    const b = this.player.body
    for (const pk of this.pickups) {
      if (pk.taken || !pk.overlaps(b.left, b.top, b.right, b.bottom)) continue
      pk.take()
      this.fx.play('star', pk.sprite.x, pk.sprite.y)
      if (pk.kind === 'slingshot' || pk.kind === 'blaster') {
        this.setWeapon(pk.kind)
        sfx.play('powerup')
      } else {
        this.state.health = Math.min(COMBAT.maxHealth, this.state.health + (pk.kind === 'bigHeart' ? 2 : 1))
        sfx.play('heart')
      }
    }
  }

  private damage(now: number, fromX: number, strength = 1) {
    const p = this.state.phase
    if (p !== 'playing' && p !== 'levelComplete') return
    if (!this.player.hurt(now, fromX, strength)) return
    this.state.health = Math.max(0, this.state.health - 1)
    this.cameras.main.shake(SHAKE.hurt.ms, SHAKE.hurt.k)
    this.fx.play('spark', this.player.x, this.player.body.center.y)
    sfx.play('hurt')
    if (this.state.health === 0) this.die()
  }

  private die() {
    this.state.phase = 'dead'
    this.setWeapon('acorn')
    this.player.collapse()
    sfx.play('lose')
    this.time.delayedCall(DEATH_RESTART_MS, () => this.restartLevel(this.levelIndex, COMBAT.startHealth))
  }

  private complete() {
    if (this.state.phase !== 'playing') return
    if (this.levelIndex === this.character.levels.length - 1) {
      this.win()
      return
    }
    this.state.phase = 'levelComplete'
    this.level.openGate()
    sfx.play('gateOpen')
  }

  private win() {
    this.state.phase = 'won'
    this.wonAt = this.clock
    this.setWeapon('acorn')
    this.player.celebrate()
    this.enemyShots.killAll()
    sfx.play('win')
    this.stars = this.add
      .particles(0, -8, TEX.ui, {
        frame: ['star_0', 'star_1', 'star_2', 'star_3'],
        x: { min: 0, max: this.scale.width },
        speedY: { min: 30, max: 70 },
        speedX: { min: -10, max: 10 },
        gravityY: 0,
        lifespan: 6000,
        frequency: 90,
      })
      .setScrollFactor(0)
      .setDepth(DEPTH.fx)
  }

  private checkGate() {
    if (this.state.phase !== 'levelComplete' || this.leaving) return
    const b = this.player.body
    if (!Phaser.Geom.Intersects.RectangleToValues(this.level.gateRect, b.left, b.right, b.top, b.bottom)) return
    this.leaving = true
    this.player.body.setVelocityX(0)
    sfx.play('gateEnter')
    const cam = this.cameras.main
    cam.fadeOut(300, 0, 0, 0)
    cam.once(Phaser.Cameras.Scene2D.Events.FADE_OUT_COMPLETE, () => this.restartLevel(this.levelIndex + 1, this.state.health))
  }

  private togglePause() {
    if (this.state.phase === 'dead' || this.leaving) return
    const paused = !this.state.paused
    this.state.paused = paused
    this.time.paused = paused
    if (paused) {
      this.physics.pause()
      this.anims.pauseAll()
      this.tweens.pauseAll()
      this.stars?.pause()
    } else {
      this.physics.resume()
      this.anims.resumeAll()
      this.tweens.resumeAll()
      this.stars?.resume()
    }
    sfx.play('pause')
  }

  private relocate() {
    if (this.state.phase !== 'playing' || this.state.paused) return
    this.bots?.relocate()
  }

  private reset() {
    this.restartLevel(this.levelIndex, COMBAT.startHealth)
  }

  private goToLevel(index: number) {
    if (index < this.character.levels.length) this.restartLevel(index, this.state.health || COMBAT.startHealth)
  }

  private restartLevel(level: number, health: number) {
    this.scene.restart({ character: this.character.key, level, health } satisfies GameStart)
  }

  private exit() {
    gameMusic.stop()
    this.scene.start(SCENE.title)
  }
}
