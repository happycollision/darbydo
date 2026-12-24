// Bitmap text drawn from the three Press Start 2P sheets in assets/fonts
// (written by tools/art/fonts.py). Each sheet is a grid of equal cells, 16 per
// row, starting at the space character, in ASCII order.

import SpriteKit

enum Font: CaseIterable {
  /// 8x8 cells, white.
  case small
  /// 10x10 cells, white with a dark outline.
  case smallOutline
  /// 18x18 cells, double-size glyphs, outlined and shaded.
  case big

  var cell: CGFloat {
    switch self {
    case .small: return 8
    case .smallOutline: return 10
    case .big: return 18
    }
  }

  private var file: String {
    switch self {
    case .small: return "font8"
    case .smallOutline: return "font8o"
    case .big: return "font16o"
    }
  }

  private static var cache: [Font: [SKTexture]] = [:]

  /// Glyph textures indexed by `ASCII code - 32`.
  var glyphs: [SKTexture] {
    if let cached = Font.cache[self] { return cached }
    let cut = Assets.cut(Assets.image("fonts/\(file).png"), cell: CGSize(width: cell, height: cell))
    Font.cache[self] = cut
    return cut
  }
}

/// One line of fixed-width text. Place it with `place(x, y)`; `setOrigin` works like
/// Phaser's: (0, 0) puts the node's position at the text's top-left, (0.5, 0.5) at its centre.
final class BitmapText: SKNode {
  let font: Font
  private var originX: CGFloat = 0
  private var originY: CGFloat = 0
  private var glyphNodes: [SKSpriteNode] = []

  var text: String {
    didSet { if text != oldValue { rebuild() } }
  }

  /// Multiplies the glyphs by a colour, like Phaser's `setTint`. Nil draws them as they are.
  var tint: SKColor? {
    didSet { for node in glyphNodes { node.setTint(tint) } }
  }

  /// Width of the current text in game pixels.
  var textWidth: CGFloat { CGFloat(text.count) * font.cell }
  var textHeight: CGFloat { font.cell }

  init(_ font: Font, _ text: String = "") {
    self.font = font
    self.text = text
    super.init()
    rebuild()
  }

  required init?(coder: NSCoder) {
    fatalError("BitmapText is created in code only")
  }

  func setOrigin(_ ox: CGFloat, _ oy: CGFloat) {
    originX = ox
    originY = oy
    layoutGlyphs()
  }

  private func rebuild() {
    let glyphs = font.glyphs
    let codes = text.unicodeScalars.map { Int($0.value) - 32 }
    while glyphNodes.count < codes.count {
      let node = SKSpriteNode(texture: glyphs[0])
      node.setOrigin(0, 0)
      node.setTint(tint)
      addChild(node)
      glyphNodes.append(node)
    }
    for (index, node) in glyphNodes.enumerated() {
      guard index < codes.count else {
        node.isHidden = true
        continue
      }
      let code = codes[index]
      // Characters outside the sheet, and the space, draw nothing.
      node.isHidden = code <= 0 || code >= glyphs.count
      if !node.isHidden { node.texture = glyphs[code] }
    }
    layoutGlyphs()
  }

  private func layoutGlyphs() {
    let left = -(textWidth * originX).rounded()
    let top = -(textHeight * originY).rounded()
    for (index, node) in glyphNodes.enumerated() {
      node.place(left + CGFloat(index) * font.cell, top)
    }
  }
}
