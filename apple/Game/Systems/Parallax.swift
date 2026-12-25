// Screen-fixed background layers plus a few distant birds. Port of src/systems/Parallax.ts.
// Each layer is a row of copies of its image that wraps by the camera scroll times the
// layer's factor, the native form of the web game's TileSprite with tilePositionX.

import SpriteKit

private let BIRD_COUNT = 3
private let BIRD_FACTOR: CGFloat = 0.15
/// px/s leftward. Faster than the hero's run times BIRD_FACTOR, so a bird never drifts tail-first across the screen.
private let BIRD_SPEED: (min: CGFloat, max: CGFloat) = (16, 24)

private final class Bird {
  let sprite: SKSpriteNode
  var x: CGFloat
  let speed: CGFloat

  init(sprite: SKSpriteNode, x: CGFloat, speed: CGFloat) {
    self.sprite = sprite
    self.x = x
    self.speed = speed
  }
}

private struct Layer {
  let node: SKNode
  let texture: SKTexture
  let w: CGFloat
  let factor: CGFloat
  var copies: [SKSpriteNode]
}

final class Parallax {
  /// Child of the scene, not of the world. GameScene pauses and shakes it with the world.
  let root = SKNode()
  private var layers: [Layer] = []
  private var birds: [Bird] = []
  private var viewW: CGFloat = 0

  init(scene: PixelScene, theme: ThemeKey) {
    let def = THEMES[theme]!
    scene.backgroundColor = SKColor(css: def.skyColor)
    scene.addChild(root)
    for (i, layer) in def.layers.enumerated() {
      let node = SKNode()
      node.zPosition = DEPTH.bg + CGFloat(i * 2)
      root.addChild(node)
      layers.append(Layer(node: node, texture: Assets.layer(theme, i), w: layer.w, factor: layer.factor, copies: []))
    }
    let bird = Anims.get("bird")
    for i in 0..<BIRD_COUNT {
      let sprite = SKSpriteNode(texture: bird.frames[0])
      sprite.zPosition = DEPTH.bg + 1
      // `play({ key: 'bird', startFrame: i % 2 })`: start the two-frame loop on frame i % 2.
      let start = i % bird.frames.count
      let frames = Array(bird.frames[start...] + bird.frames[..<start])
      sprite.texture = frames[0]
      sprite.run(.repeatForever(.animate(with: frames, timePerFrame: 1 / bird.fps)))
      root.addChild(sprite)
      birds.append(Bird(sprite: sprite, x: phaserBetween(0, 600), speed: phaserBetween(BIRD_SPEED.min, BIRD_SPEED.max)))
    }
    resize(width: scene.viewW, height: scene.viewH)
  }

  func resize(width: CGFloat, height: CGFloat) {
    viewW = width
    for i in layers.indices {
      // Enough copies to cover the view at any wrap offset.
      let needed = Int((width / layers[i].w).rounded(.up)) + 1
      while layers[i].copies.count < needed {
        let copy = SKSpriteNode(texture: layers[i].texture)
        copy.setOrigin(0, 0)
        layers[i].node.addChild(copy)
        layers[i].copies.append(copy)
      }
      for (k, copy) in layers[i].copies.enumerated() { copy.isHidden = k >= needed }
      layers[i].node.place(0, height - WORLD_H)
    }
    for (i, b) in birds.enumerated() {
      b.sprite.place(b.sprite.gx, max(8, height - WORLD_H + 28 + CGFloat(i) * 17))
    }
  }

  /// `dt` in seconds, `scrollX` the camera's scroll.
  func update(dt: CGFloat, scrollX: CGFloat) {
    for layer in layers {
      let tile = (scrollX * layer.factor).rounded()
      var offset = tile.truncatingRemainder(dividingBy: layer.w)
      if offset < 0 { offset += layer.w }
      for (k, copy) in layer.copies.enumerated() { copy.place(CGFloat(k) * layer.w - offset, 0) }
    }
    let span = viewW + 32
    for b in birds {
      b.x -= b.speed * dt
      let sx = phaserWrap(b.x - scrollX * BIRD_FACTOR, -16, span - 16)
      b.sprite.place(sx.rounded(), b.sprite.gy)
    }
  }
}
