// The SKView the game draws in. On iPhone and iPad it also tracks the fingers on
// the screen for the touch pad.
//
// The view tracks them, not the scene, because a scene is replaced on every level
// start and restart: a finger that is down across the change (a child holding a
// move button while the level restarts) must keep counting, and its release must
// still arrive.

import SpriteKit
import UIKit

final class GameView: SKView {
  #if os(iOS)
  /// Fingers that went down on a button or menu item. They are not touch pad input.
  private var taps = Set<UITouch>()

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    Controls.shared.touchBegan()
    if let scene = scene as? PixelScene {
      for touch in touches {
        let point = gamePoint(touch)
        if scene.tapBegan(point.x, point.y) { taps.insert(touch) }
      }
    }
    syncTouches(event)
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    syncTouches(event)
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    syncTouches(event)
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    syncTouches(event)
  }

  /// Hands the fingers that are down right now to the touch pad.
  private func syncTouches(_ event: UIEvent?) {
    let down = (event?.allTouches ?? []).filter { $0.phase != .ended && $0.phase != .cancelled }
    taps.formIntersection(down)
    Controls.shared.touch.points = down.subtracting(taps).map(gamePoint)
  }

  /// Where a finger is in screen game pixels: origin top-left, y down.
  private func gamePoint(_ touch: UITouch) -> CGPoint {
    let point = touch.location(in: self)
    guard let scene, bounds.width > 0, bounds.height > 0 else { return point }
    return CGPoint(x: point.x * scene.size.width / bounds.width, y: point.y * scene.size.height / bounds.height)
  }
  #endif
}
