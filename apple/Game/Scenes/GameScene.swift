// One level: builds the world, runs the update loop, shooting per weapon, the weapon timer,
// hit checks, pickups, damage, gate, win and death, pause, reset, exit and relocate.
// Owns `HudState`. Port of src/scenes/GameScene.ts.
//
// Every world object lives under `worldNode`, which is placed at minus the camera scroll.
// The parallax layers and the win stars are fixed to the screen. Gameplay timing runs on
// `clock`, a game clock in milliseconds that stops while paused.

import SpriteKit

private let START_X: CGFloat = 40
private let MAX_FRAME_MS: Double = 50
/// Camera deadzone as fractions of the view width.
private let CAM_ZONE = (left: CGFloat(0.35), right: CGFloat(0.5))
private let DEATH_RESTART_MS: Double = 1500
private let WIN_EXIT_DELAY_MS: Double = 2000
/// From the boss's last hit to the win (an inline 1500 in GameScene.ts).
private let BOSS_COMPLETE_MS: Double = 1500
/// The camera fade into the gate (an inline 300 in GameScene.ts).
private let GATE_FADE_MS: Double = 300
private let ENEMY_BULLET_HALF: CGFloat = 3
private let PLAYER_BULLET_POOL = COMBAT.maxPlayerBullets - 1 + COMBAT.slingshotAngles.count
private let ENEMY_BULLET_POOL = 12
private let SHAKE = (hurt: (ms: 140.0, k: CGFloat(0.012)), bossHit: (ms: 60.0, k: CGFloat(0.004)))
/// The win screen's falling stars (the web game's particle emitter).
private let STARS = (y: CGFloat(-8), speedY: (min: CGFloat(30), max: CGFloat(70)), speedX: (min: CGFloat(-10), max: CGFloat(10)),
                     lifespanMs: 6000.0, frequencyMs: 90.0)
private let STAR_FRAMES = ["star_0", "star_1", "star_2", "star_3"]
/// Arcade physics' fixed step, in seconds.
private let PHYSICS_STEP: Double = 1.0 / 60
/// A frame this close to a whole step still takes the step, so 60 Hz frames that run a
/// hair short do not alternate between zero and two steps. The accumulator may go slightly negative.
private let PHYSICS_SLACK: Double = 0.002

/// What the web game reads from `cameras.main`: scroll and view size in game pixels.
struct Camera {
  var scrollX: CGFloat
  var scrollY: CGFloat
  var width: CGFloat
  var height: CGFloat
}

/// `Phaser.Math.Between`: a random whole number from `lo` to `hi`, inclusive.
func phaserBetween(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
  (CGFloat.random(in: 0..<1) * (hi - lo + 1) + lo).rounded(.down)
}

/// `Phaser.Math.Wrap`.
func phaserWrap(_ value: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
  let range = hi - lo
  return lo + ((value - lo).truncatingRemainder(dividingBy: range) + range).truncatingRemainder(dividingBy: range)
}

/// JavaScript's `Math.round` (halves round up, also for negative numbers).
func jsRound(_ x: CGFloat) -> CGFloat {
  (x + 0.5).rounded(.down)
}

private final class Star {
  let sprite: SKSpriteNode
  var x: CGFloat = 0
  var y: CGFloat = 0
  var vx: CGFloat = 0
  var vy: CGFloat = 0
  var dieAt: Double = 0
  var alive = false

  init(sprite: SKSpriteNode) {
    self.sprite = sprite
  }
}

final class GameScene: PixelScene {
  private let character: CharacterDef
  private let levelIndex: Int
  private let startHealth: Int
  private let state: HudState
  private let worldNode = SKNode()
  private let starsNode = SKNode()
  private var hud: Hud!
  private var level: Level!
  private var parallax: Parallax!
  private var fx: Fx!
  private var player: Player!
  private var shots: Bullets!
  private var enemyShots: Bullets!
  private var bots: LetterBots?
  private var boss: Boss?
  private var pickups: [Pickup] = []
  private var fade: SKSpriteNode!
  private var stars: [Star] = []
  private var starsOn = false
  private var nextStarAt: Double = 0
  private var clock: Double = 0
  private var physicsTime: Double = 0
  private var wonAt: Double = 0
  private var leaving = false
  private var nextLaserAt: Double = 0
  private var scrollX: CGFloat = 0
  private var scrollY: CGFloat = 0
  private var shakeUntil: Double = 0
  private var shakeK: CGFloat = 0
  /// The web game's `time.delayedCall`s and the gate fade, on the game clock.
  private var restartAt: Double?
  private var bossCompleteAt: Double?
  private var fadeStartedAt: Double?
  /// Set once this scene has asked the router for another scene; nothing runs after that.
  private var finished = false

  init(metrics: ViewMetrics, start: GameStart) {
    let character = CHARACTERS[start.character]!
    self.character = character
    let levelIndex = clamp(start.level, 0, character.levels.count - 1)
    self.levelIndex = levelIndex
    startHealth = start.health
    let isBoss = character.levels[levelIndex].boss
    state = HudState(
      character: character.key,
      letters: isBoss ? [] : character.name.map { String($0) },
      health: start.health,
      boss: isBoss ? BossBar(hp: COMBAT.bossHp, max: COMBAT.bossHp, visible: false) : nil,
      level: levelIndex,
      levelCount: character.levels.count
    )
    super.init(metrics: metrics)
    create()
  }

  required init?(coder: NSCoder) {
    fatalError("scenes are created in code only")
  }

  private func create() {
    let levelDef = character.levels[levelIndex]
    let theme = levelDef.theme
    let isBoss = levelDef.boss

    addChild(worldNode)
    parallax = Parallax(scene: self, theme: theme)
    let isLast = levelIndex == character.levels.count - 1
    level = Level(parent: worldNode, theme: theme, layout: platformLayout(character.platforms, theme), hasGate: !isLast)
    fx = Fx(parent: worldNode)
    shots = Bullets(parent: worldNode, size: PLAYER_BULLET_POOL)
    enemyShots = Bullets(parent: worldNode, size: ENEMY_BULLET_POOL)
    player = Player(parent: worldNode, x: START_X, character: character)

    if isBoss {
      boss = Boss(parent: worldNode, fx: fx)
    } else {
      bots = LetterBots(
        parent: worldNode, letters: state.letters, rules: character.bots, shotUp: character.muzzle[.acorn]!.up,
        surfaces: level.surfaces, fx: fx, enemyBullets: enemyShots)
    }
    pickups = spawnPickups(parent: worldNode, canJump: character.bots.height != .ground, surfaces: level.surfaces, withWeapons: !isBoss)

    starsNode.zPosition = DEPTH.fx
    addChild(starsNode)
    fade = makeFill(.black, width: viewW, height: viewH)
    fade.zPosition = DEPTH.hud - 1
    fade.alpha = 0
    fade.isHidden = true
    addChild(fade)

    hud = Hud(state: state, metrics: metrics) { [weak self] command in self?.handle(command) }
    addChild(hud)

    applyDevOptions()
    layout()
    Music.play(levelDef.music)
  }

  private static var devOptionsApplied = false

  /// The launch-argument test hooks (`-weapon`, `-spell`, `-at`); `-health` arrives through GameStart.
  /// They set up the first level started only, so the next level and restarts play normally.
  private func applyDevOptions() {
    if Self.devOptionsApplied { return }
    Self.devOptionsApplied = true
    let dev = DevOptions.shared
    if let x = dev.startX { player.setStartX(CGFloat(x)) }
    if let weapon = dev.weapon, weapon != .acorn { setWeapon(weapon) }
    if dev.spell > 0, let bots {
      let n = min(dev.spell, state.letters.count)
      for bot in bots.bots where bot.index < n { bot.hide() }
      state.nextIndex = n
      if n >= state.letters.count { complete() }
    }
  }

  // MARK: Frame

  override func tick(dt: TimeInterval) {
    if finished { return }
    let wasPaused = state.paused
    if Controls.shared.justPressed(.pause) && state.phase == .playing { togglePause() }
    hud.update(dt: dt)
    if finished || wasPaused || state.paused { return }

    let dtMs = min(dt * 1000, MAX_FRAME_MS)
    clock += dtMs
    let now = clock
    let s = CGFloat(dtMs / 1000)
    stepPhysics(dtMs / 1000)

    let cam = mainCamera
    let p = state.phase
    let active = p == .playing || p == .levelComplete
    let controls = Controls.shared

    player.update(now: now, controls: controls, canMove: active && !leaving)
    if p == .playing { updateShooting(now) }
    shots.update(dt: s, cam: cam)
    enemyShots.update(dt: s, cam: cam)
    bots?.update(now: now, dt: dtMs, cam: cam, targetX: player.x, targetY: player.body.centerY)
    updateBoss(now, s, cam)
    for pk in pickups where !pk.taken { pk.update(now: now) }
    checkHits(now)
    checkPickups()
    tickWeapon(dtMs)
    checkGate()
    if p == .won && now - wonAt > WIN_EXIT_DELAY_MS && (controls.justPressed(.shoot) || controls.justPressed(.jump)) {
      exit()
      return
    }
    runTimers(now)
    if finished { return }
    followCamera()
    parallax.update(dt: s, scrollX: scrollX)
    updateStars(now, s)
    applyCamera()
  }

  /// Arcade physics, stepped at a fixed 1/60 s: gravity, motion and the colliders.
  private func stepPhysics(_ seconds: Double) {
    physicsTime += seconds
    while physicsTime >= PHYSICS_STEP - PHYSICS_SLACK {
      physicsTime -= PHYSICS_STEP
      player.physicsStep(CGFloat(PHYSICS_STEP), level: level)
      boss?.physicsStep(CGFloat(PHYSICS_STEP), level: level)
    }
  }

  private func runTimers(_ now: Double) {
    if let at = restartAt, now >= at {
      restartAt = nil
      restartLevel(levelIndex, COMBAT.startHealth)
      return
    }
    if let at = bossCompleteAt, now >= at {
      bossCompleteAt = nil
      complete()
    }
    if let at = fadeStartedAt {
      let t = clamp((now - at) / GATE_FADE_MS, 0, 1)
      fade.isHidden = false
      fade.alpha = CGFloat(t)
      if t >= 1 {
        fadeStartedAt = nil
        restartLevel(levelIndex + 1, state.health)
      }
    }
  }

  // MARK: Commands

  private func handle(_ command: HudCommand) {
    if finished { return }
    switch command {
    case .pause: togglePause()
    case .reset: reset()
    case .exit: exit()
    case .relocate: relocate()
    }
  }

  override func tapBegan(_ x: CGFloat, _ y: CGFloat) -> Bool {
    if finished { return false }
    return hud.tapBegan(x, y)
  }

  // MARK: Camera

  override func layoutChanged() {
    hud.layout(metrics)
    layout()
  }

  private func layout() {
    scrollY = WORLD_H - viewH
    parallax.resize(width: viewW, height: viewH)
    fade.size = CGSize(width: viewW, height: viewH)
    followCamera()
    parallax.update(dt: 0, scrollX: scrollX)
    applyCamera()
  }

  private var mainCamera: Camera {
    Camera(scrollX: scrollX, scrollY: scrollY, width: viewW, height: viewH)
  }

  private func followCamera() {
    let x = player.x
    var scroll = scrollX
    if x > scroll + viewW * CAM_ZONE.right {
      scroll = x - viewW * CAM_ZONE.right
    } else if x < scroll + viewW * CAM_ZONE.left {
      scroll = x - viewW * CAM_ZONE.left
    }
    scrollX = jsRound(clamp(scroll, 0, WORLD_W - viewW))
    scrollY = WORLD_H - viewH
  }

  /// Places the world at minus the scroll, plus the camera shake. The shake moves everything
  /// the web game's main camera draws (world, parallax, win stars) but not the HUD.
  private func applyCamera() {
    var ox: CGFloat = 0
    var oy: CGFloat = 0
    if clock < shakeUntil {
      ox = jsRound(CGFloat.random(in: 0..<1) * shakeK * viewW * 2 - shakeK * viewW)
      oy = jsRound(CGFloat.random(in: 0..<1) * shakeK * viewH * 2 - shakeK * viewH)
    }
    worldNode.place(-scrollX + ox, -scrollY + oy)
    parallax.root.place(ox, oy)
    starsNode.place(ox, oy)
  }

  /// `cameras.main.shake`: ignored while a shake is still running, as in Phaser.
  private func shake(_ ms: Double, _ k: CGFloat) {
    if clock < shakeUntil { return }
    shakeUntil = clock + ms
    shakeK = k
  }

  // MARK: Shooting

  /// One shot per press; the blaster also repeats while the button is held.
  private func updateShooting(_ now: Double) {
    let c = Controls.shared
    let repeats = state.weapon == .blaster && c.isDown(.shoot) && now >= nextLaserAt
    if c.justPressed(.shoot) || repeats { shoot(now) }
  }

  private func shoot(_ now: Double) {
    if shots.alive >= COMBAT.maxPlayerBullets { return }
    let x = player.gunX
    let y = player.gunY
    let facing = player.facing
    switch state.weapon {
    case .slingshot:
      for deg in COMBAT.slingshotAngles {
        let a = deg * .pi / 180
        let b = shots.fire(x, y, cos(a) * COMBAT.bulletSpeed * facing, sin(a) * COMBAT.bulletSpeed, "acorn", anim: true)
        b?.retaliates = deg == 0
      }
      Sfx.play(.slingshot)
    case .blaster:
      shots.fire(x, y, COMBAT.laserSpeed * facing, 0, "laser")
      nextLaserAt = now + COMBAT.laserRepeatMs
      Sfx.play(.laser)
    case .acorn:
      let b = shots.fire(x, y, COMBAT.bulletSpeed * facing, 0, "acorn", anim: true)
      b?.retaliates = true
      Sfx.play(.shoot)
    }
    player.onShoot(now: now)
  }

  private func setWeapon(_ weapon: Weapon) {
    state.weapon = weapon
    state.weaponMsLeft = weapon == .acorn ? 0 : COMBAT.weaponMs
    player.setWeapon(weapon)
  }

  private func tickWeapon(_ dtMs: Double) {
    if state.weapon == .acorn { return }
    state.weaponMsLeft = max(0, state.weaponMsLeft - dtMs)
    if state.weaponMsLeft == 0 { setWeapon(.acorn) }
  }

  // MARK: Hits

  private func checkHits(_ now: Double) {
    for b in shots.items where b.active {
      if let bot = bots?.hitAt(b.x, b.y) {
        shots.kill(b)
        onBotHit(bot, b.retaliates, now)
      } else if let boss, boss.alive && boss.revealed && boss.contains(b.x, b.y) {
        shots.kill(b)
        onBossHit(now, b.x, b.y)
      }
    }
    let body = player.body
    for e in enemyShots.items where e.active {
      let h = ENEMY_BULLET_HALF
      if e.x + h > body.left && e.x - h < body.right && e.y + h > body.top && e.y - h < body.bottom {
        enemyShots.kill(e)
        fx.play("spark", e.x, e.y)
        damage(now, e.x)
      }
    }
    guard let boss, boss.alive, boss.revealed else { return }
    if boss.swatting && rectangleToValues(boss.swatRect, body.left, body.right, body.top, body.bottom) {
      damage(now, boss.x, 1.8)
    } else if boss.body.right > body.left && boss.body.left < body.right && boss.body.bottom > body.top && boss.body.top < body.bottom {
      damage(now, boss.x, 1.4)
    }
  }

  private func onBotHit(_ bot: LetterBot, _ retaliates: Bool, _ now: Double) {
    let st = state
    if st.phase != .playing { return }
    if bot.index == st.nextIndex {
      let payload = FxLetter(index: bot.index, letter: bot.letter, x: jsRound(bot.x - scrollX), y: jsRound(bot.y - scrollY))
      bots?.pop(bot)
      st.nextIndex += 1
      hud.flyLetter(payload)
      Sfx.play(.letter)
      if st.nextIndex >= st.letters.count { complete() }
      return
    }
    fx.play("spark", bot.x - player.facing * 12, bot.y)
    if !retaliates { return }
    hud.wrongLetter()
    Sfx.play(.wrong)
    bots?.retaliate(bot, character.bots.wrongResponse, now: now, targetX: player.x, targetY: player.body.centerY)
  }

  private func updateBoss(_ now: Double, _ s: CGFloat, _ cam: Camera) {
    guard let boss, state.boss != nil else { return }
    boss.update(now: now, dt: s, cam: cam, playerX: player.x)
    state.boss?.visible = boss.revealed
  }

  private func onBossHit(_ now: Double, _ x: CGFloat, _ y: CGFloat) {
    guard let boss, state.boss != nil else { return }
    let defeated = boss.hit(now: now, x: x, y: y)
    state.boss?.hp = boss.hp
    shake(SHAKE.bossHit.ms, SHAKE.bossHit.k)
    if defeated { bossCompleteAt = now + BOSS_COMPLETE_MS }
  }

  private func checkPickups() {
    let b = player.body
    for pk in pickups {
      if pk.taken || !pk.overlaps(b.left, b.top, b.right, b.bottom) { continue }
      pk.take()
      fx.play("star", pk.x, pk.y)
      switch pk.kind {
      case .slingshot:
        setWeapon(.slingshot)
        Sfx.play(.powerup)
      case .blaster:
        setWeapon(.blaster)
        Sfx.play(.powerup)
      case .heart, .bigHeart:
        state.health = min(COMBAT.maxHealth, state.health + (pk.kind == .bigHeart ? 2 : 1))
        Sfx.play(.heart)
      }
    }
  }

  private func damage(_ now: Double, _ fromX: CGFloat, _ strength: CGFloat = 1) {
    let p = state.phase
    if p != .playing && p != .levelComplete { return }
    if !player.hurt(now: now, fromX: fromX, strength: strength) { return }
    state.health = max(0, state.health - 1)
    shake(SHAKE.hurt.ms, SHAKE.hurt.k)
    fx.play("spark", player.x, player.body.centerY)
    Sfx.play(.hurt)
    if state.health == 0 { die() }
  }

  // MARK: Ending

  private func die() {
    state.phase = .dead
    setWeapon(.acorn)
    player.collapse()
    Sfx.play(.lose)
    restartAt = clock + DEATH_RESTART_MS
  }

  private func complete() {
    if state.phase != .playing { return }
    if levelIndex == character.levels.count - 1 {
      win()
      return
    }
    state.phase = .levelComplete
    level.openGate()
    Sfx.play(.gateOpen)
  }

  private func win() {
    state.phase = .won
    wonAt = clock
    setWeapon(.acorn)
    player.celebrate()
    enemyShots.killAll()
    Sfx.play(.win)
    starsOn = true
    nextStarAt = clock
  }

  private func updateStars(_ now: Double, _ s: CGFloat) {
    if !starsOn { return }
    while nextStarAt <= now {
      emitStar(nextStarAt)
      nextStarAt += STARS.frequencyMs
    }
    for star in stars where star.alive {
      if now >= star.dieAt {
        star.alive = false
        star.sprite.isHidden = true
        continue
      }
      star.x += star.vx * s
      star.y += star.vy * s
      star.sprite.place(star.x, star.y)
    }
  }

  private func emitStar(_ at: Double) {
    let star: Star
    if let free = stars.first(where: { !$0.alive }) {
      star = free
    } else {
      let sprite = SKSpriteNode(texture: Assets.ui(STAR_FRAMES[0]))
      starsNode.addChild(sprite)
      star = Star(sprite: sprite)
      stars.append(star)
    }
    star.sprite.texture = Assets.ui(STAR_FRAMES[Int.random(in: 0..<STAR_FRAMES.count)])
    star.x = CGFloat.random(in: 0...viewW)
    star.y = STARS.y
    star.vx = CGFloat.random(in: STARS.speedX.min...STARS.speedX.max)
    star.vy = CGFloat.random(in: STARS.speedY.min...STARS.speedY.max)
    star.dieAt = at + STARS.lifespanMs
    star.alive = true
    star.sprite.isHidden = false
    star.sprite.place(star.x, star.y)
  }

  private func checkGate() {
    if state.phase != .levelComplete || leaving { return }
    let b = player.body
    if !rectangleToValues(level.gateRect, b.left, b.right, b.top, b.bottom) { return }
    leaving = true
    player.stopX()
    Sfx.play(.gateEnter)
    fadeStartedAt = clock
  }

  private func togglePause() {
    if state.phase == .dead || leaving { return }
    let paused = !state.paused
    state.paused = paused
    worldNode.isPaused = paused
    parallax.root.isPaused = paused
    starsNode.isPaused = paused
    Sfx.play(.pause)
  }

  private func relocate() {
    if state.phase != .playing || state.paused { return }
    bots?.relocate()
  }

  private func reset() {
    restartLevel(levelIndex, COMBAT.startHealth)
  }

  private func restartLevel(_ level: Int, _ health: Int) {
    if finished { return }
    finished = true
    router?.startGame(GameStart(character: character.key, level: level, health: health))
  }

  private func exit() {
    if finished { return }
    finished = true
    Music.stop()
    router?.showTitle()
  }
}

/// `Phaser.Geom.Intersects.RectangleToValues`: edges that touch count as overlapping.
private func rectangleToValues(_ r: Box, _ left: CGFloat, _ right: CGFloat, _ top: CGFloat, _ bottom: CGFloat) -> Bool {
  !(r.right < left || r.bottom < top || r.x > right || r.y > bottom)
}
