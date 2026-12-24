// PLACEHOLDER title screen used to check the engine; the real one replaces this file.

import SpriteKit

final class TitleScene: PixelScene {
  private let label = BitmapText(.smallOutline, "PRESS JUMP")

  override init(metrics: ViewMetrics) {
    super.init(metrics: metrics)
    backgroundColor = SKColor(css: THEMES[.hills]!.skyColor)
    for index in THEMES[.hills]!.layers.indices {
      let w = THEMES[.hills]!.layers[index].w
      var x: CGFloat = 0
      while x < viewW {
        let layer = SKSpriteNode(texture: Assets.layer(.hills, index))
        layer.setOrigin(0, 1)
        layer.zPosition = CGFloat(index)
        layer.place(x, viewH)
        addChild(layer)
        x += w
      }
    }
    let logo = SKSpriteNode(texture: Assets.logo)
    logo.zPosition = 10
    logo.place(viewW / 2, 60)
    addChild(logo)
    for (index, key) in CHARACTER_ORDER.enumerated() {
      let hero = Sprite(Assets.frame(key.rawValue, 0))
      hero.setOrigin(0.5, 1)
      hero.zPosition = 10
      hero.place(viewW / 2 + CGFloat(index - 1) * 80, viewH - 40)
      hero.play("\(key.rawValue)-run")
      addChild(hero)
      let name = BitmapText(.big, CHARACTERS[key]!.name)
      name.setOrigin(0.5, 0)
      name.zPosition = 10
      name.place(viewW / 2 + CGFloat(index - 1) * 80, viewH - 36)
      name.setScale(0.5)
      addChild(name)
    }
    label.setOrigin(0.5, 0.5)
    label.zPosition = 10
    label.place(viewW / 2, 100)
    addChild(label)
    let corner = makeFill(SKColor(hex: 0xff0000), width: 4, height: 4)
    corner.zPosition = 20
    corner.place(metrics.safeLeft, metrics.safeTop)
    addChild(corner)
  }

  required init?(coder: NSCoder) {
    fatalError("scenes are created in code only")
  }

  override func tick(dt: TimeInterval) {
    if Controls.shared.justConfirmed { router?.startGame(GameStart(character: .darby)) }
  }

  override func tapBegan(_ x: CGFloat, _ y: CGFloat) {
    router?.startGame(GameStart(character: .darby))
  }
}
