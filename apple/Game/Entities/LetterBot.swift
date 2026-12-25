// Floating letter robots: placement, orbit, random warned shots, retaliation, relocation.
// Port of src/entities/LetterBot.ts.

import SpriteKit

/// The letter on the bot's cream screen: the plain 8x8 font at 2x (a solid 14x14 glyph; the outlined big font
/// turns into a blob when tinted dark). x/y place the glyph's top-left relative to the bot centre. Tune with the art.
let BOT_LETTER = (font: Font.small, scale: CGFloat(2), x: CGFloat(-8), y: CGFloat(-5), tint: UInt32(0x1a1c2c))
/// Hit box around the bot centre.
private let BOT_HIT = (w: CGFloat(42), h: CGFloat(44))
private let SHAKE_MS: Double = 350
private let ANGRY_MS: Double = 600
/// 'low' bots float no higher than this (about 60 px above the ground).
private let LOW_TOP_Y: CGFloat = GROUND_Y - 60
/// Extra height a jump from the ground comfortably adds to the shot.
private let GROUND_JUMP_REACH: CGFloat = 40
/// 'ground' bots hover at the standing shot height, but never lower than this above the ground.
private let GROUND_BOT_MIN_UP: CGFloat = 22
/// A platform counts for reach when it is this close horizontally.
private let SHOT_RANGE_X: CGFloat = 150
private let FIRST_MIN_X: CGFloat = 110
private let LAST_MAX_X: CGFloat = WORLD_W - 220
private let ZONE_MARGIN: CGFloat = 20
private let HOVER_ACTION = "hover"

enum BotState {
  case idle, warn, angry
}

final class LetterBot {
  let sprite: SKSpriteNode
  let label: BitmapText
  let letter: String
  let index: Int
  private let radius: CGFloat
  private let radPerMs: CGFloat
  var alive = true
  var ox: CGFloat = 0
  var oy: CGFloat = 0
  private var angle = CGFloat.random(in: 0..<1) * .pi * 2
  private(set) var state: BotState = .idle
  var stateUntil: Double = 0
  var cooldownUntil: Double = 0
  private var shakeUntil: Double = 0
  /// The sprite's whole-pixel position, as Phaser's `sprite.x`/`sprite.y`.
  private(set) var x: CGFloat = 0
  private(set) var y: CGFloat = 0

  init(parent: SKNode, letter: String, index: Int, radius: CGFloat, radPerMs: CGFloat) {
    self.letter = letter
    self.index = index
    self.radius = radius
    self.radPerMs = radPerMs
    sprite = SKSpriteNode(texture: Assets.frame(TEX.letterbot, BOT_FRAME.hoverA))
    label = BitmapText(BOT_LETTER.font, letter)
    sprite.zPosition = DEPTH.bot
    parent.addChild(sprite)
    label.setScale(BOT_LETTER.scale)
    label.tint = SKColor(hex: BOT_LETTER.tint)
    label.zPosition = DEPTH.bot + 1
    parent.addChild(label)
    playHover()
  }

  /// `play({ key: 'bot-hover', startFrame: index % 2 })`.
  private func playHover() {
    let def = Anims.get("bot-hover")
    let start = index % def.frames.count
    let frames = Array(def.frames[start...] + def.frames[..<start])
    sprite.removeAction(forKey: HOVER_ACTION)
    sprite.texture = frames[0]
    sprite.run(.repeatForever(.animate(with: frames, timePerFrame: 1 / def.fps)), withKey: HOVER_ACTION)
  }

  func contains(_ px: CGFloat, _ py: CGFloat) -> Bool {
    abs(px - x) <= BOT_HIT.w / 2 && abs(py - y) <= BOT_HIT.h / 2
  }

  func place(_ x: CGFloat, _ y: CGFloat) {
    ox = x
    oy = y
    step(now: 0, dt: 0)
  }

  func shake(now: Double) {
    shakeUntil = now + SHAKE_MS
  }

  func setState(_ state: BotState, until: Double) {
    self.state = state
    stateUntil = until
    if state == .idle {
      playHover()
    } else {
      sprite.removeAction(forKey: HOVER_ACTION)
      sprite.texture = Assets.frame(TEX.letterbot, state == .warn ? BOT_FRAME.warn : BOT_FRAME.angry)
    }
  }

  /// `dt` in milliseconds.
  func step(now: Double, dt: Double) {
    angle += radPerMs * CGFloat(dt)
    var px = ox + cos(angle) * radius
    let py = oy + sin(angle) * radius * 0.6
    if now < shakeUntil { px += CGFloat(sin(now * 0.08)) * 3 }
    x = px.rounded()
    y = py.rounded()
    sprite.place(x, y)
    label.place(x + BOT_LETTER.x, y + BOT_LETTER.y)
  }

  func hide() {
    alive = false
    sprite.isHidden = true
    sprite.removeAction(forKey: HOVER_ACTION)
    label.isHidden = true
  }
}

/// All letter bots of a level: placement, motion, random shots and retaliation.
final class LetterBots {
  let bots: [LetterBot]
  private let rules: BotRules
  /// How far above the hero's feet a shot flies.
  private let shotUp: CGFloat
  private let surfaces: [Surface]
  private let fx: Fx
  private let enemyBullets: Bullets

  init(parent: SKNode, letters: [String], rules: BotRules, shotUp: CGFloat, surfaces: [Surface], fx: Fx, enemyBullets: Bullets) {
    self.rules = rules
    self.shotUp = shotUp
    self.surfaces = surfaces
    self.fx = fx
    self.enemyBullets = enemyBullets
    let radPerMs = rules.orbitDegPerSec * .pi / 180 / 1000
    bots = letters.enumerated().map { i, l in
      LetterBot(parent: parent, letter: l, index: i, radius: rules.orbitRadius, radPerMs: radPerMs)
    }
    scatter(bots, firstAlone: true)
  }

  /// `dt` in milliseconds.
  func update(now: Double, dt: Double, cam: Camera, targetX: CGFloat, targetY: CGFloat) {
    for bot in bots where bot.alive {
      bot.step(now: now, dt: dt)
      if bot.state != .idle && now >= bot.stateUntil {
        if bot.state == .warn {
          fireAt(bot, targetX, targetY, COMBAT.enemyRandomBulletSpeed)
          bot.cooldownUntil = now + COMBAT.randomShotCooldownMs
        }
        bot.setState(.idle, until: 0)
      }
      if rules.randomShots && bot.state == .idle && now >= bot.cooldownUntil && onScreen(bot, cam) {
        if Double.random(in: 0..<1) < dt / COMBAT.randomShotCooldownMs {
          bot.setState(.warn, until: now + COMBAT.randomShotWarnMs)
          Sfx.play(.warn)
        }
      }
    }
  }

  func hitAt(_ x: CGFloat, _ y: CGFloat) -> LetterBot? {
    bots.first { $0.alive && $0.contains(x, y) }
  }

  func pop(_ bot: LetterBot) {
    fx.play("poof", bot.x, bot.y)
    bot.hide()
  }

  func retaliate(_ bot: LetterBot, _ response: WrongResponse, now: Double, targetX: CGFloat, targetY: CGFloat) {
    if response == .shake {
      bot.shake(now: now)
      return
    }
    bot.setState(.angry, until: now + ANGRY_MS)
    bot.cooldownUntil = now + COMBAT.randomShotCooldownMs
    if response == .horizontal {
      fire(bot, targetX < bot.x ? -COMBAT.enemyBulletSpeed : COMBAT.enemyBulletSpeed, 0)
    } else {
      fireAt(bot, targetX, targetY, COMBAT.enemyBulletSpeed)
    }
  }

  func relocate() {
    let remaining = bots.filter { $0.alive }
    for b in remaining { fx.play("poof", b.x, b.y) }
    scatter(remaining, firstAlone: false)
    for b in remaining { fx.play("poof", b.x, b.y) }
  }

  private func fireAt(_ bot: LetterBot, _ tx: CGFloat, _ ty: CGFloat, _ speed: CGFloat) {
    let a = atan2(ty - bot.y, tx - bot.x)
    fire(bot, cos(a) * speed, sin(a) * speed)
  }

  private func fire(_ bot: LetterBot, _ vx: CGFloat, _ vy: CGFloat) {
    if enemyBullets.fire(bot.x, bot.y, vx, vy, "bullet-enemy", anim: true) != nil { Sfx.play(.botShoot) }
  }

  /// Spreads bots over equal zones in shuffled order; with `firstAlone`, bot 0 gets the first third to itself.
  private func scatter(_ bots: [LetterBot], firstAlone: Bool) {
    if bots.isEmpty { return }
    var rest = bots
    var from = FIRST_MIN_X
    if firstAlone {
      placeIn(bots[0], FIRST_MIN_X, WORLD_W / 3)
      rest = Array(bots.dropFirst())
      from = WORLD_W / 3
    }
    let zoneW = (LAST_MAX_X - from) / CGFloat(max(1, rest.count))
    let order = shuffledNotSorted(rest.count)
    for (i, bot) in rest.enumerated() {
      placeIn(bot, from + CGFloat(order[i]) * zoneW, from + CGFloat(order[i] + 1) * zoneW)
    }
  }

  private func placeIn(_ bot: LetterBot, _ left: CGFloat, _ right: CGFloat) {
    let r = rules.orbitRadius
    let x = phaserBetween((left + ZONE_MARGIN + r).rounded(.up), (right - ZONE_MARGIN - r).rounded(.down))
    bot.place(x, pickY(x))
    bot.setState(.idle, until: 0)
  }

  private func pickY(_ x: CGFloat) -> CGFloat {
    let v = rules.orbitRadius * 0.6
    let standShotY = GROUND_Y - shotUp
    let bottom = standShotY + 2 - v
    if rules.height == .ground { return min(standShotY, GROUND_Y - GROUND_BOT_MIN_UP) }
    var top = LOW_TOP_Y
    if rules.height == .any {
      top = GROUND_Y - shotUp - GROUND_JUMP_REACH
      for s in surfaces {
        if s.right < x - SHOT_RANGE_X || s.left > x + SHOT_RANGE_X { continue }
        top = min(top, s.y - shotUp)
      }
    }
    top += v
    return top >= bottom ? ((top + bottom) / 2).rounded() : phaserBetween(top.rounded(.up), bottom.rounded(.down))
  }
}

private func onScreen(_ bot: LetterBot, _ cam: Camera) -> Bool {
  bot.x > cam.scrollX + 8 && bot.x < cam.scrollX + cam.width - 8
}

/// A random permutation of 0..n-1 that is not 0,1,2.. (when n > 1).
private func shuffledNotSorted(_ n: Int) -> [Int] {
  var order = Array(0..<n)
  if n < 2 { return order }
  repeat {
    order.shuffle()
  } while order.enumerated().allSatisfy({ $0.offset == $0.element })
  return order
}
