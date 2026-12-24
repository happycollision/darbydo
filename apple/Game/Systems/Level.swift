// The flat world: ground strip, one-way platforms, decor props and the exit gate.
// Port of src/systems/Level.ts. Also holds the hand-written stand-in for the Arcade
// physics the web game uses (`ArcadeBody` and `Level.move`), since the level owns
// the solids every body collides with.

import SpriteKit

/// Thickness of a platform's one-way collision strip.
private let PLATFORM_BODY_H: CGFloat = 6
/// Left of the touch buttons that cover the bottom-right corner when the camera reaches the world's end.
private let GATE_X: CGFloat = WORLD_W - 152
/// Decor is kept away from the gate and the hero's start.
private let DECOR_MIN_X: CGFloat = 20
private let DECOR_MAX_X: CGFloat = GATE_X - CELL.door.width / 2 - 12
/// Arcade physics' OVERLAP_BIAS: a falling body still lands on a one-way platform when its
/// feet were up to this far below the top before the step.
private let OVERLAP_BIAS: CGFloat = 4

/// Walkable surface y of a platform, in world pixels, with its x span.
struct Surface {
  let left: CGFloat
  let right: CGFloat
  let y: CGFloat
}

/// A dynamic Arcade body moved by hand: gravity, velocity, world-bounds and ground collision.
/// Game coordinates; `x`/`y` are the top-left corner.
struct ArcadeBody {
  var x: CGFloat
  var y: CGFloat
  let w: CGFloat
  let h: CGFloat
  var vx: CGFloat = 0
  var vy: CGFloat = 0
  /// Phaser's maxVelocity.y: clamps the vertical speed both ways.
  var maxVy: CGFloat = 10000
  /// Resting on the ground or a platform after the last step (Arcade's `blocked.down`).
  var blockedDown = false

  init(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) {
    self.x = x
    self.y = y
    self.w = w
    self.h = h
  }

  var left: CGFloat { x }
  var right: CGFloat { x + w }
  var top: CGFloat { y }
  var bottom: CGFloat { y + h }
  var centerX: CGFloat { x + w / 2 }
  var centerY: CGFloat { y + h / 2 }
  var box: Box { Box(x: x, y: y, w: w, h: h) }
}

final class Level {
  let gate: SKSpriteNode
  let gateRect: Box
  /// Walkable surface y of each platform, in world pixels, with its x span.
  private(set) var surfaces: [Surface] = []

  init(
    parent: SKNode,
    theme: ThemeKey,
    layout: [PlatformDef],
    /// False on a character's last level, which ends with the win screen instead of a gate.
    hasGate: Bool
  ) {
    let def = THEMES[theme]!
    // The ground strip: the web game's TileSprite, as whole copies of the image.
    let groundTex = Assets.ground(theme)
    let groundW = def.ground.w
    var gx: CGFloat = 0
    while gx < WORLD_W {
      let tile = SKSpriteNode(texture: groundTex)
      tile.setOrigin(0, 0)
      tile.zPosition = DEPTH.ground
      tile.place(gx, GROUND_Y - def.ground.overhang)
      parent.addChild(tile)
      gx += groundW
    }

    let door = SKSpriteNode(texture: Assets.frame(TEX.door, 0))
    door.setOrigin(0.5, 1)
    door.zPosition = DEPTH.door
    door.place(GATE_X, GROUND_Y)
    door.isHidden = !hasGate
    gate = door
    gateRect = Box(x: GATE_X - 12, y: GROUND_Y - 56, w: 24, h: 56)

    for p in layout { addPlatform(parent, p, theme, def.platform.pieceW, def.platform.surfaceY) }
    scatterDecor(parent, theme, def.decor)
    parent.addChild(gate)
  }

  func openGate() {
    gate.texture = Assets.frame(TEX.door, 1)
  }

  private func addPlatform(_ parent: SKNode, _ p: PlatformDef, _ theme: ThemeKey, _ pieceW: CGFloat, _ surfaceY: CGFloat) {
    let pieces = Assets.platform(theme)
    let left = CGFloat(p.x) * TILE
    let width = CGFloat(p.w) * TILE
    let surface = CGFloat(p.y) * TILE
    let top = surface - surfaceY
    func piece(_ frame: Int, _ x: CGFloat) {
      let img = SKSpriteNode(texture: pieces[frame])
      img.setOrigin(0, 0)
      img.zPosition = DEPTH.platform
      img.place(x, top)
      parent.addChild(img)
    }
    piece(0, left)
    // The middle TileSprite as whole pieces. Platforms are whole tiles and every theme's
    // pieceW is one tile, so the pieces fill the middle exactly.
    let midW = width - pieceW * 2
    if midW > 0 {
      var x = left + pieceW
      while x < left + pieceW + midW {
        piece(1, x)
        x += pieceW
      }
    }
    piece(2, left + width - pieceW)
    surfaces.append(Surface(left: left, right: left + width, y: surface))
  }

  private func scatterDecor(_ parent: SKNode, _ theme: ThemeKey, _ decor: ThemeDef.Decor) {
    let rnd = RandomDataGenerator(seed: theme.rawValue)
    func place(_ frames: [String], _ step: Double, _ chance: Double, _ depthOffset: CGFloat) {
      if frames.isEmpty { return }
      var x = Double(DECOR_MIN_X) + rnd.between(0, step)
      while x < Double(DECOR_MAX_X) {
        defer { x += step + rnd.between(-step / 3, step / 3) }
        if rnd.frac() > chance { continue }
        let tex = Assets.decor(theme, rnd.pick(frames))
        let ix = CGFloat(x.rounded(.toNearestOrAwayFromZero))
        if ix + tex.size().width / 2 > DECOR_MAX_X { continue }
        let img = SKSpriteNode(texture: tex)
        img.setOrigin(0.5, 1)
        img.place(ix, GROUND_Y)
        img.flipX = rnd.frac() < 0.5
        img.zPosition = DEPTH.decorBack + depthOffset
        parent.addChild(img)
      }
    }
    place(decor.big, 190, 0.7, 0)
    place(decor.small, 70, 0.75, 1)
  }

  // MARK: Physics

  /// One fixed physics step for a body that collides with the world bounds, the ground and,
  /// with `platforms`, the one-way platforms (the web game's `physics.add.collider`).
  /// Semi-implicit Euler as in Arcade's Body.update: velocity first, then position.
  func move(_ body: inout ArcadeBody, dt: CGFloat, platforms: Bool) {
    body.blockedDown = false
    body.vy = clamp(body.vy + PHYS.gravity * dt, -body.maxVy, body.maxVy)
    let oldBottom = body.bottom
    body.x += body.vx * dt
    body.y += body.vy * dt

    // World bounds: left and right (the web game turns off the top; the bottom is below the ground).
    if body.x < 0 {
      body.x = 0
      body.vx = 0
    } else if body.right > WORLD_W {
      body.x = WORLD_W - body.w
      body.vx = 0
    }

    // The ground is solid on every side; nothing reaches its sides or bottom.
    if body.bottom >= GROUND_Y && body.vy >= 0 {
      body.y = GROUND_Y - body.h
      body.vy = 0
      body.blockedDown = true
      return
    }

    // One-way platforms: only their top collides, and only while the body falls onto it.
    guard platforms, body.vy > 0, body.bottom > oldBottom else { return }
    for s in surfaces {
      guard body.right > s.left, body.left < s.right else { continue }
      guard body.bottom > s.y, body.top < s.y + PLATFORM_BODY_H else { continue }
      guard oldBottom <= s.y + OVERLAP_BIAS else { continue }
      body.y = s.y - body.h
      body.vy = 0
      body.blockedDown = true
      return
    }
  }
}

/// Port of Phaser.Math.RandomDataGenerator, so a theme's seeded decor lands exactly where
/// it does in the web game. Reproduces the JavaScript arithmetic with Doubles.
final class RandomDataGenerator {
  private var c: Double = 1
  private var s0: Double = 0
  private var s1: Double = 0
  private var s2: Double = 0
  private var n: Double = 0

  init(seed: String) {
    n = Double(0xefc8249d as UInt32)
    s0 = hash(" ")
    s1 = hash(" ")
    s2 = hash(" ")
    c = 1
    s0 -= hash(seed)
    if s0 < 0 { s0 += 1 }
    s1 -= hash(seed)
    if s1 < 0 { s1 += 1 }
    s2 -= hash(seed)
    if s2 < 0 { s2 += 1 }
  }

  /// JavaScript's `x >>> 0` for the non-negative values the generator produces.
  private static func toUint32(_ x: Double) -> Double {
    x.rounded(.towardZero).truncatingRemainder(dividingBy: 4294967296)
  }

  private func hash(_ data: String) -> Double {
    var h: Double = 0
    for code in data.utf16 {
      n += Double(code)
      h = 0.02519603282416938 * n
      n = RandomDataGenerator.toUint32(h)
      h -= n
      h *= n
      n = RandomDataGenerator.toUint32(h)
      h -= n
      n += h * 4294967296
    }
    return RandomDataGenerator.toUint32(n) * 2.3283064365386963e-10
  }

  private func rnd() -> Double {
    let t = 2091639 * s0 + c * 2.3283064365386963e-10
    c = t.rounded(.towardZero)
    s0 = s1
    s1 = s2
    s2 = t - c
    return s2
  }

  func frac() -> Double {
    rnd() + (rnd() * 0x200000).rounded(.towardZero) * 1.1102230246251565e-16
  }

  func realInRange(_ min: Double, _ max: Double) -> Double {
    frac() * (max - min) + min
  }

  func between(_ min: Double, _ max: Double) -> Double {
    (realInRange(0, max - min + 1) + min).rounded(.down)
  }

  func pick<T>(_ array: [T]) -> T {
    let i = Int(between(0, Double(array.count - 1)))
    return array[clamp(i, 0, array.count - 1)]
  }
}
