// The gorilla: waits off-screen, chases, jumps now and then, winds up and swats when close.
// Port of src/entities/Boss.ts. Its Arcade body is an `ArcadeBody` moved by `Level.move`.

import SpriteKit

/// Physics body inside the 128x128 cell, feet on the bottom row. Tune with the art.
private let BODY = (w: CGFloat(60), h: CGFloat(78))
private let WALK_SPEED: CGFloat = 42
private let JUMP_VELOCITY: CGFloat = -300
private let JUMPS_PER_SEC: CGFloat = 0.35
private let SWAT_RANGE: CGFloat = 64
private let WINDUP_MS: Double = 300
private let SWAT_MS: Double = 260
private let SWAT_COOLDOWN_MS: Double = 1100
private let HURT_FLASH_MS: Double = 90
/// Swat hit box in front of the body: from the body edge forward, from the feet up.
private let SWAT_BOX = (reach: CGFloat(50), h: CGFloat(64))
private let BOOMS = 9
private let BOOM_EVERY_MS: Double = 160
private let FADE_MS: Double = 500
/// The web game flashes the boss solid white with `setTintFill`, which SpriteKit cannot do;
/// it is tinted this colour instead.
private let HURT_TINT = SKColor(hex: 0xff7070)

enum BossState {
  case waiting, chase, windup, swat, defeated
}

final class Boss: Sprite {
  private(set) var hp = COMBAT.bossHp
  private(set) var revealed = false
  private(set) var bossState: BossState = .waiting
  private(set) var body: ArcadeBody
  private var stateUntil: Double = 0
  private var cooldownUntil: Double = 0
  private var flashUntil: Double = 0
  private var facing: CGFloat = -1
  private(set) var swatRect = Box(x: 0, y: 0, w: 0, h: 0)
  private let fx: Fx
  /// Game-clock time of the defeat, for the explosions and the fade.
  private var defeatedAt: Double = 0
  private var boomsDone = 0

  /// Sprite centre in world pixels, as Phaser's `x`/`y`.
  var x: CGFloat { body.centerX }
  var y: CGFloat { body.bottom - CELL.gorilla.height / 2 }

  init(parent: SKNode, fx: Fx) {
    self.fx = fx
    let cx = WORLD_W - 90
    body = ArcadeBody(x: cx - BODY.w / 2, y: GROUND_Y - BODY.h, w: BODY.w, h: BODY.h)
    super.init(Assets.frame(TEX.gorilla, BOSS_FRAME.idle))
    zPosition = DEPTH.boss
    flipX = true
    parent.addChild(self)
    sync()
  }

  required init?(coder: NSCoder) {
    fatalError("Boss is created in code only")
  }

  var swatting: Bool { bossState == .swat }

  var alive: Bool { bossState != .defeated }

  func contains(_ px: CGFloat, _ py: CGFloat) -> Bool {
    px >= body.left && px <= body.right && py >= body.top && py <= body.bottom
  }

  /// One fixed physics step: the web game's `physics.add.collider(boss, level.ground)`.
  func physicsStep(_ dt: CGFloat, level: Level) {
    level.move(&body, dt: dt, platforms: false)
    sync()
  }

  private func sync() {
    place(x, y)
  }

  /// `dt` in seconds.
  func update(now: Double, dt: CGFloat, cam: Camera, playerX: CGFloat) {
    if !alive {
      updateDefeat(now)
      return
    }
    if !revealed && body.left < cam.scrollX + cam.width { revealed = true }
    if !revealed { return }
    let grounded = body.blockedDown
    let dx = playerX - body.centerX

    if bossState == .windup && now >= stateUntil {
      startSwat(now)
    } else if bossState == .swat && now >= stateUntil {
      bossState = .chase
      cooldownUntil = now + SWAT_COOLDOWN_MS
    }

    if bossState == .waiting || bossState == .chase {
      bossState = .chase
      if grounded { face(dx < 0 ? -1 : 1) }
      let close = abs(dx) < SWAT_RANGE
      if close && grounded && now >= cooldownUntil {
        bossState = .windup
        stateUntil = now + WINDUP_MS
        body.vx = 0
      } else if grounded {
        body.vx = close ? 0 : facing * WALK_SPEED
        if !close && CGFloat.random(in: 0..<1) < JUMPS_PER_SEC * dt { body.vy = JUMP_VELOCITY }
      }
    }
    animate(now, grounded)
  }

  private func startSwat(_ now: Double) {
    bossState = .swat
    stateUntil = now + SWAT_MS
    let x = facing > 0 ? body.right - 8 : body.left + 8 - SWAT_BOX.reach
    swatRect = Box(x: x, y: body.bottom - SWAT_BOX.h, w: SWAT_BOX.reach, h: SWAT_BOX.h)
    Sfx.play(.bossSwat)
  }

  private func face(_ f: CGFloat) {
    facing = f
    flipX = f < 0
  }

  private func animate(_ now: Double, _ grounded: Bool) {
    setTint(now < flashUntil ? HURT_TINT : nil)
    if bossState == .windup {
      stopOn(BOSS_FRAME.windup)
    } else if bossState == .swat {
      stopOn(BOSS_FRAME.swat)
    } else if now < flashUntil {
      stopOn(BOSS_FRAME.hurt)
    } else if !grounded {
      stopOn(BOSS_FRAME.jump)
    } else if body.vx != 0 {
      play("boss-walk")
    } else {
      stopOn(BOSS_FRAME.idle)
    }
  }

  private func stopOn(_ frame: Int) {
    show(Assets.frame(TEX.gorilla, frame))
  }

  /// One bullet hit. Returns true when this hit defeats the boss.
  func hit(now: Double, x: CGFloat, y: CGFloat) -> Bool {
    hp = max(0, hp - 1)
    flashUntil = now + HURT_FLASH_MS
    fx.play("spark", x, y)
    if hp > 0 {
      Sfx.play(.bossHit)
      return false
    }
    defeat(now)
    return true
  }

  private func defeat(_ now: Double) {
    bossState = .defeated
    setTint(nil)
    stopOn(BOSS_FRAME.defeated)
    body.vx = 0
    Sfx.play(.bossDown)
    defeatedAt = now
    boomsDone = 0
  }

  /// The web game's timer event (BOOMS explosions, one every BOOM_EVERY_MS) and alpha tween,
  /// driven by the game clock.
  private func updateDefeat(_ now: Double) {
    let elapsed = now - defeatedAt
    while boomsDone < BOOMS && elapsed >= Double(boomsDone + 1) * BOOM_EVERY_MS {
      boomsDone += 1
      fx.play("boom", phaserBetween(body.left, body.right), phaserBetween(body.top, body.bottom))
    }
    let fadeStart = Double(BOOMS) * BOOM_EVERY_MS
    alpha = CGFloat(1 - clamp((elapsed - fadeStart) / FADE_MS, 0, 1))
  }
}
