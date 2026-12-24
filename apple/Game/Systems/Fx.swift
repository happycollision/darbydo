// Pooled one-shot effect sprites (sparks, poofs, explosions, sparkles). Port of src/systems/Fx.ts.

import SpriteKit

private let POOL_SIZE = 32

final class Fx {
  private var pool: [Sprite] = []
  private var active: [Bool] = []
  private var next = 0

  init(parent: SKNode) {
    for _ in 0..<POOL_SIZE {
      let s = Sprite(Assets.ui("px"))
      s.zPosition = DEPTH.fx
      s.isHidden = true
      parent.addChild(s)
      pool.append(s)
      active.append(false)
    }
  }

  @discardableResult
  func play(_ anim: String, _ x: CGFloat, _ y: CGFloat, flipX: Bool = false) -> Sprite {
    var i = 0
    while i < POOL_SIZE - 1 && active[(next + i) % POOL_SIZE] { i += 1 }
    let index = (next + i) % POOL_SIZE
    let s = pool[index]
    next = (next + i + 1) % POOL_SIZE
    s.place(x, y)
    s.flipX = flipX
    s.isHidden = false
    active[index] = true
    s.play(anim, restart: true) { [weak self, weak s] in
      s?.isHidden = true
      self?.active[index] = false
    }
    return s
  }
}
