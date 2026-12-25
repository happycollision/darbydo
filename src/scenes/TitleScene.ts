import Phaser from 'phaser'
import { FONT, HERO_FRAME, SCENE, TEX } from '../config'
import { sfx } from '../audio/Sfx'
import { CHARACTER_ORDER, CHARACTERS } from '../data/characters'
import { THEMES, themeTex } from '../data/themes'
import type { CharacterKey, GameStart } from '../types'

const THEME = 'hills'
const SCROLL_SPEED = 12 // px/s of the nearest layer
const CARD_GAP = 4
const CARD_MAX_W = 112
const BIG_LETTER_SPACING = -2
/** Room a card leaves above its hero's feet: the tallest pose shown (Marvin, 53 px) plus a pixel. */
const HERO_ROOM = 54
const PANEL = 0x10183a
const PANEL_SELECTED = 0x2a3f8a
const BORDER = 0x4a5a8a
const BORDER_SELECTED = 0xffd23a

interface Card {
  key: CharacterKey
  fill: Phaser.GameObjects.Image
  border: Phaser.GameObjects.Image[]
  hero: Phaser.GameObjects.Sprite
  name: Phaser.GameObjects.BitmapText
  blurb: Phaser.GameObjects.BitmapText
  stars: Phaser.GameObjects.Image[]
}

export class TitleScene extends Phaser.Scene {
  private layers: { sprite: Phaser.GameObjects.TileSprite; factor: number }[] = []
  private ground!: Phaser.GameObjects.TileSprite
  private logo!: Phaser.GameObjects.Image
  private credit!: Phaser.GameObjects.BitmapText
  private cards: Card[] = []
  private selected = 0
  private starting = false
  private scroll = 0
  private logoY = 0

  constructor() {
    super(SCENE.title)
  }

  create() {
    this.layers = []
    this.cards = []
    this.starting = false
    this.scroll = 0
    this.createBackground()
    this.logo = this.add.image(0, 0, TEX.logo).setOrigin(0.5, 0)
    this.credit = this.add.bitmapText(0, 0, FONT.small, 'MUSIC BY DROZERIX').setTint(0xdfe8ff)
    CHARACTER_ORDER.forEach((key, i) => this.cards.push(this.createCard(key, i)))
    this.bindKeys()
    this.layout()
    this.select(1)
    this.scale.on('resize', this.layout, this)
    this.events.once('shutdown', () => this.scale.off('resize', this.layout, this))
  }

  update(_time: number, delta: number) {
    this.scroll += (SCROLL_SPEED * delta) / 1000
    for (const l of this.layers) l.sprite.tilePositionX = Math.round(this.scroll * l.factor)
    this.ground.tilePositionX = Math.round(this.scroll)
    this.logo.y = this.logoY + Math.round(Math.sin(this.time.now / 600) * 2)
  }

  private createBackground() {
    const theme = THEMES[THEME]
    const tex = themeTex(THEME)
    this.cameras.main.setBackgroundColor(theme.skyColor)
    theme.layers.forEach((layer, i) => {
      const sprite = this.add.tileSprite(0, 0, 0, 0, tex.layer(i)).setOrigin(0, 1).setScrollFactor(0)
      this.layers.push({ sprite, factor: layer.factor })
    })
    this.ground = this.add.tileSprite(0, 0, 0, 0, tex.ground).setOrigin(0, 1).setScrollFactor(0)
  }

  private createCard(key: CharacterKey, index: number): Card {
    const def = CHARACTERS[key]
    const fill = this.add.image(0, 0, TEX.ui, 'px').setOrigin(0).setAlpha(0.75)
    const border = [0, 1, 2, 3].map(() => this.add.image(0, 0, TEX.ui, 'px').setOrigin(0))
    const hero = this.add.sprite(0, 0, key, HERO_FRAME.idle).setOrigin(0.5, 1)
    const name = this.add.bitmapText(0, 0, FONT.big, def.name)
    const blurb = this.add.bitmapText(0, 0, FONT.small, def.blurb).setTint(0xcfd8f0)
    const stars = [1, 2, 3].map((n) => {
      const star = this.add.image(0, 0, TEX.ui, 'star_0').setOrigin(0)
      return n <= def.stars ? star : star.setTint(0x303850).setAlpha(0.7)
    })
    fill.setInteractive({ useHandCursor: true })
    fill.on('pointerover', () => this.select(index))
    fill.on('pointerdown', () => {
      this.select(index)
      this.choose()
    })
    return { key, fill, border, hero, name, blurb, stars }
  }

  private bindKeys() {
    const kb = this.input.keyboard
    if (!kb) return
    kb.on('keydown-LEFT', () => this.select((this.selected + CHARACTER_ORDER.length - 1) % CHARACTER_ORDER.length))
    kb.on('keydown-RIGHT', () => this.select((this.selected + 1) % CHARACTER_ORDER.length))
    kb.on('keydown-ENTER', () => this.choose())
    kb.on('keydown-SPACE', () => this.choose())
    ;['ONE', 'TWO', 'THREE'].forEach((k, i) =>
      kb.on(`keydown-${k}`, () => {
        this.select(i)
        this.choose()
      }),
    )
  }

  private layout() {
    const w = this.scale.width
    const h = this.scale.height
    for (const l of this.layers) l.sprite.setPosition(0, h).setSize(w, l.sprite.height)
    this.ground.setPosition(0, h).setSize(w, this.ground.height)

    this.credit.setPosition(Math.floor((w - this.credit.width) / 2), h - this.credit.height - 2)
    const cardBottom = this.credit.y - 3
    const cardW = Math.min(CARD_MAX_W, Math.floor((w - 8 - CARD_GAP * 2) / 3))
    const left = Math.floor((w - (cardW * 3 + CARD_GAP * 2)) / 2)
    let cardTop = cardBottom
    this.cards.forEach((card, i) => {
      cardTop = Math.min(cardTop, this.layoutCard(card, left + i * (cardW + CARD_GAP), cardBottom, cardW))
    })

    const shrink = Math.ceil(Math.max(this.logo.width / (w - 8), this.logo.height / (cardTop - 6), 1))
    this.logo.setScale(1 / shrink)
    const logoH = Math.ceil(this.logo.height / shrink)
    this.logoY = Math.max(2, Math.floor((cardTop - logoH) / 2))
    this.logo.setPosition(Math.floor(w / 2), this.logoY)
  }

  /** Lays a card out upward from its bottom edge; returns its top. */
  private layoutCard(card: Card, x: number, bottom: number, w: number): number {
    const cx = x + Math.floor(w / 2)
    const bigFits = card.name.text.length * (this.fontSize(FONT.big) + BIG_LETTER_SPACING) <= w - 4
    const font = bigFits ? FONT.big : FONT.smallOutline
    card.name.setFont(font, this.fontSize(font)).setLetterSpacing(bigFits ? BIG_LETTER_SPACING : 0)

    let y = bottom - 3 - card.blurb.height
    card.blurb.setPosition(cx - Math.floor(card.blurb.width / 2), y)
    y -= card.name.height + 1
    card.name.setPosition(cx - Math.floor(card.name.width / 2), y)
    y -= 1
    card.hero.setPosition(cx, y)
    const heroTop = y - HERO_ROOM
    const starW = this.textures.getFrame(TEX.ui, 'star_0').width
    const starH = this.textures.getFrame(TEX.ui, 'star_0').height
    const starsLeft = cx - Math.floor((starW * 3 + 2) / 2)
    card.stars.forEach((s, i) => s.setPosition(starsLeft + i * (starW + 1), heroTop - starH - 1))
    const top = heroTop - starH - 4

    const h = bottom - top
    card.fill.setPosition(x, top).setDisplaySize(w, h)
    const [t, b, l, r] = card.border
    t.setPosition(x, top).setDisplaySize(w, 1)
    b.setPosition(x, bottom - 1).setDisplaySize(w, 1)
    l.setPosition(x, top).setDisplaySize(1, h)
    r.setPosition(x + w - 1, top).setDisplaySize(1, h)
    return top
  }

  private fontSize(font: string): number {
    return this.cache.bitmapFont.get(font).data.size
  }

  private select(index: number) {
    if (this.starting) return
    this.selected = index
    this.cards.forEach((card, i) => {
      const on = i === index
      card.fill.setTint(on ? PANEL_SELECTED : PANEL)
      for (const b of card.border) b.setTint(on ? BORDER_SELECTED : BORDER)
      card.name.setTint(on ? 0xffffff : 0xb8c4e0)
      const anim = `${card.key}-${on ? 'run' : 'idle'}`
      if (this.anims.exists(anim)) card.hero.play(anim, true)
      else card.hero.stop().setFrame(on ? HERO_FRAME.run[0] : HERO_FRAME.idle)
    })
  }

  private choose() {
    sfx.unlock()
    if (this.starting) return
    const character = CHARACTER_ORDER[this.selected]
    this.select(this.selected)
    this.starting = true
    sfx.play('select')
    this.cameras.main.flash(250, 255, 255, 255)
    this.time.delayedCall(300, () => this.scene.start(SCENE.game, { character } satisfies GameStart))
  }
}
