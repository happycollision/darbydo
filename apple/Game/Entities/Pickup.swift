// Hearts, big hearts, the slingshot and the blaster, and where they spawn.
// Port of src/entities/Pickup.ts.

import SpriteKit

enum PickupKind {
  case heart, bigHeart, slingshot, blaster
}

private func look(_ kind: PickupKind) -> (tex: String, frame: Int) {
  switch kind {
  case .heart: return (TEX.pickups, 0)
  case .bigHeart: return (TEX.pickups, 1)
  case .slingshot: return (TEX.weapons, 0)
  case .blaster: return (TEX.weapons, 1)
  }
}

/// Where each weapon pickup may appear, as fractions of the world width.
private let WEAPON_SPANS: [(kind: PickupKind, from: CGFloat, to: CGFloat)] = [
  (.slingshot, 0.25, 0.45),
  (.blaster, 0.55, 0.75),
]
private let HEART_KINDS: [PickupKind] = [.heart, .bigHeart, .heart, .bigHeart, .heart]
/// Half size of the touch box around a pickup's centre.
private let HALF: CGFloat = 8
private let BOB_PX: CGFloat = 2
private let BOB_MS: Double = 450
/// Pickup centre above a standing surface, and the highest a jump comfortably reaches.
private let LIFT: CGFloat = 14
private let JUMP_LIFT: CGFloat = 40

final class Pickup {
  let sprite: SKSpriteNode
  let kind: PickupKind
  private(set) var taken = false
  private let phase = Double.random(in: 0..<1) * .pi * 2
  private let baseY: CGFloat
  /// The sprite's position, as Phaser's `sprite.x`/`sprite.y`.
  let x: CGFloat
  private(set) var y: CGFloat

  init(parent: SKNode, kind: PickupKind, x: CGFloat, baseY: CGFloat) {
    self.kind = kind
    self.x = x
    self.baseY = baseY
    y = baseY
    let l = look(kind)
    sprite = SKSpriteNode(texture: Assets.frame(l.tex, l.frame))
    sprite.zPosition = DEPTH.pickup
    sprite.place(x, baseY)
    parent.addChild(sprite)
  }

  func update(now: Double) {
    y = baseY + jsRound(CGFloat(sin(now / BOB_MS + phase)) * BOB_PX)
    sprite.place(x, y)
  }

  func overlaps(_ left: CGFloat, _ top: CGFloat, _ right: CGFloat, _ bottom: CGFloat) -> Bool {
    right > x - HALF && left < x + HALF && bottom > y - HALF && top < y + HALF
  }

  func take() {
    taken = true
    sprite.isHidden = true
  }
}

/// Five hearts over the middle 60% of the world, plus one slingshot and one blaster when wanted.
func spawnPickups(parent: SKNode, canJump: Bool, surfaces: [Surface], withWeapons: Bool) -> [Pickup] {
  let from = WORLD_W * 0.2
  let zoneW = (WORLD_W * 0.6) / CGFloat(HEART_KINDS.count)
  var pickups: [Pickup] = HEART_KINDS.enumerated().map { i, kind in
    let x = (from + zoneW * CGFloat(i) + phaserBetween(12, zoneW - 12)).rounded()
    return Pickup(parent: parent, kind: kind, x: x, baseY: pickY(x, canJump, surfaces))
  }
  if withWeapons {
    for span in WEAPON_SPANS {
      let x = phaserBetween((WORLD_W * span.from).rounded(), (WORLD_W * span.to).rounded())
      pickups.append(Pickup(parent: parent, kind: span.kind, x: x, baseY: pickY(x, canJump, surfaces)))
    }
  }
  return pickups
}

private func pickY(_ x: CGFloat, _ canJump: Bool, _ surfaces: [Surface]) -> CGFloat {
  if !canJump { return GROUND_Y - LIFT }
  let over = surfaces.first { x >= $0.left + 4 && x <= $0.right - 4 }
  if let over, Double.random(in: 0..<1) < 0.6 { return over.y - LIFT }
  return GROUND_Y - phaserBetween(LIFT, JUMP_LIFT)
}
