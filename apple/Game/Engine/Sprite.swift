// Sprites and frame animations. `Anims` mirrors the global animations the web
// game registers in BootScene.createAnimations, under the same keys.

import SpriteKit

struct AnimDef {
  let frames: [SKTexture]
  let fps: Double
  let loops: Bool
}

enum Anims {
  private static var cache: [String: AnimDef] = [:]

  /// Keys: "<hero>-idle|run|jump|shoot|hurt|cry|win", "<hero>-<weapon>-idle|run|jump|shoot|hurt",
  /// "bot-hover", "boss-walk", "poof", "boom", "spark", "star", "star-loop", "muzzle", "acorn",
  /// "bullet-enemy", "bird".
  static func get(_ key: String) -> AnimDef {
    if let def = cache[key] { return def }
    guard let def = build(key) else { fatalError("unknown animation \(key)") }
    cache[key] = def
    return def
  }

  private static func build(_ key: String) -> AnimDef? {
    func sheetAnim(_ sheet: String, _ frames: [Int], fps: Double = 1, loops: Bool = false) -> AnimDef {
      AnimDef(frames: frames.map { Assets.frame(sheet, $0) }, fps: fps, loops: loops)
    }
    func uiAnim(_ prefix: String, _ count: Int, fps: Double, loops: Bool = false) -> AnimDef {
      AnimDef(frames: (0..<count).map { Assets.ui("\(prefix)\($0)") }, fps: fps, loops: loops)
    }
    switch key {
    case "bot-hover": return sheetAnim(TEX.letterbot, [BOT_FRAME.hoverA, BOT_FRAME.hoverB], fps: 4, loops: true)
    case "boss-walk": return sheetAnim(TEX.gorilla, [BOSS_FRAME.walkA, BOSS_FRAME.walkB], fps: 5, loops: true)
    case "poof": return AnimDef(frames: Assets.sheet(TEX.poof), fps: 20, loops: false)
    case "boom": return AnimDef(frames: Assets.sheet(TEX.boom), fps: 18, loops: false)
    case "spark": return uiAnim("spark_", 3, fps: 20)
    case "star": return uiAnim("star_", 4, fps: 12)
    case "star-loop": return uiAnim("star_", 4, fps: 10, loops: true)
    case "muzzle": return uiAnim("muzzle_", 2, fps: 24)
    case "acorn": return uiAnim("acorn_", 4, fps: 14, loops: true)
    case "bullet-enemy": return uiAnim("bullet_enemy_", 2, fps: 10, loops: true)
    case "bird": return uiAnim("bird_", 2, fps: 4, loops: true)
    default: break
    }
    // Hero poses: "<sheet>-<pose>", where the sheet is "darby" or "darby-blaster".
    guard let dash = key.lastIndex(of: "-") else { return nil }
    let sheet = String(key[..<dash])
    let pose = String(key[key.index(after: dash)...])
    let armed = sheet.contains("-")
    switch pose {
    case "idle": return sheetAnim(sheet, [armed ? ARMED_FRAME.idle : HERO_FRAME.idle])
    case "run": return sheetAnim(sheet, armed ? ARMED_FRAME.run : HERO_FRAME.run, fps: 10, loops: true)
    case "jump": return sheetAnim(sheet, [armed ? ARMED_FRAME.jump : HERO_FRAME.jump])
    case "shoot": return sheetAnim(sheet, [armed ? ARMED_FRAME.shoot : HERO_FRAME.shoot])
    case "hurt": return sheetAnim(sheet, [armed ? ARMED_FRAME.hurt : HERO_FRAME.hurt])
    case "cry" where !armed: return sheetAnim(sheet, [HERO_FRAME.cry])
    case "win" where !armed: return sheetAnim(sheet, [HERO_FRAME.win])
    default: return nil
    }
  }
}

/// A textured node that can show a single frame or play a named animation.
/// Animations run as SKActions, so they stop while the node's scene or an ancestor is paused.
class Sprite: SKSpriteNode {
  private static let actionKey = "anim"
  /// The animation set by the last `play`, or nil after `show`.
  private(set) var animKey: String?

  init(_ texture: SKTexture) {
    super.init(texture: texture, color: .white, size: texture.size())
  }

  required init?(coder: NSCoder) {
    fatalError("Sprite is created in code only")
  }

  /// Shows one frame and stops any animation.
  func show(_ texture: SKTexture) {
    removeAction(forKey: Sprite.actionKey)
    animKey = nil
    self.texture = texture
    size = texture.size()
  }

  /// Plays an animation from `Anims`. Asking for the one already playing does nothing
  /// unless `restart` is set. `onComplete` runs after a non-looping animation ends.
  func play(_ key: String, restart: Bool = false, onComplete: (() -> Void)? = nil) {
    if key == animKey && !restart { return }
    let def = Anims.get(key)
    removeAction(forKey: Sprite.actionKey)
    animKey = key
    texture = def.frames[0]
    size = def.frames[0].size()
    if def.frames.count == 1 {
      onComplete?()
      return
    }
    let cycle = SKAction.animate(with: def.frames, timePerFrame: 1 / def.fps, resize: true, restore: false)
    if def.loops {
      run(.repeatForever(cycle), withKey: Sprite.actionKey)
    } else if let onComplete {
      run(.sequence([cycle, .run(onComplete)]), withKey: Sprite.actionKey)
    } else {
      run(cycle, withKey: Sprite.actionKey)
    }
  }
}
