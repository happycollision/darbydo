// Launch arguments for testing, the native form of the web game's `?play=` URL
// parameters. Pass them after the bundle ID to `xcrun simctl launch`, for example
// `-play marvin -level 2 -touch 1`.

import Foundation

struct DevOptions {
  static let shared = DevOptions(arguments: ProcessInfo.processInfo.arguments)

  /// `-play <trilby|darby|marvin>`: skip the title screen.
  var play: CharacterKey?
  /// `-level <0-based>`: with `-play`, the level to start on.
  var level = 0
  /// `-touch 1`: show the on-screen buttons even with a controller connected.
  var forceTouch = false
  /// `-fps 1`: show SpriteKit's frame counter.
  var showFps = false
  /// `-mute 1`: no music or sound effects.
  var mute = false
  /// `-script "<steps>"`: scripted input, read by ScriptSource.
  var script: String?
  /// `-weapon <slingshot|blaster>`: start the level holding this weapon.
  var weapon: Weapon?
  /// `-spell <n>`: start with the first n letters already spelled.
  var spell = 0
  /// `-health <n>`: start with this many hearts.
  var health: Int?
  /// `-at <x>`: start the hero at this world x.
  var startX: Double?

  init(arguments: [String]) {
    func value(_ name: String) -> String? {
      guard let index = arguments.firstIndex(of: "-\(name)"), index + 1 < arguments.count else { return nil }
      return arguments[index + 1]
    }
    func flag(_ name: String) -> Bool {
      value(name).map { $0 == "1" || $0 == "true" } ?? false
    }
    play = value("play").flatMap(CharacterKey.init(rawValue:))
    level = value("level").flatMap(Int.init) ?? 0
    forceTouch = flag("touch")
    showFps = flag("fps")
    mute = flag("mute")
    script = value("script")
    weapon = value("weapon").flatMap(Weapon.init(rawValue:))
    spell = value("spell").flatMap(Int.init) ?? 0
    health = value("health").flatMap(Int.init)
    startX = value("at").flatMap(Double.init)
  }

  /// The game to start instead of the title screen, if `-play` was given.
  var start: GameStart? {
    guard let play else { return nil }
    let last = CHARACTERS[play]!.levels.count - 1
    return GameStart(character: play, level: min(max(level, 0), last), health: health ?? COMBAT.startHealth)
  }
}
