// The base of every scene: a low-resolution view with its origin at the top-left,
// scaled up by a whole factor by GameViewController.

import SpriteKit

/// The size of the visible area in game pixels, and how much of each edge the
/// device covers (notch, home indicator, TV overscan), also in game pixels.
struct ViewMetrics: Equatable {
  var width: CGFloat
  var height: CGFloat
  /// Device pixels per game pixel.
  var zoom: CGFloat
  var safeLeft: CGFloat = 0
  var safeRight: CGFloat = 0
  var safeTop: CGFloat = 0
  var safeBottom: CGFloat = 0
}

/// Lets scenes change scene without knowing the view controller.
protocol SceneRouter: AnyObject {
  func showTitle()
  func startGame(_ start: GameStart)
}

class PixelScene: SKScene {
  private(set) var metrics: ViewMetrics
  weak var router: SceneRouter?
  private var lastTime: TimeInterval = 0

  /// Width of the view in game pixels. Layouts read this, as the web game reads `scale.width`.
  var viewW: CGFloat { metrics.width }
  var viewH: CGFloat { metrics.height }

  init(metrics: ViewMetrics) {
    self.metrics = metrics
    super.init(size: CGSize(width: metrics.width, height: metrics.height))
    anchorPoint = CGPoint(x: 0, y: 1)
    scaleMode = .fill
    backgroundColor = .black
  }

  required init?(coder: NSCoder) {
    fatalError("scenes are created in code only")
  }

  /// Called by the view controller when the view's size or safe area changes.
  final func apply(_ metrics: ViewMetrics) {
    guard metrics != self.metrics else { return }
    self.metrics = metrics
    size = CGSize(width: metrics.width, height: metrics.height)
    layoutChanged()
  }

  /// Re-lay out anything that depends on `metrics`.
  func layoutChanged() {}

  /// One frame. `dt` is in seconds, at most 1/20 s.
  func tick(dt: TimeInterval) {}

  /// A finger went down at this screen point (game pixels, y down). GameView calls this on iOS.
  /// Return true when the tap pressed a button or menu item; that finger then never
  /// counts for the touch pad, however long it stays down.
  func tapBegan(_ x: CGFloat, _ y: CGFloat) -> Bool { false }

  final override func update(_ currentTime: TimeInterval) {
    let dt = lastTime == 0 ? 1.0 / 60 : min(currentTime - lastTime, 0.05)
    lastTime = currentTime
    Controls.shared.poll()
    tick(dt: dt)
  }
}
