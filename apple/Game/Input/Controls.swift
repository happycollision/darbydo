// One per-frame action state merged from every input source: game controllers,
// the Siri Remote, a keyboard, the on-screen touch pad, and scripted input for tests.
// Game code only asks `isDown` and `justPressed`.

import CoreGraphics

enum Action: CaseIterable {
  // Play.
  case left, right, jump, shoot
  /// Pause or resume; on a menu, go back.
  case pause
  // Menus (title screen, pause menu). `jump` or `shoot` confirms.
  case up, down
}

/// Something that can hold actions down. `Controls` asks every source each frame.
protocol InputSource: AnyObject {
  func isDown(_ action: Action) -> Bool
}

/// The on-screen buttons. The HUD sets the zones; PixelScene feeds the fingers.
final class TouchSource: InputSource {
  /// Screen rectangles in game pixels (y down). Empty hides the pad from input.
  var zones: [Action: Box] = [:]
  /// Fingers that are down right now, in screen game pixels.
  var points: [CGPoint] = []

  func isDown(_ action: Action) -> Bool {
    guard let zone = zones[action] else { return false }
    return points.contains { zone.contains($0.x, $0.y) }
  }
}

final class Controls {
  static let shared = Controls()

  let touch = TouchSource()
  /// Controllers, the remote, the keyboard and scripted input.
  private let hardware: [InputSource] = makeInputSources()
  private var hardwareDown: [Action: Bool] = [:]
  private var down: [Action: Bool] = [:]
  private var pressed: [Action: Bool] = [:]
  /// Whether the most recent input was a finger on the screen, not a button or key.
  private var touchWasLast = false

  private init() {}

  /// Call once per frame, before reading. PixelScene does this.
  func poll() {
    for action in Action.allCases {
      // Ask every source: a source forgets a short press once it has reported it.
      let hard = hardware.reduce(false) { $1.isDown(action) || $0 }
      if hard && !(hardwareDown[action] ?? false) { touchWasLast = false }
      hardwareDown[action] = hard
      let now = hard || touch.isDown(action)
      pressed[action] = now && !(down[action] ?? false)
      down[action] = now
    }
  }

  /// A finger went down on the screen. PixelScene calls this.
  func touchBegan() {
    touchWasLast = true
  }

  func isDown(_ action: Action) -> Bool {
    down[action] ?? false
  }

  /// True only on the frame the action went down.
  func justPressed(_ action: Action) -> Bool {
    pressed[action] ?? false
  }

  /// `jump` or `shoot` was just pressed: the "yes" of every menu.
  var justConfirmed: Bool {
    justPressed(.jump) || justPressed(.shoot)
  }

  /// Whether the on-screen buttons should show. Never on Apple TV. On iPhone and iPad
  /// they show while no game controller is connected, and with one connected they
  /// show from a touch until the controller is used again, so a paired controller
  /// left in a drawer cannot take the buttons away.
  var showsTouchButtons: Bool {
    #if os(tvOS)
    return false
    #else
    return DevOptions.shared.forceTouch || touchWasLast || !hasGameController()
    #endif
  }
}
