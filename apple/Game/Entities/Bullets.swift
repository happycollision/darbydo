// Fixed pools of bullets moved by hand (no physics bodies). Port of src/entities/Bullets.ts.

import SpriteKit

/// Off-screen margin before a bullet is recycled.
private let CULL_MARGIN: CGFloat = 16

final class Bullet: Sprite {
  /// Unrounded world position; the sprite is placed on the nearest whole pixel.
  var x: CGFloat = 0
  var y: CGFloat = 0
  var vx: CGFloat = 0
  var vy: CGFloat = 0
  var active = false
  /// Player bullets: only this one may trigger a wrong-letter retaliation.
  var retaliates = false
}

final class Bullets {
  private(set) var items: [Bullet] = []
  private(set) var alive = 0

  init(parent: SKNode, size: Int) {
    for _ in 0..<size {
      let b = Bullet(Assets.ui("px"))
      b.zPosition = DEPTH.bullet
      b.isHidden = true
      parent.addChild(b)
      items.append(b)
    }
  }

  /// frameOrAnim: a `ui` atlas frame name, or an animation key when `anim` is true.
  @discardableResult
  func fire(_ x: CGFloat, _ y: CGFloat, _ vx: CGFloat, _ vy: CGFloat, _ frameOrAnim: String, anim: Bool = false) -> Bullet? {
    guard let b = items.first(where: { !$0.active }) else { return nil }
    b.vx = vx
    b.vy = vy
    b.retaliates = false
    b.x = x
    b.y = y
    b.place(x, y)
    b.flipX = vx < 0
    b.active = true
    b.isHidden = false
    if anim {
      b.play(frameOrAnim, restart: true)
    } else {
      b.show(Assets.ui(frameOrAnim))
    }
    alive += 1
    return b
  }

  func kill(_ b: Bullet) {
    if !b.active { return }
    b.removeAllActions()
    b.active = false
    b.isHidden = true
    alive -= 1
  }

  func killAll() {
    for b in items { kill(b) }
  }

  /// `dt` in seconds.
  func update(dt: CGFloat, cam: Camera) {
    let left = cam.scrollX - CULL_MARGIN
    let right = cam.scrollX + cam.width + CULL_MARGIN
    let top = cam.scrollY - CULL_MARGIN
    let bottom = min(GROUND_Y, cam.scrollY + cam.height + CULL_MARGIN)
    for b in items where b.active {
      b.x += b.vx * dt
      b.y += b.vy * dt
      if b.x < left || b.x > right || b.y < top || b.y > bottom {
        kill(b)
      } else {
        b.place(b.x, b.y)
      }
    }
  }
}
