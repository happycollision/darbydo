// Textures. Everything is loaded from the web game's art in the bundle's assets/
// folder (public/assets in the repository) and drawn with nearest-neighbour
// filtering. Textures are cut once and cached; nothing is created at runtime.

import SpriteKit
import UIKit

enum Assets {
  private static var images: [String: SKTexture] = [:]
  private static var sheets: [String: [SKTexture]] = [:]
  private static var atlases: [String: [String: SKTexture]] = [:]

  // MARK: Named art

  /// A frame of the `ui` atlas, such as "heart_full" or "btn_jump_down".
  static func ui(_ name: String) -> SKTexture {
    atlasFrame("sprites/ui", name)
  }

  /// All frames of a single-row sheet. Keys: a hero ("darby"), an armed hero
  /// ("darby-slingshot", "darby-blaster"), or a `TEX` sheet key.
  static func sheet(_ key: String) -> [SKTexture] {
    if let cached = sheets[key] { return cached }
    let frames = cut(image("sprites/\(key).png"), cell: cellSize(key))
    sheets[key] = frames
    return frames
  }

  /// One frame of a sheet; see `sheet`.
  static func frame(_ key: String, _ index: Int) -> SKTexture {
    sheet(key)[index]
  }

  static var logo: SKTexture { image("sprites/logo.png") }

  // MARK: Theme art

  static func ground(_ theme: ThemeKey) -> SKTexture {
    image("env/\(theme.rawValue)/ground.png")
  }

  /// Platform pieces: 0 left cap, 1 repeating middle, 2 right cap.
  static func platform(_ theme: ThemeKey) -> [SKTexture] {
    let key = "env/\(theme.rawValue)/platform"
    if let cached = sheets[key] { return cached }
    let def = THEMES[theme]!.platform
    let frames = cut(image("\(key).png"), cell: CGSize(width: def.pieceW, height: def.h))
    sheets[key] = frames
    return frames
  }

  /// A prop from the theme's decor atlas, named in `ThemeDef.decor`.
  static func decor(_ theme: ThemeKey, _ name: String) -> SKTexture {
    atlasFrame("env/\(theme.rawValue)/decor", name)
  }

  /// Parallax layer `index` of a theme, far to near.
  static func layer(_ theme: ThemeKey, _ index: Int) -> SKTexture {
    image("env/\(theme.rawValue)/\(THEMES[theme]!.layers[index].file)")
  }

  // MARK: Loading

  /// A whole image by its path under assets/, such as "sprites/logo.png".
  static func image(_ path: String) -> SKTexture {
    if let cached = images[path] { return cached }
    let url = Bundle.main.resourceURL!.appendingPathComponent("assets/\(path)")
    guard let source = UIImage(contentsOfFile: url.path) else { fatalError("missing art: assets/\(path)") }
    let texture = SKTexture(image: source)
    texture.filteringMode = .nearest
    images[path] = texture
    return texture
  }

  /// Loads and cuts every texture up front so no level pauses to decode art.
  static func preloadAll() {
    for hero in CharacterKey.allCases {
      _ = sheet(hero.rawValue)
      for weapon in Weapon.allCases where weapon != .acorn { _ = sheet("\(hero.rawValue)-\(weapon.rawValue)") }
    }
    for key in [TEX.letterbot, TEX.gorilla, TEX.pickups, TEX.weapons, TEX.door, TEX.poof, TEX.boom] { _ = sheet(key) }
    _ = ui("px")
    _ = logo
    for font in Font.allCases { _ = font.glyphs }
    for theme in ThemeKey.allCases {
      _ = ground(theme)
      _ = platform(theme)
      for name in THEMES[theme]!.decor.big + THEMES[theme]!.decor.small { _ = decor(theme, name) }
      for index in THEMES[theme]!.layers.indices { _ = layer(theme, index) }
    }
  }

  // MARK: Cutting

  /// Cuts an image into equal cells, left to right and top to bottom.
  static func cut(_ texture: SKTexture, cell: CGSize) -> [SKTexture] {
    let size = texture.size()
    let cols = Int(size.width / cell.width)
    let rows = Int(size.height / cell.height)
    var frames: [SKTexture] = []
    for row in 0..<rows {
      for col in 0..<cols {
        frames.append(sub(texture, x: CGFloat(col) * cell.width, y: CGFloat(row) * cell.height, w: cell.width, h: cell.height))
      }
    }
    return frames
  }

  /// A sub-rectangle given in pixels from the image's top-left.
  private static func sub(_ texture: SKTexture, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) -> SKTexture {
    let size = texture.size()
    let rect = CGRect(x: x / size.width, y: 1 - (y + h) / size.height, width: w / size.width, height: h / size.height)
    let piece = SKTexture(rect: rect, in: texture)
    piece.filteringMode = .nearest
    return piece
  }

  private static func cellSize(_ key: String) -> CGSize {
    switch key {
    case TEX.letterbot: return CELL.letterbot
    case TEX.gorilla: return CELL.gorilla
    case TEX.pickups: return CELL.pickups
    case TEX.weapons: return CELL.weapons
    case TEX.door: return CELL.door
    case TEX.poof: return CELL.poof
    case TEX.boom: return CELL.boom
    default: return CELL.hero
    }
  }

  // MARK: Atlases

  /// The frame layout the art tools write next to an atlas image (Phaser's JSON hash format).
  private struct AtlasFile: Decodable {
    struct Entry: Decodable {
      struct Rect: Decodable {
        let x: CGFloat
        let y: CGFloat
        let w: CGFloat
        let h: CGFloat
      }
      let frame: Rect
    }
    let frames: [String: Entry]
  }

  private static func atlasFrame(_ path: String, _ name: String) -> SKTexture {
    guard let texture = atlas(path)[name] else { fatalError("no frame \(name) in assets/\(path).json") }
    return texture
  }

  private static func atlas(_ path: String) -> [String: SKTexture] {
    if let cached = atlases[path] { return cached }
    let url = Bundle.main.resourceURL!.appendingPathComponent("assets/\(path).json")
    guard let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(AtlasFile.self, from: data) else {
      fatalError("missing or unreadable atlas: assets/\(path).json")
    }
    let sheet = image("\(path).png")
    var frames: [String: SKTexture] = [:]
    for (name, entry) in file.frames {
      frames[name] = sub(sheet, x: entry.frame.x, y: entry.frame.y, w: entry.frame.w, h: entry.frame.h)
    }
    atlases[path] = frames
    return frames
  }
}
