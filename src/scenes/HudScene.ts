import Phaser from 'phaser'
import { COMBAT, EV, FONT, SCENE, TEX } from '../config'
import type { Action, Controls } from '../systems/Controls'
import type { FxLetter, HudState, Weapon } from '../types'

const M = 8 // distance from the screen edge (rounded iPad corners)
const HIT = 32 // touch size of the small buttons
const BTN_GAP = HIT - 22 + 2
const SLOT_GAP = 2
const PAD_GAP = 4
const JUMP_RAISE = 8
const PAD_ALPHA = 0.8
const WEAPON_BAR_W = 40
const WEAPON_BLINK_MS = 3000
const WEAPON_BAR_TINT: Record<Exclude<Weapon, 'acorn'>, number> = { slingshot: 0xe0943a, blaster: 0x40e8ff }
const SHAKE_MS = 320
const WIN_STARS = 24
const SPARKLES = 12
const STAR_FRAMES = ['star_0', 'star_1', 'star_2', 'star_3']
const ACTIONS: Action[] = ['left', 'right', 'shoot', 'jump']
const LAYER = { pad: 0, info: 10, dim: 20, banner: 30, fly: 35, buttons: 40 }

type Cmd = 'exit' | 'reset' | 'pause' | 'shuffle'
const CMD_EVENT: Record<Cmd, string> = { exit: EV.cmdExit, reset: EV.cmdReset, pause: EV.cmdPause, shuffle: EV.cmdRelocate }
const CMD_KEYS: Record<Cmd, string> = { exit: 'ESC', reset: 'R', pause: 'P', shuffle: 'T' }

/** Last values drawn; each starts out matching how its objects are created. */
const freshLast = () => ({
  letters: [] as string[],
  nextIndex: -1,
  health: -1,
  weaponW: -1,
  weaponOn: false,
  weapon: 'acorn' as Weapon,
  bossHp: -1,
  bossShown: false,
  phase: '',
  paused: false,
  touch: false,
  shuffle: true,
})

interface Button {
  img: Phaser.GameObjects.Image
  up: string
  down: string
  held: boolean
}

export class HudScene extends Phaser.Scene {
  private state!: HudState
  private controls!: Controls

  private slots: Phaser.GameObjects.Image[] = []
  private slotLetters: Phaser.GameObjects.BitmapText[] = []
  private flyers: Phaser.GameObjects.BitmapText[] = []
  private flying: boolean[] = []
  private slotX: number[] = []
  private slotY = 0
  private shakeMs = 0
  private sparkles: Phaser.GameObjects.Image[] = []
  private sparkleNext = 0

  private hearts: Phaser.GameObjects.Image[] = []
  private heartsY = 0
  private heartsDirty = true
  private weaponIcon!: Phaser.GameObjects.Image
  private weaponBack!: Phaser.GameObjects.Image
  private weaponBar!: Phaser.GameObjects.Image

  private bossBack!: Phaser.GameObjects.Image
  private bossCaps: Phaser.GameObjects.Image[] = []
  private bossTicks: Phaser.GameObjects.Image[] = []

  private buttons!: Record<Cmd, Button>
  private pad!: Record<Action, Button>
  private dim!: Phaser.GameObjects.Image
  private banner!: Phaser.GameObjects.BitmapText
  private bannerY = 0
  private arrow!: Phaser.GameObjects.Image
  private arrowX = 0
  private winStars: Phaser.GameObjects.Image[] = []
  private winSpeed: number[] = []
  private winBaseX: number[] = []

  private last = freshLast()
  private padHeld: Record<Action, boolean> = { left: false, right: false, jump: false, shoot: false }

  constructor() {
    super(SCENE.hud)
  }

  init(data: { state: HudState; controls: Controls }) {
    this.state = data.state
    this.controls = data.controls
  }

  create() {
    this.resetLast()
    this.createSlots()
    this.createHearts()
    this.createWeaponTimer()
    this.createBossBar()
    this.createButtons()
    this.createPad()
    this.createBanners()
    this.layout()

    this.game.events.on(EV.fxLetter, this.onFxLetter, this)
    this.game.events.on(EV.fxWrong, this.onFxWrong, this)
    this.scale.on('resize', this.layout, this)
    this.events.once('shutdown', () => {
      this.game.events.off(EV.fxLetter, this.onFxLetter, this)
      this.game.events.off(EV.fxWrong, this.onFxWrong, this)
      this.scale.off('resize', this.layout, this)
    })
  }

  update(time: number, delta: number) {
    if (this.state.letters !== this.last.letters) {
      this.createSlots()
      this.layout()
    }
    this.syncSlots()
    this.syncHearts()
    this.syncWeaponTimer()
    this.syncBoss()
    this.syncButtons()
    this.syncPad()
    this.syncBanner()
    this.animate(time, delta)
  }

  // ---- creation ----

  private resetLast() {
    this.last = freshLast()
    this.heartsDirty = true
    for (const a of ACTIONS) this.padHeld[a] = false
    this.shakeMs = 0
    this.sparkleNext = 0
    this.hearts = []
    this.sparkles = []
    this.bossCaps = []
    this.bossTicks = []
    this.winStars = []
    this.winSpeed = []
    this.winBaseX = []
    this.slots = []
    this.slotLetters = []
    this.flyers = []
  }

  private createSlots() {
    for (const o of [...this.slots, ...this.slotLetters, ...this.flyers]) o.destroy()
    const letters = this.state.boss ? [] : this.state.letters
    this.last.letters = this.state.letters
    this.last.nextIndex = -1
    this.slots = letters.map(() => this.add.image(0, 0, TEX.ui, 'slot').setOrigin(0).setDepth(LAYER.info))
    this.slotLetters = letters.map((l) => this.add.bitmapText(0, 0, FONT.big, l).setOrigin(0.5).setDepth(LAYER.info).setVisible(false))
    this.flyers = letters.map((l) => this.add.bitmapText(0, 0, FONT.big, l).setOrigin(0.5).setDepth(LAYER.fly).setVisible(false))
    this.flying = letters.map(() => false)
    this.slotX = letters.map(() => 0)
    if (this.sparkles.length === 0) {
      for (let i = 0; i < SPARKLES; i++) this.sparkles.push(this.add.image(0, 0, TEX.ui, 'star_0').setDepth(LAYER.fly).setVisible(false))
    }
  }

  private createHearts() {
    for (let i = 0; i < COMBAT.maxHealth; i++) {
      this.hearts.push(this.add.image(0, 0, TEX.ui, 'heart_full').setDepth(LAYER.info).setVisible(false))
    }
  }

  private createWeaponTimer() {
    this.weaponIcon = this.add.image(0, 0, TEX.ui, 'icon_slingshot').setOrigin(0).setDepth(LAYER.info)
    this.weaponBack = this.add.image(0, 0, TEX.ui, 'px').setOrigin(0).setDepth(LAYER.info).setTint(0x000000).setAlpha(0.6)
    this.weaponBar = this.add.image(0, 0, TEX.ui, 'px').setOrigin(0).setDepth(LAYER.info)
    this.setWeaponTimerVisible(false)
    this.weaponBack.setVisible(false)
  }

  private createBossBar() {
    this.bossBack = this.add.image(0, 0, TEX.ui, 'px').setOrigin(0).setDepth(LAYER.info).setTint(0x000000)
    this.bossCaps = [0, 1].map((i) => this.add.image(0, 0, TEX.ui, 'hp_cap').setOrigin(0).setDepth(LAYER.info).setFlipY(i === 1))
    for (let i = 0; i < COMBAT.bossHp; i++) {
      this.bossTicks.push(this.add.image(0, 0, TEX.ui, 'hp_tick').setOrigin(0).setDepth(LAYER.info))
    }
    this.setBossVisible(false)
  }

  private createButtons() {
    const make = (cmd: Cmd, up: string): Button => {
      const img = this.add.image(0, 0, TEX.ui, up).setOrigin(0).setDepth(LAYER.buttons)
      const pad = Math.floor((HIT - img.width) / 2)
      img.setInteractive({
        hitArea: new Phaser.Geom.Rectangle(-pad, -pad, img.width + pad * 2, img.height + pad * 2),
        hitAreaCallback: Phaser.Geom.Rectangle.Contains,
        useHandCursor: true,
      })
      const button: Button = { img, up, down: `${up}_down`, held: false }
      img.on('pointerdown', () => {
        button.held = true
        img.setFrame(button.down)
        this.game.events.emit(CMD_EVENT[cmd])
      })
      const release = () => {
        button.held = false
        img.setFrame(button.up)
      }
      img.on('pointerup', release)
      img.on('pointerout', release)
      this.input.keyboard?.on(`keydown-${CMD_KEYS[cmd]}`, () => {
        if (!img.visible) return
        img.setFrame(button.down)
        this.time.delayedCall(120, () => img.setFrame(button.held ? button.down : button.up))
        this.game.events.emit(CMD_EVENT[cmd])
      })
      return button
    }
    this.buttons = {
      exit: make('exit', 'btn_exit'),
      reset: make('reset', 'btn_reset'),
      pause: make('pause', 'btn_pause'),
      shuffle: make('shuffle', 'btn_shuffle'),
    }
  }

  private createPad() {
    const make = (a: Action): Button => {
      const up = `btn_${a}`
      const img = this.add.image(0, 0, TEX.ui, up).setOrigin(0).setDepth(LAYER.pad).setAlpha(PAD_ALPHA).setVisible(false)
      return { img, up, down: `${up}_down`, held: false }
    }
    this.pad = { left: make('left'), right: make('right'), jump: make('jump'), shoot: make('shoot') }
  }

  private createBanners() {
    this.dim = this.add.image(0, 0, TEX.ui, 'px').setOrigin(0).setDepth(LAYER.dim).setTint(0x0a0a28).setAlpha(0.5).setVisible(false)
    this.banner = this.add.bitmapText(0, 0, FONT.big, '').setOrigin(0.5).setDepth(LAYER.banner).setVisible(false)
    this.arrow = this.add.image(0, 0, TEX.ui, 'arrow_right').setOrigin(0).setScale(2).setDepth(LAYER.banner).setVisible(false)
    for (let i = 0; i < WIN_STARS; i++) {
      const star = this.add.image(0, 0, TEX.ui, STAR_FRAMES[i % 4]).setScale(i % 3 === 0 ? 2 : 1)
      this.winStars.push(star.setDepth(LAYER.banner).setVisible(false))
      this.winSpeed.push(25 + Math.random() * 45)
      this.winBaseX.push(0)
    }
  }

  // ---- layout ----

  private layout() {
    const w = this.scale.width
    const h = this.scale.height
    const small = this.textures.getFrame(TEX.ui, 'btn_exit')
    const slot = this.textures.getFrame(TEX.ui, 'slot')
    const heart = this.textures.getFrame(TEX.ui, 'heart_full')

    const n = this.slots.length
    const slotsW = n * slot.width + Math.max(0, n - 1) * SLOT_GAP
    const heartsW = COMBAT.maxHealth * (heart.width + 1)
    const rowW = Math.max(slotsW, heartsW)
    const sideW = M + small.width * 2 + BTN_GAP + 4
    const stacked = Math.floor((w - rowW) / 2) < sideW
    const step = small.width + BTN_GAP
    const second = stacked ? { dx: 0, dy: step } : { dx: step, dy: 0 }
    this.buttons.exit.img.setPosition(M, M)
    this.buttons.reset.img.setPosition(M + second.dx, M + second.dy)
    this.buttons.pause.img.setPosition(w - M - small.width, M)
    this.buttons.shuffle.img.setPosition(w - M - small.width - second.dx, M + second.dy)
    const buttonsBottom = M + second.dy + small.height + Math.floor((HIT - small.height) / 2)

    this.slotY = 4
    const slotsLeft = Math.floor((w - slotsW) / 2)
    this.slots.forEach((s, i) => {
      this.slotX[i] = slotsLeft + i * (slot.width + SLOT_GAP)
      s.setPosition(this.slotX[i], this.slotY)
      this.slotLetters[i].setPosition(this.slotX[i] + Math.floor(slot.width / 2), this.slotY + Math.floor(slot.height / 2))
    })
    this.heartsY = n > 0 ? this.slotY + slot.height + 3 : M
    this.heartsDirty = true
    this.layoutWeaponTimer(w)
    this.layoutBossBar(w, buttonsBottom)
    this.layoutPad(w, h, buttonsBottom)

    this.dim.setDisplaySize(w, h)
    this.bannerY = Math.floor(h * 0.4)
    this.tweens.killTweensOf(this.banner)
    this.banner.setPosition(Math.floor(w / 2), this.bannerY).setScale(1)
    this.arrowX = w - M - this.arrow.displayWidth - 3
    this.arrow.setPosition(this.arrowX, Math.floor((h - this.arrow.displayHeight) / 2))
    for (let i = 0; i < WIN_STARS; i++) this.winBaseX[i] = Math.floor(Math.random() * w)
  }

  private layoutWeaponTimer(w: number) {
    const heart = this.textures.getFrame(TEX.ui, 'heart_full')
    const y = this.heartsY + heart.height + 4
    const left = Math.floor((w - (this.weaponIcon.width + 3 + WEAPON_BAR_W + 2)) / 2)
    this.weaponIcon.setPosition(left, y)
    const barX = left + this.weaponIcon.width + 3
    const barY = y + Math.floor((this.weaponIcon.height - 6) / 2)
    this.weaponBack.setPosition(barX, barY).setDisplaySize(WEAPON_BAR_W + 2, 6)
    this.weaponBar.setPosition(barX + 1, barY + 1)
    this.last.weaponW = -1
  }

  private layoutBossBar(w: number, top: number) {
    const cap = this.textures.getFrame(TEX.ui, 'hp_cap')
    const tick = this.textures.getFrame(TEX.ui, 'hp_tick')
    const tickStep = tick.height + 1
    const x = w - M - cap.width
    const y = top + 6
    const inner = COMBAT.bossHp * tickStep + 1
    this.bossCaps[0].setPosition(x, y)
    this.bossBack.setPosition(x, y + cap.height).setDisplaySize(cap.width, inner)
    this.bossTicks.forEach((t, i) => {
      t.setPosition(x + Math.floor((cap.width - tick.width) / 2), y + cap.height + 1 + (COMBAT.bossHp - 1 - i) * tickStep)
    })
    this.bossCaps[1].setPosition(x, y + cap.height + inner)
  }

  private layoutPad(w: number, h: number, buttonsBottom: number) {
    const big = this.textures.getFrame(TEX.ui, 'btn_left')
    const y = h - M - big.height
    this.pad.left.img.setPosition(M, y)
    this.pad.right.img.setPosition(M + big.width + PAD_GAP, y)
    this.pad.jump.img.setPosition(w - M - big.width, y - JUMP_RAISE)
    this.pad.shoot.img.setPosition(w - M - big.width * 2 - PAD_GAP, y)

    const top = Math.max(Math.floor(h * 0.4), buttonsBottom + 8)
    const zoneH = h - top
    const half = Math.floor(w / 2)
    const splitL = M + big.width + Math.floor(PAD_GAP / 2)
    const splitR = w - M - big.width - Math.floor(PAD_GAP / 2)
    const R = Phaser.Geom.Rectangle
    this.controls.setTouchZones({
      left: new R(0, top, splitL, zoneH),
      right: new R(splitL, top, half - splitL, zoneH),
      shoot: new R(half, top, splitR - half, zoneH),
      jump: new R(splitR, top, w - splitR, zoneH),
    })
  }

  // ---- per-frame sync, each redraws only on change ----

  private syncSlots() {
    const next = this.state.nextIndex
    if (next === this.last.nextIndex) return
    if (next < this.last.nextIndex) for (let i = 0; i < this.flying.length; i++) this.flying[i] = false
    this.last.nextIndex = next
    this.slots.forEach((s, i) => {
      s.setFrame(i === next ? 'slot_next' : 'slot').setX(this.slotX[i])
      this.slotLetters[i].setVisible(i < next && !this.flying[i]).setScale(1)
    })
  }

  private syncHearts() {
    const health = Math.min(this.state.health, COMBAT.maxHealth)
    const shown = this.last.health
    if (health === shown && !this.heartsDirty) return
    const animate = shown >= 0 && health !== shown
    this.heartsDirty = false
    this.last.health = health
    for (let i = 0; i < COMBAT.maxHealth; i++) {
      const heart = this.hearts[i]
      this.tweens.killTweensOf(heart)
      heart.setScale(1).setAlpha(1).setFrame('heart_full')
      heart.setPosition(this.heartX(i, health), this.heartsY + Math.floor(heart.height / 2))
      heart.setVisible(i < health)
      if (animate && i >= shown && i < health) {
        heart.setScale(0)
        this.tweens.add({ targets: heart, scale: 1, duration: 300, delay: (i - shown) * 60, ease: 'Back.easeOut' })
      } else if (animate && i >= health && i < shown) {
        heart.setVisible(true).setFrame('heart_empty')
        this.tweens.add({
          targets: heart,
          scale: 2,
          alpha: 0,
          duration: 450,
          ease: 'Quad.easeOut',
          onComplete: () => heart.setVisible(false),
        })
      }
    }
  }

  private heartX(i: number, count: number): number {
    const step = this.hearts[0].width + 1
    const width = Math.max(1, count) * step - 1
    return Math.floor((this.scale.width - width) / 2) + i * step + Math.floor(this.hearts[0].width / 2)
  }

  private syncWeaponTimer() {
    const { weapon, weaponMsLeft: ms } = this.state
    if (weapon !== this.last.weapon) {
      this.last.weapon = weapon
      if (weapon !== 'acorn') {
        this.weaponIcon.setFrame(`icon_${weapon}`)
        this.weaponBar.setTint(WEAPON_BAR_TINT[weapon])
      }
    }
    const active = ms > 0
    const on = active && (ms > WEAPON_BLINK_MS || Math.floor(ms / 150) % 2 === 0)
    if (active !== this.weaponBack.visible) this.weaponBack.setVisible(active)
    if (on !== this.last.weaponOn) {
      this.last.weaponOn = on
      this.setWeaponTimerVisible(on)
    }
    const width = Math.max(1, Math.ceil((WEAPON_BAR_W * ms) / COMBAT.weaponMs))
    if (active && width !== this.last.weaponW) {
      this.last.weaponW = width
      this.weaponBar.setDisplaySize(width, 4)
    }
  }

  private setWeaponTimerVisible(on: boolean) {
    this.weaponIcon.setVisible(on)
    this.weaponBar.setVisible(on)
  }

  private syncBoss() {
    const boss = this.state.boss
    const shown = !!boss && boss.visible
    if (shown !== this.last.bossShown) {
      this.last.bossShown = shown
      this.setBossVisible(shown)
    }
    if (!boss || boss.hp === this.last.bossHp) return
    this.last.bossHp = boss.hp
    const filled = Math.round((boss.hp / boss.max) * COMBAT.bossHp)
    this.bossTicks.forEach((t, i) => t.setFrame(i < filled ? 'hp_tick' : 'hp_tick_empty'))
  }

  private setBossVisible(on: boolean) {
    this.bossBack.setVisible(on)
    for (const c of this.bossCaps) c.setVisible(on)
    for (const t of this.bossTicks) t.setVisible(on)
  }

  private syncButtons() {
    const { paused, phase, boss } = this.state
    if (paused !== this.last.paused) {
      this.last.paused = paused
      const b = this.buttons.pause
      b.up = paused ? 'btn_play' : 'btn_pause'
      b.down = paused ? 'btn_play_down' : 'btn_pause_down'
      b.img.setFrame(b.held ? b.down : b.up)
    }
    const shuffle = !boss && phase === 'playing'
    if (shuffle !== this.last.shuffle) {
      this.last.shuffle = shuffle
      this.buttons.shuffle.img.setVisible(shuffle)
    }
  }

  private syncPad() {
    const touch = this.controls.touchSeen
    if (touch !== this.last.touch) {
      this.last.touch = touch
      for (const a of ACTIONS) this.pad[a].img.setVisible(touch)
    }
    if (!touch) return
    for (const a of ACTIONS) {
      const held = this.controls.isDown(a)
      if (held === this.padHeld[a]) continue
      this.padHeld[a] = held
      this.pad[a].img.setFrame(held ? this.pad[a].down : this.pad[a].up)
    }
  }

  private syncBanner() {
    const { phase, paused } = this.state
    const key = paused ? 'paused' : phase
    if (key === this.last.phase) return
    this.last.phase = key
    this.dim.setVisible(paused)
    this.arrow.setVisible(key === 'levelComplete')
    for (const s of this.winStars) s.setVisible(key === 'won')
    if (key === 'won') for (const s of this.winStars) s.y = -Math.floor(Math.random() * this.scale.height)
    const text = key === 'paused' ? 'PAUSED' : key === 'dead' ? 'TRY AGAIN!' : key === 'won' ? 'YOU WIN!' : ''
    const tint = key === 'dead' ? 0xff9a8a : key === 'won' ? 0xffe066 : 0xffffff
    this.showBanner(text, tint)
  }

  private showBanner(text: string, tint: number) {
    this.tweens.killTweensOf(this.banner)
    this.banner.setVisible(text !== '')
    if (!text) return
    this.banner.setText(text).setTint(tint).setPosition(Math.floor(this.scale.width / 2), -20).setScale(1)
    this.tweens.add({ targets: this.banner, y: this.bannerY, duration: 700, ease: 'Bounce.easeOut' })
  }

  // ---- animation ----

  private animate(time: number, delta: number) {
    if (this.shakeMs > 0) {
      this.shakeMs -= delta
      const s = this.slots[this.state.nextIndex]
      if (s) s.x = this.slotX[this.state.nextIndex] + (this.shakeMs > 0 ? Math.round(Math.sin(this.shakeMs / 18) * 3) : 0)
    }
    if (this.arrow.visible) {
      this.arrow.x = this.arrowX + Math.round(Math.sin(time / 140) * 3)
      this.arrow.setAlpha(0.8 + 0.2 * Math.sin(time / 140))
    }
    if (this.last.phase === 'won') this.animateWinStars(time, delta)
  }

  private animateWinStars(time: number, delta: number) {
    const h = this.scale.height
    for (let i = 0; i < WIN_STARS; i++) {
      const s = this.winStars[i]
      let y = s.y + (this.winSpeed[i] * delta) / 1000
      if (y > h + 8) {
        y = -8
        this.winBaseX[i] = Math.floor(Math.random() * this.scale.width)
      }
      s.setPosition(this.winBaseX[i] + Math.round(Math.sin(time / 400 + i) * 6), y)
      s.setFrame(STAR_FRAMES[(Math.floor(time / 120) + i) % 4])
    }
  }

  // ---- events ----

  private onFxLetter(fx: FxLetter) {
    const i = fx.index
    const flyer = this.flyers[i]
    if (!flyer) return
    const slot = this.slotLetters[i]
    this.flying[i] = true
    slot.setVisible(false)
    this.tweens.killTweensOf(flyer)
    flyer
      .setText(fx.letter)
      .setPosition(Math.round(fx.x), Math.round(fx.y))
      .setScale(1.5)
      .setVisible(true)
    this.tweens.add({
      targets: flyer,
      x: slot.x,
      y: slot.y,
      scale: 1,
      duration: 500,
      ease: 'Quad.easeInOut',
      onComplete: () => this.landLetter(i),
    })
  }

  private landLetter(i: number) {
    this.flyers[i].setVisible(false)
    this.flying[i] = false
    const slot = this.slotLetters[i]
    slot.setVisible(i < this.state.nextIndex).setScale(1.6)
    this.tweens.add({ targets: slot, scale: 1, duration: 250, ease: 'Back.easeOut' })
    for (let k = 0; k < 6; k++) this.sparkle(slot.x, slot.y, (k / 6) * Math.PI * 2)
  }

  private sparkle(x: number, y: number, angle: number) {
    const s = this.sparkles[this.sparkleNext]
    this.sparkleNext = (this.sparkleNext + 1) % this.sparkles.length
    this.tweens.killTweensOf(s)
    s.setPosition(x, y).setAlpha(1).setVisible(true).setFrame(STAR_FRAMES[this.sparkleNext % 4])
    this.tweens.add({
      targets: s,
      x: x + Math.round(Math.cos(angle) * 18),
      y: y + Math.round(Math.sin(angle) * 14),
      alpha: 0,
      duration: 450,
      ease: 'Quad.easeOut',
      onComplete: () => s.setVisible(false),
    })
  }

  private onFxWrong() {
    this.shakeMs = SHAKE_MS
  }
}
