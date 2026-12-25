// The title screen. Port of src/scenes/TitleScene.ts; keep the two side by side.
//
// Native differences: everything but the background sits inside the safe area; a card
// is chosen by a tap, or by left/right and jump or shoot on any controller, remote or
// keyboard; and the web game's number keys and mouse hover are not ported.

import SpriteKit

private enum TITLE {
  static let THEME: ThemeKey = .hills
  static let SCROLL_SPEED: CGFloat = 12 // px/s of the nearest layer
  static let CARD_GAP: CGFloat = 4
  static let CARD_MAX_W: CGFloat = 112
  static let BIG_LETTER_SPACING: CGFloat = -2
  /// Room a card leaves above its hero's feet: the tallest pose shown (Marvin, 53 px) plus a pixel.
  static let HERO_ROOM: CGFloat = 54
  static let PANEL: UInt32 = 0x10183a
  static let PANEL_SELECTED: UInt32 = 0x2a3f8a
  static let BORDER: UInt32 = 0x4a5a8a
  static let BORDER_SELECTED: UInt32 = 0xffd23a
  /// The web game's `cameras.main.flash(250, 255, 255, 255)` and the delay before the level starts.
  static let FLASH_MS: Double = 250
  static let START_DELAY_MS: Double = 300
}

/// zPosition of the title's layers, in the web game's creation order.
private enum TITLE_DEPTH {
  static let ground: CGFloat = 10 // parallax layers below it at 0, 1, 2...
  static let logo: CGFloat = 20
  static let cardFill: CGFloat = 30
  static let cardBorder: CGFloat = 31
  static let cardContent: CGFloat = 32
  static let flash: CGFloat = 100
}

/// A horizontally repeating strip of one texture, the native form of a Phaser
/// `TileSprite` with its origin at the bottom-left.
private final class TitleTileRow: SKNode {
  private let texture: SKTexture
  private let tileW: CGFloat
  private var tiles: [SKSpriteNode] = []

  /// Like Phaser's `tilePositionX`: how far the texture is scrolled left, in whole pixels.
  var tilePositionX: CGFloat = 0 {
    didSet { if tilePositionX != oldValue { placeTiles() } }
  }

  init(_ texture: SKTexture) {
    self.texture = texture
    self.tileW = max(1, texture.size().width)
    super.init()
  }

  required init?(coder: NSCoder) {
    fatalError("TitleTileRow is created in code only")
  }

  /// Covers at least `width` px from the node's position.
  func setWidth(_ width: CGFloat) {
    let count = Int(ceil(width / tileW)) + 1
    while tiles.count < count {
      let tile = SKSpriteNode(texture: texture)
      tile.setOrigin(0, 1)
      addChild(tile)
      tiles.append(tile)
    }
    while tiles.count > count {
      tiles.removeLast().removeFromParent()
    }
    placeTiles()
  }

  private func placeTiles() {
    var offset = tilePositionX.truncatingRemainder(dividingBy: tileW)
    if offset < 0 { offset += tileW }
    for (i, tile) in tiles.enumerated() {
      tile.place(CGFloat(i) * tileW - offset, 0)
    }
  }
}

/// One line of bitmap text with letter spacing, like Phaser's `setLetterSpacing`.
/// Its origin is the top-left.
private final class TitleSpacedText: SKNode {
  let text: String
  private(set) var font: Font
  private var spacing: CGFloat = 0
  private var glyphs: [BitmapText] = []

  var tint: SKColor? {
    didSet { for glyph in glyphs { glyph.tint = tint } }
  }

  /// Width as Phaser measures it: the last glyph gets no spacing after it.
  var width: CGFloat {
    let n = CGFloat(text.count)
    return n == 0 ? 0 : n * font.cell + (n - 1) * spacing
  }

  var height: CGFloat { font.cell }

  init(_ font: Font, _ text: String) {
    self.font = font
    self.text = text
    super.init()
    rebuild()
  }

  required init?(coder: NSCoder) {
    fatalError("TitleSpacedText is created in code only")
  }

  /// Phaser's `setFont(font)` plus `setLetterSpacing(spacing)`.
  func setFont(_ font: Font, spacing: CGFloat) {
    if font == self.font && spacing == self.spacing { return }
    self.font = font
    self.spacing = spacing
    rebuild()
  }

  private func rebuild() {
    for glyph in glyphs { glyph.removeFromParent() }
    glyphs = text.enumerated().map { pair -> BitmapText in
      let i = pair.offset
      let glyph = BitmapText(font, String(pair.element))
      glyph.tint = tint
      // Later letters overlap earlier ones with negative spacing, as Phaser draws them.
      glyph.zPosition = CGFloat(i) * 0.01
      glyph.place(CGFloat(i) * (font.cell + spacing), 0)
      addChild(glyph)
      return glyph
    }
  }
}

private final class TitleCard {
  let key: CharacterKey
  let fill: SKSpriteNode
  let border: [SKSpriteNode]
  let hero: Sprite
  let name: TitleSpacedText
  let blurb: BitmapText
  let stars: [SKSpriteNode]
  /// Tap area, in screen pixels.
  var box = Box(x: 0, y: 0, w: 0, h: 0)

  init(
    key: CharacterKey, fill: SKSpriteNode, border: [SKSpriteNode], hero: Sprite, name: TitleSpacedText,
    blurb: BitmapText, stars: [SKSpriteNode]
  ) {
    self.key = key
    self.fill = fill
    self.border = border
    self.hero = hero
    self.name = name
    self.blurb = blurb
    self.stars = stars
  }
}

final class TitleScene: PixelScene {
  private var layers: [(sprite: TitleTileRow, factor: CGFloat)] = []
  private let ground = TitleTileRow(Assets.ground(TITLE.THEME))
  private let logo = SKSpriteNode(texture: Assets.logo)
  private let credit = BitmapText(.small, "MUSIC BY DROZERIX")
  private let flash = makeFill(.white, width: 1, height: 1)
  private var cards: [TitleCard] = []
  private var selected = 0
  private var starting = false
  private var scroll: CGFloat = 0
  private var logoX: CGFloat = 0
  private var logoY: CGFloat = 0
  private var timeMs: Double = 0
  private var flashMs: Double = 0
  /// Milliseconds until the chosen hero's level starts; nil until a card is chosen.
  private var startInMs: Double?

  override init(metrics: ViewMetrics) {
    super.init(metrics: metrics)
    // The touch pad belongs to levels; a tap on the title must not press jump or shoot.
    Controls.shared.touch.zones = [:]
    createBackground()
    logo.setOrigin(0.5, 0)
    logo.zPosition = TITLE_DEPTH.logo
    addChild(logo)
    credit.tint = SKColor(hex: 0xdfe8ff)
    credit.zPosition = TITLE_DEPTH.logo
    addChild(credit)
    for (i, key) in CHARACTER_ORDER.enumerated() { cards.append(createCard(key, i)) }
    flash.zPosition = TITLE_DEPTH.flash
    flash.isHidden = true
    addChild(flash)
    layout()
    select(1)
  }

  required init?(coder: NSCoder) {
    fatalError("scenes are created in code only")
  }

  override func layoutChanged() {
    layout()
  }

  override func tick(dt: TimeInterval) {
    let ms = dt * 1000
    timeMs += ms
    scroll += TITLE.SCROLL_SPEED * CGFloat(dt)
    for l in layers { l.sprite.tilePositionX = (scroll * l.factor).rounded() }
    ground.tilePositionX = scroll.rounded()
    logo.place(logoX, logoY + CGFloat(sin(timeMs / 600) * 2).rounded())

    if flashMs > 0 {
      flashMs -= ms
      flash.alpha = CGFloat(max(0, flashMs / TITLE.FLASH_MS))
      flash.isHidden = flashMs <= 0
    }
    if let wait = startInMs {
      let left = wait - ms
      startInMs = left
      if left <= 0 {
        startInMs = nil
        router?.startGame(GameStart(character: CHARACTER_ORDER[selected]))
      }
      return
    }

    let controls = Controls.shared
    let count = CHARACTER_ORDER.count
    if controls.justPressed(.left) {
      select((selected + count - 1) % count)
    } else if controls.justPressed(.right) {
      select((selected + 1) % count)
    }
    if controls.justConfirmed { choose() }
  }

  /// A tap on a card picks that hero and starts.
  override func tapBegan(_ x: CGFloat, _ y: CGFloat) -> Bool {
    for (i, card) in cards.enumerated() where card.box.contains(x, y) {
      select(i)
      choose()
      return true
    }
    return false
  }

  private func createBackground() {
    let theme = THEMES[TITLE.THEME]!
    backgroundColor = SKColor(css: theme.skyColor)
    for (i, layer) in theme.layers.enumerated() {
      let sprite = TitleTileRow(Assets.layer(TITLE.THEME, i))
      sprite.zPosition = CGFloat(i)
      addChild(sprite)
      layers.append((sprite: sprite, factor: layer.factor))
    }
    ground.zPosition = TITLE_DEPTH.ground
    addChild(ground)
  }

  private func createCard(_ key: CharacterKey, _ index: Int) -> TitleCard {
    let def = CHARACTERS[key]!
    let fill = makeFill(SKColor(hex: TITLE.PANEL), width: 1, height: 1)
    fill.alpha = 0.75
    fill.zPosition = TITLE_DEPTH.cardFill
    addChild(fill)
    let border = (0..<4).map { (_: Int) -> SKSpriteNode in
      let line = makeFill(SKColor(hex: TITLE.BORDER), width: 1, height: 1)
      line.zPosition = TITLE_DEPTH.cardBorder
      addChild(line)
      return line
    }
    let hero = Sprite(Assets.frame(key.rawValue, HERO_FRAME.idle))
    hero.setOrigin(0.5, 1)
    hero.zPosition = TITLE_DEPTH.cardContent
    addChild(hero)
    let name = TitleSpacedText(.big, def.name)
    name.zPosition = TITLE_DEPTH.cardContent
    addChild(name)
    let blurb = BitmapText(.small, def.blurb)
    blurb.tint = SKColor(hex: 0xcfd8f0)
    blurb.zPosition = TITLE_DEPTH.cardContent
    addChild(blurb)
    let stars = (1...3).map { (n: Int) -> SKSpriteNode in
      let star = SKSpriteNode(texture: Assets.ui("star_0"))
      star.setOrigin(0, 0)
      star.zPosition = TITLE_DEPTH.cardContent
      if n > def.stars {
        star.setTint(SKColor(hex: 0x303850))
        star.alpha = 0.7
      }
      addChild(star)
      return star
    }
    return TitleCard(key: key, fill: fill, border: border, hero: hero, name: name, blurb: blurb, stars: stars)
  }

  private func layout() {
    let w = viewW
    let h = viewH
    // The background fills the whole view; everything else stays inside the safe area.
    let left = metrics.safeLeft
    let areaW = w - metrics.safeLeft - metrics.safeRight
    let top = metrics.safeTop
    let bottom = h - metrics.safeBottom
    for l in layers {
      l.sprite.place(0, h)
      l.sprite.setWidth(w)
    }
    ground.place(0, h)
    ground.setWidth(w)
    flash.place(0, 0)
    flash.size = CGSize(width: w, height: h)

    credit.place(left + floor((areaW - credit.textWidth) / 2), bottom - credit.textHeight - 2)
    let cardBottom = credit.gy - 3
    let cardW = min(TITLE.CARD_MAX_W, floor((areaW - 8 - TITLE.CARD_GAP * 2) / 3))
    let cardsLeft = left + floor((areaW - (cardW * 3 + TITLE.CARD_GAP * 2)) / 2)
    var cardTop = cardBottom
    for (i, card) in cards.enumerated() {
      cardTop = min(cardTop, layoutCard(card, cardsLeft + CGFloat(i) * (cardW + TITLE.CARD_GAP), cardBottom, cardW))
    }

    // The web game shrinks the logo by a whole factor when it does not fit; within the
    // VIEW limits it always fits at full size, and art is never scaled down here.
    let logoH = logo.size.height
    logoY = max(top + 2, top + floor((cardTop - top - logoH) / 2))
    logoX = left + floor(areaW / 2)
    logo.place(logoX, logoY)
  }

  /// Lays a card out upward from its bottom edge; returns its top.
  private func layoutCard(_ card: TitleCard, _ x: CGFloat, _ bottom: CGFloat, _ w: CGFloat) -> CGFloat {
    let cx = x + floor(w / 2)
    let bigFits = CGFloat(card.name.text.count) * (Font.big.cell + TITLE.BIG_LETTER_SPACING) <= w - 4
    card.name.setFont(bigFits ? .big : .smallOutline, spacing: bigFits ? TITLE.BIG_LETTER_SPACING : 0)

    var y = bottom - 3 - card.blurb.textHeight
    card.blurb.place(cx - floor(card.blurb.textWidth / 2), y)
    y -= card.name.height + 1
    card.name.place(cx - floor(card.name.width / 2), y)
    y -= 1
    card.hero.place(cx, y)
    let heroTop = y - TITLE.HERO_ROOM
    let star = Assets.ui("star_0").size()
    let starsLeft = cx - floor((star.width * 3 + 2) / 2)
    for (i, s) in card.stars.enumerated() {
      s.place(starsLeft + CGFloat(i) * (star.width + 1), heroTop - star.height - 1)
    }
    let top = heroTop - star.height - 4

    let h = bottom - top
    card.fill.place(x, top)
    card.fill.size = CGSize(width: w, height: h)
    card.border[0].place(x, top)
    card.border[0].size = CGSize(width: w, height: 1)
    card.border[1].place(x, bottom - 1)
    card.border[1].size = CGSize(width: w, height: 1)
    card.border[2].place(x, top)
    card.border[2].size = CGSize(width: 1, height: h)
    card.border[3].place(x + w - 1, top)
    card.border[3].size = CGSize(width: 1, height: h)
    card.box = Box(x: x, y: top, w: w, h: h)
    return top
  }

  private func select(_ index: Int) {
    if starting { return }
    selected = index
    for (i, card) in cards.enumerated() {
      let on = i == index
      card.fill.color = SKColor(hex: on ? TITLE.PANEL_SELECTED : TITLE.PANEL)
      for b in card.border { b.color = SKColor(hex: on ? TITLE.BORDER_SELECTED : TITLE.BORDER) }
      card.name.tint = SKColor(hex: on ? 0xffffff : 0xb8c4e0)
      card.hero.play("\(card.key.rawValue)-\(on ? "run" : "idle")")
    }
  }

  private func choose() {
    if starting { return }
    select(selected)
    starting = true
    Sfx.play(.select)
    flashMs = TITLE.FLASH_MS
    flash.alpha = 1
    flash.isHidden = false
    startInMs = TITLE.START_DELAY_MS
  }
}
