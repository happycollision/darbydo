// The hero: run, variable jump with coyote time and buffering, throw/fire pose per weapon,
// hurt and invulnerability. Port of src/entities/Player.ts. The web game's Arcade body is an
// `ArcadeBody` moved by `Level.move` in fixed steps (see `physicsStep`).

import SpriteKit

private let SHOOT_POSE_MS: Double = 160
private let HURT_LOCK_MS: Double = 300
private let KNOCKBACK = (x: CGFloat(110), y: CGFloat(-150))
private let FLICKER_MS: Double = 60

final class Player: Sprite {
  private(set) var facing: CGFloat = 1
  /// The physics body: centred on the sprite cell with its bottom on the cell's bottom row.
  private(set) var body: ArcadeBody
  private var invulnerableUntil: Double = 0
  private var hurtUntil: Double = 0
  private var shootPoseUntil: Double = 0
  private var groundedAt = -Double.infinity
  private var jumpPressedAt = -Double.infinity
  private var jumping = false
  private var wasGrounded = true
  private var celebrating = false
  private var down = false
  private let muzzle: Sprite
  private var muzzleVisible = false
  private let hero: String
  private let muzzles: [Weapon: Muzzle]
  /// Animation key prefix for the held weapon: the base sheet for acorns, `<hero>-<weapon>` otherwise.
  private var anim: String
  private var weapon: Weapon = .acorn

  /// Sprite centre in world pixels, as Phaser's `x`/`y`. Follows the body after each physics step.
  var x: CGFloat { body.centerX }
  var y: CGFloat { body.bottom - CELL.hero.height / 2 }

  init(parent: SKNode, x: CGFloat, character: CharacterDef) {
    hero = character.key.rawValue
    anim = character.key.rawValue
    muzzles = character.muzzle
    let size = character.body
    body = ArcadeBody(x: x - size.width / 2, y: GROUND_Y - size.height, w: size.width, h: size.height)
    body.maxVy = PHYS.maxFall
    muzzle = Sprite(Assets.ui("muzzle_0"))
    super.init(Assets.frame(character.key.rawValue, 0))
    zPosition = DEPTH.player
    parent.addChild(self)
    muzzle.zPosition = DEPTH.bullet + 1
    muzzle.isHidden = true
    parent.addChild(muzzle)
    play("\(hero)-idle")
    sync()
  }

  required init?(coder: NSCoder) {
    fatalError("Player is created in code only")
  }

  var gunX: CGFloat {
    (body.centerX + facing * muzzles[weapon]!.forward).rounded()
  }

  var gunY: CGFloat {
    (body.bottom - muzzles[weapon]!.up).rounded()
  }

  func setWeapon(_ weapon: Weapon) {
    self.weapon = weapon
    anim = weapon == .acorn ? hero : "\(hero)-\(weapon.rawValue)"
  }

  /// One fixed physics step: the web game's `physics.add.collider(player, level.solids)`.
  func physicsStep(_ dt: CGFloat, level: Level) {
    level.move(&body, dt: dt, platforms: true)
    sync()
  }

  /// Places the sprite on its body.
  private func sync() {
    place(x, y)
  }

  func update(now: Double, controls: Controls, canMove: Bool) {
    let grounded = body.blockedDown
    if grounded { groundedAt = now }
    if grounded && !wasGrounded && body.vy >= 0 { Sfx.play(.land) }
    wasGrounded = grounded

    if down {
      if grounded { body.vx = 0 }
      isHidden = false
      play("\(hero)-\(grounded ? "cry" : "hurt")")
      return
    }
    if celebrating {
      body.vx = 0
      if grounded { body.vy = PHYS.jumpVelocity * 0.45 }
      isHidden = false
      play("\(hero)-win")
      return
    }

    let locked = !canMove || now < hurtUntil
    if !locked {
      move(now, controls, grounded)
    } else if grounded && now >= hurtUntil {
      body.vx = 0
    }

    isHidden = !(now >= invulnerableUntil || Int(floor(now / FLICKER_MS)) % 2 == 0)
    animate(now, grounded)
    if muzzleVisible { muzzle.place(gunX + facing * 2, gunY) }
  }

  private func move(_ now: Double, _ controls: Controls, _ grounded: Bool) {
    let dir: CGFloat = (controls.isDown(.right) ? 1 : 0) - (controls.isDown(.left) ? 1 : 0)
    body.vx = dir * PHYS.runSpeed
    if dir != 0 { setFacing(dir > 0 ? 1 : -1) }

    if controls.justPressed(.jump) { jumpPressedAt = now }
    let buffered = now - jumpPressedAt <= PHYS.jumpBufferMs
    let coyote = now - groundedAt <= PHYS.coyoteMs
    if buffered && coyote && !jumping {
      body.vy = PHYS.jumpVelocity
      jumping = true
      jumpPressedAt = -Double.infinity
      groundedAt = -Double.infinity
      Sfx.play(.jump)
    }
    if jumping {
      if body.vy >= 0 {
        jumping = false
      } else if !controls.isDown(.jump) {
        body.vy *= PHYS.jumpCutFactor
        jumping = false
      }
    }
    if grounded && body.vy >= 0 { jumping = false }
  }

  private func setFacing(_ f: CGFloat) {
    facing = f
    flipX = f < 0
  }

  private func animate(_ now: Double, _ grounded: Bool) {
    let h = anim
    if now < hurtUntil {
      play("\(h)-hurt")
    } else if !grounded {
      play("\(h)-jump")
    } else if body.vx != 0 {
      play("\(h)-run")
    } else if now < shootPoseUntil {
      play("\(h)-shoot")
    } else {
      play("\(h)-idle")
    }
  }

  /// Called after a shot leaves the hand or the weapon.
  func onShoot(now: Double) {
    shootPoseUntil = now + SHOOT_POSE_MS
    if weapon != .blaster { return }
    muzzle.flipX = facing < 0
    muzzle.isHidden = false
    muzzleVisible = true
    muzzle.play("muzzle", restart: true) { [weak self] in
      self?.muzzle.isHidden = true
      self?.muzzleVisible = false
    }
    muzzle.place(gunX + facing * 2, gunY)
  }

  /// Takes a hit from something at `fromX`. Returns false while invulnerable.
  func hurt(now: Double, fromX: CGFloat, strength: CGFloat = 1) -> Bool {
    if now < invulnerableUntil { return false }
    invulnerableUntil = now + COMBAT.iframesMs
    hurtUntil = now + HURT_LOCK_MS
    jumping = false
    let away: CGFloat = x < fromX ? -1 : 1
    body.vx = away * KNOCKBACK.x * strength
    body.vy = KNOCKBACK.y * strength
    return true
  }

  /// Sits down and cries (out of hearts).
  func collapse() {
    down = true
    invulnerableUntil = Double.infinity
  }

  func celebrate() {
    celebrating = true
    invulnerableUntil = Double.infinity
  }

  /// Stops running, as the web game's `player.body.setVelocityX(0)` when entering the gate.
  func stopX() {
    body.vx = 0
  }

  /// Moves the hero to a new world x on the ground (the `-at` test hook).
  func setStartX(_ x: CGFloat) {
    body.x = clamp(x, 0, WORLD_W) - body.w / 2
    body.x = clamp(body.x, 0, WORLD_W - body.w)
    sync()
  }
}
