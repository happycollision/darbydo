// Input sources other than touch: game controllers and the Siri Remote
// (GamepadSource), a hardware keyboard (KeyboardSource) and scripted input for
// tests (ScriptSource). All of them read the GameController framework's current
// state when asked, and latch presses so one shorter than a frame still counts.

import GameController

/// Every source besides the touch pad, created once at launch.
func makeInputSources() -> [InputSource] {
  var sources: [InputSource] = [GamepadSource(), KeyboardSource()]
  if let script = DevOptions.shared.script {
    sources.append(ScriptSource(script))
  }
  return sources
}

/// Whether a game controller with a full button set is connected.
func hasGameController() -> Bool {
  GCController.controllers().contains { $0.extendedGamepad != nil }
}

/// Remembers presses that happened between two polls, so a press that went down
/// and up again within one frame still reads as down for one frame.
final class PressLatch {
  private var latched = Set<Action>()

  func note(_ action: Action) {
    latched.insert(action)
  }

  /// True once after `note`, then false until the next `note`.
  func take(_ action: Action) -> Bool {
    latched.remove(action) != nil
  }
}
