// Coordinates.
//
// All game code uses the web game's coordinates: x to the right, y DOWN, in whole
// game pixels. World points are measured from the top-left of the world, screen
// points from the top-left of the view.
//
// SpriteKit's y points up, so nodes are never positioned through `position`
// directly. Scenes put their origin at the top-left (`anchorPoint = (0, 1)`) and
// every node is placed with `place(x, y)`, which negates y and snaps to whole
// pixels. Use `setOrigin` where the web game uses Phaser's `setOrigin`.

import SpriteKit

extension SKNode {
  /// Position in game coordinates (y down), snapped to whole pixels.
  func place(_ x: CGFloat, _ y: CGFloat) {
    position = CGPoint(x: x.rounded(), y: -y.rounded())
  }

  /// Game-coordinate x of the node within its parent.
  var gx: CGFloat { position.x }
  /// Game-coordinate y (down) of the node within its parent.
  var gy: CGFloat { -position.y }
}

extension SKSpriteNode {
  /// Same meaning as Phaser's `setOrigin`: (0, 0) is the top-left of the sprite, (0.5, 1) its bottom centre.
  func setOrigin(_ ox: CGFloat, _ oy: CGFloat) {
    anchorPoint = CGPoint(x: ox, y: 1 - oy)
  }

  /// Mirrors the sprite horizontally around its origin, like Phaser's `setFlipX`.
  var flipX: Bool {
    get { xScale < 0 }
    set { xScale = newValue ? -abs(xScale) : abs(xScale) }
  }

  /// Multiplies the texture by `color`, like Phaser's `setTint`. Pass nil to clear.
  func setTint(_ color: SKColor?) {
    if let color {
      self.color = color
      colorBlendFactor = 1
    } else {
      colorBlendFactor = 0
    }
  }
}

extension SKColor {
  /// 0xRRGGBB.
  convenience init(hex: UInt32, alpha: CGFloat = 1) {
    self.init(
      red: CGFloat((hex >> 16) & 0xff) / 255,
      green: CGFloat((hex >> 8) & 0xff) / 255,
      blue: CGFloat(hex & 0xff) / 255,
      alpha: alpha
    )
  }

  /// "#rrggbb", as in themes.json.
  convenience init(css: String) {
    let digits = css.hasPrefix("#") ? String(css.dropFirst()) : css
    self.init(hex: UInt32(digits, radix: 16) ?? 0)
  }
}

/// A flat rectangle of one colour: the native form of the web game's tinted `px` frame.
/// Its origin is the top-left corner.
func makeFill(_ color: SKColor, width: CGFloat, height: CGFloat) -> SKSpriteNode {
  let node = SKSpriteNode(color: color, size: CGSize(width: width, height: height))
  node.setOrigin(0, 0)
  return node
}

/// An axis-aligned box in game coordinates (y down). `y` is the top edge.
struct Box {
  var x: CGFloat
  var y: CGFloat
  var w: CGFloat
  var h: CGFloat

  var left: CGFloat { x }
  var right: CGFloat { x + w }
  var top: CGFloat { y }
  var bottom: CGFloat { y + h }
  var centerX: CGFloat { x + w / 2 }
  var centerY: CGFloat { y + h / 2 }

  /// A box of size `w` x `h` centred on (`cx`, `cy`).
  static func centered(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Box {
    Box(x: cx - w / 2, y: cy - h / 2, w: w, h: h)
  }

  func intersects(_ o: Box) -> Bool {
    left < o.right && right > o.left && top < o.bottom && bottom > o.top
  }

  func contains(_ px: CGFloat, _ py: CGFloat) -> Bool {
    px >= left && px < right && py >= top && py < bottom
  }
}

func clamp<T: Comparable>(_ value: T, _ lo: T, _ hi: T) -> T {
  min(max(value, lo), hi)
}
