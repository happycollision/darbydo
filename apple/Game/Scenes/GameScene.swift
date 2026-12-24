// PLACEHOLDER level used to check the engine; the real one replaces this file.

import SpriteKit

final class GameScene: PixelScene {
  init(metrics: ViewMetrics, start: GameStart) {
    super.init(metrics: metrics)
    let def = CHARACTERS[start.character]!
    backgroundColor = SKColor(css: THEMES[def.levels[start.level].theme]!.skyColor)
    let label = BitmapText(.big, "\(def.name) \(start.level + 1)")
    label.setOrigin(0.5, 0.5)
    label.place(viewW / 2, viewH / 2)
    addChild(label)
  }

  required init?(coder: NSCoder) {
    fatalError("scenes are created in code only")
  }
}
