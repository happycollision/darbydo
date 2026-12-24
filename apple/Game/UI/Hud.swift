// The heads-up display. PLACEHOLDER with the final interface; the real HUD replaces this file.

import SpriteKit

/// Drawn in screen coordinates above the world. Reads `HudState` every frame and never writes it.
final class Hud: SKNode {
  private let state: HudState
  private let onCommand: (HudCommand) -> Void

  init(state: HudState, metrics: ViewMetrics, onCommand: @escaping (HudCommand) -> Void) {
    self.state = state
    self.onCommand = onCommand
    super.init()
    zPosition = DEPTH.hud
    layout(metrics)
  }

  required init?(coder: NSCoder) {
    fatalError("Hud is created in code only")
  }

  /// Re-lay out for a new view size or safe area.
  func layout(_ metrics: ViewMetrics) {}

  /// Redraw what changed, and run the pause menu while `state.paused`.
  func update(dt: TimeInterval) {}

  /// A correct letter was hit: fly it from its screen position to its slot.
  func flyLetter(_ fx: FxLetter) {}

  /// A wrong letter was hit: nudge the wanted slot.
  func wrongLetter() {}

  /// A finger went down at this screen point (game pixels, y down).
  func tapBegan(_ x: CGFloat, _ y: CGFloat) {}
}
