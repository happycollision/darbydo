// The heads-up display. Port of src/scenes/HudScene.ts; keep the two side by side.
//
// Native differences: the HUD is a node of GameScene, laid out inside the safe area;
// the touch pad and corner buttons show only while `Controls.showsTouchButtons`; and
// a pause menu replaces the web game's "PAUSED" banner.

import SpriteKit

private enum HUD {
  static let M: CGFloat = 8 // distance from the safe-area edge (rounded iPad corners)
  static let HIT: CGFloat = 32 // touch size of the small buttons
  static let BTN_GAP: CGFloat = HIT - 22 + 2
  static let SLOT_GAP: CGFloat = 2
  static let PAD_GAP: CGFloat = 4
  static let JUMP_RAISE: CGFloat = 8
  static let PAD_ALPHA: CGFloat = 0.8
  static let WEAPON_BAR_W: CGFloat = 40
  static let WEAPON_BLINK_MS: Double = 3000
  static let WEAPON_BAR_TINT: [Weapon: UInt32] = [.slingshot: 0xe0943a, .blaster: 0x40e8ff]
  static let SHAKE_MS: Double = 320
  static let WIN_STARS = 24
  static let SPARKLES = 12
  static let STAR_FRAMES = ["star_0", "star_1", "star_2", "star_3"]
  static let ACTIONS: [Action] = [.left, .right, .shoot, .jump]
  /// How long a tapped corner button shows its pressed frame (the web game's key press time).
  static let BUTTON_DOWN_MS: Double = 120

  // Pause menu (native only). Panel colours match the title screen's cards.
  static let MENU_PAD: CGFloat = 6
  static let MENU_TITLE_GAP: CGFloat = 10
  static let MENU_ROW_GAP: CGFloat = 6
  static let MENU_MARKER_GAP: CGFloat = 4
  static let MENU_MARKER_BOB: Double = 2
  /// Least room between the panel and the safe-area edge.
  static let MENU_EDGE: CGFloat = 2
  static let MENU_FILL: UInt32 = 0x10183a // TitleScene PANEL
  static let MENU_FILL_ALPHA: CGFloat = 0.9
  static let MENU_BORDER: UInt32 = 0x4a5a8a // TitleScene BORDER
  static let MENU_TITLE_TINT: UInt32 = 0xffffff
  static let MENU_ITEM_TINT: UInt32 = 0xb8c4e0 // TitleScene unselected name
  static let MENU_SELECTED_TINT: UInt32 = 0xffd23a // TitleScene BORDER_SELECTED
}

private enum HUD_LAYER {
  static let pad: CGFloat = 0
  static let info: CGFloat = 10
  static let dim: CGFloat = 20
  static let banner: CGFloat = 30
  static let fly: CGFloat = 35
  static let menu: CGFloat = 38
  static let buttons: CGFloat = 40
}

private enum HudCmd: CaseIterable {
  case exit, reset, pause, shuffle

  var command: HudCommand {
    switch self {
    case .exit: return .exit
    case .reset: return .reset
    case .pause: return .pause
    case .shuffle: return .relocate
    }
  }
}

private enum HudMenuItem {
  case resume, restart, relocate, exit

  var label: String {
    switch self {
    case .resume: return "RESUME"
    case .restart: return "RESTART"
    case .relocate: return "MOVE ROBOTS"
    case .exit: return "EXIT"
    }
  }
}

/// Last values drawn; each starts out matching how its objects are created.
private struct HudLast {
  var nextIndex = -1
  var health = -1
  var weaponW: CGFloat = -1
  var weaponOn = false
  var weapon: Weapon = .acorn
  var bossHp = -1
  var bossShown = false
  var phase = ""
  var paused = false
  /// Nil until the first frame, so the first frame always applies it.
  var touch: Bool?
  /// [touch, paused, shuffle] the corner buttons were last shown for.
  var corners: [Bool] = []
}

private final class HudButton {
  let img: SKSpriteNode
  var up: String
  var down: String
  /// Milliseconds left showing the pressed frame after a tap.
  var downMs: Double = 0

  init(img: SKSpriteNode, up: String) {
    self.img = img
    self.up = up
    self.down = "\(up)_down"
  }
}

/// Drawn in screen coordinates above the world. Reads `HudState` every frame and never writes it.
final class Hud: SKNode {
  private let state: HudState
  private let onCommand: (HudCommand) -> Void
  private var metrics: ViewMetrics
  private let tweens = HudTweens()
  private var timeMs: Double = 0
  private let starTextures = HUD.STAR_FRAMES.map { Assets.ui($0) }

  private var slots: [SKSpriteNode] = []
  private var slotLetters: [BitmapText] = []
  private var flyers: [BitmapText] = []
  private var flying: [Bool] = []
  private var slotX: [CGFloat] = []
  private var slotY: CGFloat = 0
  private var shakeMs: Double = 0
  private var sparkles: [SKSpriteNode] = []
  private var sparkleNext = 0

  private var hearts: [SKSpriteNode] = []
  private var heartsY: CGFloat = 0
  private var heartsDirty = true
  private let weaponIcon = SKSpriteNode(texture: Assets.ui("icon_slingshot"))
  private let weaponBack = makeFill(.black, width: 1, height: 1)
  private let weaponBar = makeFill(.white, width: 1, height: 1)

  private let bossBack = makeFill(.black, width: 1, height: 1)
  private var bossCaps: [SKSpriteNode] = []
  private var bossTicks: [SKSpriteNode] = []

  private var buttons: [HudCmd: HudButton] = [:]
  private var pad: [Action: HudButton] = [:]
  /// Touch zones of the pad, set on `Controls` while the pad shows.
  private var padZones: [Action: Box] = [:]
  private var zonesOn: Bool?
  private var zonesDirty = true
  /// After the menu closes, the pad waits until every finger is up, so the tap
  /// that resumed does not also run, jump or shoot.
  private var zonesWaitForLift = false
  private let dim = makeFill(SKColor(hex: 0x0a0a28), width: 1, height: 1)
  private let banner = BitmapText(.big)
  private var bannerY: CGFloat = 0
  private let arrow = SKSpriteNode(texture: Assets.ui("arrow_right"))
  private var arrowX: CGFloat = 0
  private var winStars: [SKSpriteNode] = []
  private var winSpeed: [CGFloat] = []
  private var winBaseX: [CGFloat] = []
  /// Unrounded star heights; the nodes sit on whole pixels.
  private var winY: [CGFloat] = []

  private let menu = SKNode()
  private let menuFill = makeFill(SKColor(hex: HUD.MENU_FILL), width: 1, height: 1)
  private var menuBorder: [SKSpriteNode] = []
  private let menuTitle = BitmapText(.big, "PAUSED")
  private let menuMarker = SKSpriteNode(texture: Assets.ui("arrow_right"))
  private var menuItems: [HudMenuItem] = []
  private var menuTexts: [BitmapText] = []
  private var menuFont: Font?
  /// Tap areas of the items, in screen pixels.
  private var menuRows: [Box] = []
  private var menuSel = 0
  private var menuOpen = false
  private var menuMarkerX: CGFloat = 0
  private var menuMarkerY: CGFloat = 0

  private var last = HudLast()
  private var padHeld: [Action: Bool] = [:]

  init(state: HudState, metrics: ViewMetrics, onCommand: @escaping (HudCommand) -> Void) {
    self.state = state
    self.onCommand = onCommand
    self.metrics = metrics
    super.init()
    zPosition = DEPTH.hud
    createSlots()
    createHearts()
    createWeaponTimer()
    createBossBar()
    createButtons()
    createPad()
    createBanners()
    createMenu()
    layout(metrics)
  }

  required init?(coder: NSCoder) {
    fatalError("Hud is created in code only")
  }

  /// Redraw what changed, and run the pause menu while `state.paused`.
  func update(dt: TimeInterval) {
    let ms = dt * 1000
    timeMs += ms
    let touch = Controls.shared.showsTouchButtons
    syncSlots()
    syncHearts()
    syncWeaponTimer()
    syncBoss()
    syncButtons(touch, ms)
    syncPad(touch)
    syncZones(touch)
    syncBanner()
    tweens.update(ms)
    animate(ms)
    // Last: choosing an item may tear the level and this HUD down.
    _ = syncMenu()
  }

  // MARK: Creation

  /// Adds a frame of the ui atlas at depth `z`, with its origin at the top-left.
  private func addImage(_ frame: String, _ z: CGFloat) -> SKSpriteNode {
    let image = SKSpriteNode(texture: Assets.ui(frame))
    image.setOrigin(0, 0)
    image.zPosition = z
    addChild(image)
    return image
  }

  /// Phaser's default centre origin, moved to a whole pixel for odd-sized art.
  private func centerOrigin(_ sprite: SKSpriteNode) {
    let size = sprite.size
    sprite.setOrigin(floor(size.width / 2) / size.width, floor(size.height / 2) / size.height)
  }

  private func createSlots() {
    // HudState.letters never changes, so unlike the web HUD the slots are made once.
    let letters = state.boss != nil ? [] : state.letters
    last.nextIndex = -1
    slots = letters.map { _ in addImage("slot", HUD_LAYER.info) }
    slotLetters = letters.map { letter in
      let text = BitmapText(.big, letter)
      text.setOrigin(0.5, 0.5)
      text.zPosition = HUD_LAYER.info + 1
      text.isHidden = true
      addChild(text)
      return text
    }
    flyers = letters.map { letter in
      let text = BitmapText(.big, letter)
      text.setOrigin(0.5, 0.5)
      text.zPosition = HUD_LAYER.fly
      text.isHidden = true
      addChild(text)
      return text
    }
    flying = letters.map { _ in false }
    slotX = letters.map { _ in 0 }
    for _ in 0..<HUD.SPARKLES {
      let sparkle = SKSpriteNode(texture: starTextures[0])
      centerOrigin(sparkle)
      sparkle.zPosition = HUD_LAYER.fly + 1
      sparkle.isHidden = true
      addChild(sparkle)
      sparkles.append(sparkle)
    }
  }

  private func createHearts() {
    for _ in 0..<COMBAT.maxHealth {
      let heart = SKSpriteNode(texture: Assets.ui("heart_full"))
      centerOrigin(heart)
      heart.zPosition = HUD_LAYER.info
      heart.isHidden = true
      addChild(heart)
      hearts.append(heart)
    }
  }

  private func createWeaponTimer() {
    weaponIcon.setOrigin(0, 0)
    weaponIcon.zPosition = HUD_LAYER.info + 1
    addChild(weaponIcon)
    weaponBack.alpha = 0.6
    weaponBack.zPosition = HUD_LAYER.info
    addChild(weaponBack)
    weaponBar.zPosition = HUD_LAYER.info + 1
    addChild(weaponBar)
    setWeaponTimerVisible(false)
    weaponBack.isHidden = true
  }

  private func createBossBar() {
    bossBack.zPosition = HUD_LAYER.info
    addChild(bossBack)
    bossCaps = [0, 1].map { i in
      let cap = addImage("hp_cap", HUD_LAYER.info)
      if i == 1 {
        // Phaser's setFlipY flips inside the frame; flipping about the bottom edge
        // keeps the node's position at the cap's top-left.
        cap.setOrigin(0, 1)
        cap.yScale = -1
      }
      return cap
    }
    for _ in 0..<COMBAT.bossHp {
      bossTicks.append(addImage("hp_tick", HUD_LAYER.info + 1))
    }
    setBossVisible(false)
  }

  private func createButtons() {
    let frames: [(HudCmd, String)] = [(.exit, "btn_exit"), (.reset, "btn_reset"), (.pause, "btn_pause"), (.shuffle, "btn_shuffle")]
    for (cmd, up) in frames {
      let img = addImage(up, HUD_LAYER.buttons)
      img.isHidden = true
      buttons[cmd] = HudButton(img: img, up: up)
    }
  }

  private func createPad() {
    for a in HUD.ACTIONS {
      let up = "btn_\(padName(a))"
      let img = addImage(up, HUD_LAYER.pad)
      img.alpha = HUD.PAD_ALPHA
      img.isHidden = true
      pad[a] = HudButton(img: img, up: up)
      padHeld[a] = false
    }
  }

  private func padName(_ a: Action) -> String {
    switch a {
    case .left: return "left"
    case .right: return "right"
    case .jump: return "jump"
    default: return "shoot"
    }
  }

  private func createBanners() {
    dim.alpha = 0.5
    dim.zPosition = HUD_LAYER.dim
    dim.isHidden = true
    addChild(dim)
    banner.setOrigin(0.5, 0.5)
    banner.zPosition = HUD_LAYER.banner
    banner.isHidden = true
    addChild(banner)
    arrow.setOrigin(0, 0)
    arrow.setScale(2)
    arrow.zPosition = HUD_LAYER.banner
    arrow.isHidden = true
    addChild(arrow)
    for i in 0..<HUD.WIN_STARS {
      let star = SKSpriteNode(texture: starTextures[i % 4])
      centerOrigin(star)
      star.setScale(i % 3 == 0 ? 2 : 1)
      star.zPosition = HUD_LAYER.banner
      star.isHidden = true
      addChild(star)
      winStars.append(star)
      winSpeed.append(25 + CGFloat.random(in: 0..<45))
      winBaseX.append(0)
      winY.append(0)
    }
  }

  private func createMenu() {
    menu.zPosition = HUD_LAYER.menu
    menu.isHidden = true
    addChild(menu)
    menuFill.alpha = HUD.MENU_FILL_ALPHA
    menuFill.zPosition = 0
    menu.addChild(menuFill)
    menuBorder = (0..<4).map { _ in
      let line = makeFill(SKColor(hex: HUD.MENU_BORDER), width: 1, height: 1)
      line.zPosition = 1
      menu.addChild(line)
      return line
    }
    menuTitle.setOrigin(0.5, 0)
    menuTitle.tint = SKColor(hex: HUD.MENU_TITLE_TINT)
    menuTitle.zPosition = 2
    menu.addChild(menuTitle)
    menuMarker.setOrigin(0, 0)
    menuMarker.zPosition = 2
    menu.addChild(menuMarker)
  }

  // MARK: Layout

  /// Re-lay out for a new view size or safe area.
  func layout(_ metrics: ViewMetrics) {
    self.metrics = metrics
    let w = metrics.width
    let h = metrics.height
    // Everything but full-screen layers is laid out inside the safe area.
    let left = metrics.safeLeft
    let right = w - metrics.safeRight
    let top = metrics.safeTop
    let areaW = right - left
    let small = Assets.ui("btn_exit").size()
    let slot = Assets.ui("slot").size()
    let heart = Assets.ui("heart_full").size()

    let n = CGFloat(slots.count)
    let slotsW = n * slot.width + max(0, n - 1) * HUD.SLOT_GAP
    let heartsW = CGFloat(COMBAT.maxHealth) * (heart.width + 1)
    let rowW = max(slotsW, heartsW)
    let sideW = HUD.M + small.width * 2 + HUD.BTN_GAP + 4
    let stacked = floor((areaW - rowW) / 2) < sideW
    let step = small.width + HUD.BTN_GAP
    let second: (dx: CGFloat, dy: CGFloat) = stacked ? (0, step) : (step, 0)
    buttons[.exit]!.img.place(left + HUD.M, top + HUD.M)
    buttons[.reset]!.img.place(left + HUD.M + second.dx, top + HUD.M + second.dy)
    buttons[.pause]!.img.place(right - HUD.M - small.width, top + HUD.M)
    buttons[.shuffle]!.img.place(right - HUD.M - small.width - second.dx, top + HUD.M + second.dy)
    let buttonsBottom = top + HUD.M + second.dy + small.height + floor((HUD.HIT - small.height) / 2)

    slotY = top + 4
    let slotsLeft = left + floor((areaW - slotsW) / 2)
    for (i, s) in slots.enumerated() {
      slotX[i] = slotsLeft + CGFloat(i) * (slot.width + HUD.SLOT_GAP)
      s.place(slotX[i], slotY)
      slotLetters[i].place(slotX[i] + floor(slot.width / 2), slotY + floor(slot.height / 2))
    }
    heartsY = n > 0 ? slotY + slot.height + 3 : top + HUD.M
    heartsDirty = true
    layoutWeaponTimer()
    layoutBossBar(buttonsBottom)
    layoutPad(buttonsBottom)

    dim.place(0, 0)
    dim.size = CGSize(width: w, height: h)
    bannerY = floor(h * 0.4)
    tweens.killTweensOf(banner)
    banner.place(centerX, bannerY)
    banner.setScale(1)
    let arrowSize = Assets.ui("arrow_right").size().width * 2 // drawn at scale 2
    arrowX = right - HUD.M - arrowSize - 3
    arrow.place(arrowX, floor((h - arrowSize) / 2))
    for i in 0..<HUD.WIN_STARS { winBaseX[i] = floor(CGFloat.random(in: 0..<w)) }
    layoutMenu()
  }

  /// Horizontal centre of the safe area.
  private var centerX: CGFloat {
    metrics.safeLeft + floor((metrics.width - metrics.safeLeft - metrics.safeRight) / 2)
  }

  private func layoutWeaponTimer() {
    let heart = Assets.ui("heart_full").size()
    let icon = weaponIcon.size
    let y = heartsY + heart.height + 4
    let left = centerX - floor((icon.width + 3 + HUD.WEAPON_BAR_W + 2) / 2)
    weaponIcon.place(left, y)
    let barX = left + icon.width + 3
    let barY = y + floor((icon.height - 6) / 2)
    weaponBack.place(barX, barY)
    weaponBack.size = CGSize(width: HUD.WEAPON_BAR_W + 2, height: 6)
    weaponBar.place(barX + 1, barY + 1)
    last.weaponW = -1
  }

  private func layoutBossBar(_ top: CGFloat) {
    let cap = Assets.ui("hp_cap").size()
    let tick = Assets.ui("hp_tick").size()
    let tickStep = tick.height + 1
    let x = metrics.width - metrics.safeRight - HUD.M - cap.width
    let y = top + 6
    let inner = CGFloat(COMBAT.bossHp) * tickStep + 1
    bossCaps[0].place(x, y)
    bossBack.place(x, y + cap.height)
    bossBack.size = CGSize(width: cap.width, height: inner)
    for (i, t) in bossTicks.enumerated() {
      t.place(x + floor((cap.width - tick.width) / 2), y + cap.height + 1 + CGFloat(COMBAT.bossHp - 1 - i) * tickStep)
    }
    bossCaps[1].place(x, y + cap.height + inner)
  }

  private func layoutPad(_ buttonsBottom: CGFloat) {
    let w = metrics.width
    let h = metrics.height
    let left = metrics.safeLeft
    let right = w - metrics.safeRight
    let big = Assets.ui("btn_left").size()
    let y = h - metrics.safeBottom - HUD.M - big.height
    pad[.left]!.img.place(left + HUD.M, y)
    pad[.right]!.img.place(left + HUD.M + big.width + HUD.PAD_GAP, y)
    pad[.jump]!.img.place(right - HUD.M - big.width, y - HUD.JUMP_RAISE)
    pad[.shoot]!.img.place(right - HUD.M - big.width * 2 - HUD.PAD_GAP, y)

    // The zones reach the screen edges, outside the safe area too.
    let top = max(floor(h * 0.4), buttonsBottom + 8)
    let zoneH = h - top
    let half = centerX
    let splitL = left + HUD.M + big.width + floor(HUD.PAD_GAP / 2)
    let splitR = right - HUD.M - big.width - floor(HUD.PAD_GAP / 2)
    padZones = [
      .left: Box(x: 0, y: top, w: splitL, h: zoneH),
      .right: Box(x: splitL, y: top, w: half - splitL, h: zoneH),
      .shoot: Box(x: half, y: top, w: splitR - half, h: zoneH),
      .jump: Box(x: splitR, y: top, w: w - splitR, h: zoneH),
    ]
    zonesDirty = true
  }

  private func layoutMenu() {
    menuItems = state.boss == nil ? [.resume, .restart, .relocate, .exit] : [.resume, .restart, .exit]
    menuSel = min(menuSel, menuItems.count - 1)
    let left = metrics.safeLeft
    let top = metrics.safeTop
    let areaW = metrics.width - metrics.safeLeft - metrics.safeRight
    let areaH = metrics.height - metrics.safeTop - metrics.safeBottom
    let marker = menuMarker.size
    let count = CGFloat(menuItems.count)
    let longest = CGFloat(menuItems.map { $0.label.count }.max() ?? 0)

    // Rows are at least tall enough for the marker.
    func rowGap(_ font: Font) -> CGFloat {
      max(HUD.MENU_ROW_GAP, marker.height + 2 - font.cell)
    }
    func panelSize(_ font: Font) -> CGSize {
      let itemsW = longest * font.cell + 2 * (marker.width + HUD.MENU_MARKER_GAP)
      let width = max(self.menuTitle.textWidth, itemsW) + 2 * HUD.MENU_PAD
      let height = HUD.MENU_PAD * 2 + self.menuTitle.textHeight + HUD.MENU_TITLE_GAP
        + count * font.cell + (count - 1) * rowGap(font)
      return CGSize(width: width, height: height)
    }
    // The big font reads best from a couch; the small one is the fallback for tight views.
    let bigSize = panelSize(.big)
    let fitsBig = bigSize.width <= areaW - 2 * HUD.MENU_EDGE && bigSize.height <= areaH - 2 * HUD.MENU_EDGE
    let font: Font = fitsBig ? .big : .smallOutline
    let size = fitsBig ? bigSize : panelSize(.smallOutline)
    let gap = rowGap(font)

    if font != menuFont || menuTexts.count != menuItems.count {
      menuFont = font
      for text in menuTexts { text.removeFromParent() }
      menuTexts = menuItems.map { item in
        let text = BitmapText(font, item.label)
        text.setOrigin(0.5, 0)
        text.zPosition = 2
        menu.addChild(text)
        return text
      }
    } else {
      for (i, item) in menuItems.enumerated() { menuTexts[i].text = item.label }
    }

    let x = left + floor((areaW - size.width) / 2)
    let y = top + floor((areaH - size.height) / 2)
    let cx = x + floor(size.width / 2)
    menuFill.place(x, y)
    menuFill.size = size
    menuBorder[0].place(x, y)
    menuBorder[0].size = CGSize(width: size.width, height: 1)
    menuBorder[1].place(x, y + size.height - 1)
    menuBorder[1].size = CGSize(width: size.width, height: 1)
    menuBorder[2].place(x, y)
    menuBorder[2].size = CGSize(width: 1, height: size.height)
    menuBorder[3].place(x + size.width - 1, y)
    menuBorder[3].size = CGSize(width: 1, height: size.height)
    menuTitle.place(cx, y + HUD.MENU_PAD)

    var rowY = y + HUD.MENU_PAD + menuTitle.textHeight + HUD.MENU_TITLE_GAP
    menuRows = []
    for text in menuTexts {
      text.place(cx, rowY)
      menuRows.append(Box(x: x, y: rowY - floor(gap / 2), w: size.width, h: font.cell + gap))
      rowY += font.cell + gap
    }
    highlightMenu()
  }

  // MARK: Per-frame sync, each redraws only on change

  private func syncSlots() {
    let next = state.nextIndex
    if next == last.nextIndex { return }
    if next < last.nextIndex { for i in flying.indices { flying[i] = false } }
    last.nextIndex = next
    for (i, s) in slots.enumerated() {
      s.texture = Assets.ui(i == next ? "slot_next" : "slot")
      s.place(slotX[i], slotY)
      slotLetters[i].isHidden = !(i < next && !flying[i])
      slotLetters[i].setScale(1)
    }
  }

  private func syncHearts() {
    let health = min(state.health, COMBAT.maxHealth)
    let shown = last.health
    if health == shown && !heartsDirty { return }
    let animate = shown >= 0 && health != shown
    heartsDirty = false
    last.health = health
    let full = Assets.ui("heart_full")
    let empty = Assets.ui("heart_empty")
    for i in 0..<COMBAT.maxHealth {
      let heart = hearts[i]
      tweens.killTweensOf(heart)
      heart.setScale(1)
      heart.alpha = 1
      heart.texture = full
      heart.place(heartX(i, health), heartsY + floor(full.size().height / 2))
      heart.isHidden = !(i < health)
      if animate && i >= shown && i < health {
        heart.setScale(0)
        tweens.add(
          heart, duration: 300, delay: Double(i - shown) * 60, ease: HudEase.backOut,
          apply: { v in heart.setScale(CGFloat(v)) })
      } else if animate && i >= health && i < shown {
        heart.isHidden = false
        heart.texture = empty
        tweens.add(
          heart, duration: 450, ease: HudEase.quadOut,
          apply: { v in
            heart.setScale(CGFloat(1 + v))
            heart.alpha = CGFloat(1 - v)
          },
          complete: { heart.isHidden = true })
      }
    }
  }

  private func heartX(_ i: Int, _ count: Int) -> CGFloat {
    let heartW = Assets.ui("heart_full").size().width
    let step = heartW + 1
    let width = CGFloat(max(1, count)) * step - 1
    let areaW = metrics.width - metrics.safeLeft - metrics.safeRight
    return metrics.safeLeft + floor((areaW - width) / 2) + CGFloat(i) * step + floor(heartW / 2)
  }

  private func syncWeaponTimer() {
    let weapon = state.weapon
    let ms = state.weaponMsLeft
    if weapon != last.weapon {
      last.weapon = weapon
      if weapon != .acorn {
        weaponIcon.texture = Assets.ui("icon_\(weapon.rawValue)")
        weaponBar.color = SKColor(hex: HUD.WEAPON_BAR_TINT[weapon] ?? 0xffffff)
      }
    }
    let active = ms > 0
    let on = active && (ms > HUD.WEAPON_BLINK_MS || Int(floor(ms / 150)) % 2 == 0)
    if active == weaponBack.isHidden { weaponBack.isHidden = !active }
    if on != last.weaponOn {
      last.weaponOn = on
      setWeaponTimerVisible(on)
    }
    let width = max(1, ceil(HUD.WEAPON_BAR_W * CGFloat(ms / COMBAT.weaponMs)))
    if active && width != last.weaponW {
      last.weaponW = width
      weaponBar.size = CGSize(width: width, height: 4)
    }
  }

  private func setWeaponTimerVisible(_ on: Bool) {
    weaponIcon.isHidden = !on
    weaponBar.isHidden = !on
  }

  private func syncBoss() {
    let boss = state.boss
    let shown = boss?.visible ?? false
    if shown != last.bossShown {
      last.bossShown = shown
      setBossVisible(shown)
    }
    guard let boss, boss.hp != last.bossHp else { return }
    last.bossHp = boss.hp
    let filled = boss.max > 0 ? Int((Double(boss.hp) / Double(boss.max) * Double(COMBAT.bossHp)).rounded()) : 0
    let tick = Assets.ui("hp_tick")
    let empty = Assets.ui("hp_tick_empty")
    for (i, t) in bossTicks.enumerated() { t.texture = i < filled ? tick : empty }
  }

  private func setBossVisible(_ on: Bool) {
    bossBack.isHidden = !on
    for c in bossCaps { c.isHidden = !on }
    for t in bossTicks { t.isHidden = !on }
  }

  private func syncButtons(_ touch: Bool, _ ms: Double) {
    let paused = state.paused
    if paused != last.paused {
      last.paused = paused
      let b = buttons[.pause]!
      b.up = paused ? "btn_play" : "btn_pause"
      b.down = paused ? "btn_play_down" : "btn_pause_down"
      b.img.texture = Assets.ui(b.downMs > 0 ? b.down : b.up)
    }
    // Only on-screen while the touch buttons show. While the menu is open it offers
    // exit, reset and relocate itself, so only the resume button stays.
    let shuffle = state.boss == nil && state.phase == .playing
    let corners = [touch, paused, shuffle]
    if corners != last.corners {
      last.corners = corners
      buttons[.exit]!.img.isHidden = !(touch && !paused)
      buttons[.reset]!.img.isHidden = !(touch && !paused)
      buttons[.pause]!.img.isHidden = !touch
      buttons[.shuffle]!.img.isHidden = !(touch && !paused && shuffle)
    }
    for b in buttons.values where b.downMs > 0 {
      b.downMs -= ms
      if b.downMs <= 0 { b.img.texture = Assets.ui(b.up) }
    }
  }

  private func syncPad(_ touch: Bool) {
    if touch != last.touch {
      last.touch = touch
      for a in HUD.ACTIONS { pad[a]!.img.isHidden = !touch }
    }
    if !touch { return }
    for a in HUD.ACTIONS {
      let held = Controls.shared.isDown(a)
      if held == padHeld[a] { continue }
      padHeld[a] = held
      let b = pad[a]!
      b.img.texture = Assets.ui(held ? b.down : b.up)
    }
  }

  /// The pad's zones are live while it shows and the game is not paused.
  private func syncZones(_ touch: Bool) {
    let open = touch && !state.paused
    if !open {
      zonesWaitForLift = state.paused
    } else if zonesWaitForLift && Controls.shared.touch.points.isEmpty {
      zonesWaitForLift = false
    }
    let on = open && !zonesWaitForLift
    if on == zonesOn && !(on && zonesDirty) { return }
    zonesOn = on
    zonesDirty = false
    Controls.shared.touch.zones = on ? padZones : [:]
  }

  private func phaseKey(_ phase: GamePhase) -> String {
    switch phase {
    case .playing: return "playing"
    case .levelComplete: return "levelComplete"
    case .won: return "won"
    case .dead: return "dead"
    }
  }

  private func syncBanner() {
    let paused = state.paused
    let key = paused ? "paused" : phaseKey(state.phase)
    if key == last.phase { return }
    last.phase = key
    dim.isHidden = !paused
    arrow.isHidden = key != "levelComplete"
    for s in winStars { s.isHidden = key != "won" }
    if key == "won" {
      for i in winY.indices { winY[i] = -floor(CGFloat.random(in: 0..<metrics.height)) }
    }
    // The pause menu has its own "PAUSED" title, so pausing shows no banner.
    let text = key == "dead" ? "TRY AGAIN!" : key == "won" ? "YOU WIN!" : ""
    let tint: UInt32 = key == "dead" ? 0xff9a8a : key == "won" ? 0xffe066 : 0xffffff
    showBanner(text, tint)
  }

  private func showBanner(_ text: String, _ tint: UInt32) {
    tweens.killTweensOf(banner)
    banner.isHidden = text.isEmpty
    if text.isEmpty { return }
    banner.text = text
    banner.tint = SKColor(hex: tint)
    let x = centerX
    let from: CGFloat = -20
    let to = bannerY
    banner.place(x, from)
    banner.setScale(1)
    let node = banner
    tweens.add(
      node, duration: 700, ease: HudEase.bounceOut,
      apply: { v in node.place(x, from + (to - from) * CGFloat(v)) })
  }

  // MARK: Animation

  private func animate(_ ms: Double) {
    if shakeMs > 0 {
      shakeMs -= ms
      let i = state.nextIndex
      if i >= 0 && i < slots.count {
        let dx = shakeMs > 0 ? CGFloat(sin(shakeMs / 18) * 3).rounded() : 0
        slots[i].place(slotX[i] + dx, slotY)
      }
    }
    if !arrow.isHidden {
      let wave = sin(timeMs / 140)
      arrow.place(arrowX + CGFloat(wave * 3).rounded(), arrow.gy)
      arrow.alpha = CGFloat(0.8 + 0.2 * wave)
    }
    if last.phase == "won" { animateWinStars(ms) }
    if menuOpen {
      menuMarker.place(menuMarkerX + CGFloat(sin(timeMs / 140) * HUD.MENU_MARKER_BOB).rounded(), menuMarkerY)
    }
  }

  private func animateWinStars(_ ms: Double) {
    let h = metrics.height
    for i in 0..<HUD.WIN_STARS {
      var y = winY[i] + winSpeed[i] * CGFloat(ms) / 1000
      if y > h + 8 {
        y = -8
        winBaseX[i] = floor(CGFloat.random(in: 0..<metrics.width))
      }
      winY[i] = y
      let s = winStars[i]
      s.place(winBaseX[i] + CGFloat(sin(timeMs / 400 + Double(i)) * 6).rounded(), y)
      s.texture = starTextures[(Int(floor(timeMs / 120)) + i) % 4]
    }
  }

  // MARK: Pause menu (native only)

  /// Returns true when an item was chosen; the HUD may be gone after that.
  private func syncMenu() -> Bool {
    let open = state.paused
    if open != menuOpen {
      menuOpen = open
      menu.isHidden = !open
      if open {
        menuSel = 0
        layoutMenu()
      }
    }
    guard open, !menuItems.isEmpty else { return false }
    let c = Controls.shared
    if c.justPressed(.up) {
      moveMenu(-1)
    } else if c.justPressed(.down) {
      moveMenu(1)
    }
    if c.justConfirmed {
      chooseMenu(menuSel)
      return true
    }
    return false
  }

  private func moveMenu(_ by: Int) {
    let n = menuItems.count
    menuSel = ((menuSel + by) % n + n) % n
    Sfx.play(.select)
    highlightMenu()
  }

  private func highlightMenu() {
    for (i, text) in menuTexts.enumerated() {
      text.tint = SKColor(hex: i == menuSel ? HUD.MENU_SELECTED_TINT : HUD.MENU_ITEM_TINT)
    }
    guard menuSel >= 0 && menuSel < menuTexts.count else { return }
    let text = menuTexts[menuSel]
    let marker = menuMarker.size
    menuMarkerX = text.gx - (text.textWidth / 2).rounded() - HUD.MENU_MARKER_GAP - marker.width
    menuMarkerY = text.gy + floor((text.textHeight - marker.height) / 2)
    menuMarker.place(menuMarkerX, menuMarkerY)
  }

  /// Pause is a toggle in GameScene, so resuming sends `.pause`.
  private func chooseMenu(_ index: Int) {
    guard index >= 0 && index < menuItems.count else { return }
    switch menuItems[index] {
    case .resume:
      onCommand(.pause)
    case .restart:
      onCommand(.reset)
    case .relocate:
      // Resume first: GameScene ignores relocate while paused, as the web game does.
      onCommand(.pause)
      onCommand(.relocate)
    case .exit:
      onCommand(.exit)
    }
  }

  // MARK: Events

  /// A correct letter was hit: fly it from its screen position to its slot.
  func flyLetter(_ fx: FxLetter) {
    let i = fx.index
    guard i >= 0 && i < flyers.count else { return }
    let flyer = flyers[i]
    let slot = slotLetters[i]
    flying[i] = true
    slot.isHidden = true
    tweens.killTweensOf(flyer)
    flyer.text = fx.letter
    flyer.place(fx.x.rounded(), fx.y.rounded())
    flyer.setScale(1.5)
    flyer.isHidden = false
    let fromX = flyer.gx
    let fromY = flyer.gy
    let toX = slot.gx
    let toY = slot.gy
    tweens.add(
      flyer, duration: 500, ease: HudEase.quadInOut,
      apply: { v in
        let t = CGFloat(v)
        flyer.place(fromX + (toX - fromX) * t, fromY + (toY - fromY) * t)
        flyer.setScale(1.5 - 0.5 * t)
      },
      complete: { [weak self] in self?.landLetter(i) })
  }

  private func landLetter(_ i: Int) {
    flyers[i].isHidden = true
    flying[i] = false
    let slot = slotLetters[i]
    slot.isHidden = !(i < state.nextIndex)
    slot.setScale(1.6)
    tweens.add(slot, duration: 250, ease: HudEase.backOut, apply: { v in slot.setScale(1.6 - 0.6 * CGFloat(v)) })
    for k in 0..<6 { sparkle(slot.gx, slot.gy, Double(k) / 6 * Double.pi * 2) }
  }

  private func sparkle(_ x: CGFloat, _ y: CGFloat, _ angle: Double) {
    let s = sparkles[sparkleNext]
    sparkleNext = (sparkleNext + 1) % sparkles.count
    tweens.killTweensOf(s)
    s.place(x, y)
    s.alpha = 1
    s.isHidden = false
    s.texture = starTextures[sparkleNext % 4]
    let toX = x + CGFloat(cos(angle) * 18).rounded()
    let toY = y + CGFloat(sin(angle) * 14).rounded()
    tweens.add(
      s, duration: 450, ease: HudEase.quadOut,
      apply: { v in
        let t = CGFloat(v)
        s.place(x + (toX - x) * t, y + (toY - y) * t)
        s.alpha = 1 - t
      },
      complete: { s.isHidden = true })
  }

  /// A wrong letter was hit: nudge the wanted slot.
  func wrongLetter() {
    shakeMs = HUD.SHAKE_MS
  }

  /// A finger went down at this screen point (game pixels, y down).
  /// True when the tap pressed a corner button or landed on the open menu.
  func tapBegan(_ x: CGFloat, _ y: CGFloat) -> Bool {
    if menuOpen {
      for (i, row) in menuRows.enumerated() where row.contains(x, y) {
        chooseMenu(i)
        return true
      }
    }
    for cmd in HudCmd.allCases {
      let b = buttons[cmd]!
      if b.img.isHidden { continue }
      let size = b.img.size
      let pad = floor((HUD.HIT - size.width) / 2)
      let area = Box(x: b.img.gx - pad, y: b.img.gy - pad, w: size.width + pad * 2, h: size.height + pad * 2)
      if !area.contains(x, y) { continue }
      b.downMs = HUD.BUTTON_DOWN_MS
      b.img.texture = Assets.ui(b.down)
      onCommand(cmd.command)
      return true
    }
    return menuOpen
  }
}
