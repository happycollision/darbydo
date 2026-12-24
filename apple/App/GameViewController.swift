// Hosts the game's SKView, keeps it pixel-perfect, and switches scenes.
//
// The view is sized like the web game's canvas (src/main.ts): the largest whole
// zoom, in device pixels, that keeps the view at least VIEW.minH lines tall and
// VIEW.minW wide, with the view then filling the screen within the VIEW limits.

import GameController
import SpriteKit
import UIKit

final class GameViewController: GCEventViewController, SceneRouter {
  private let skView = GameView()
  private var metrics = ViewMetrics(width: VIEW.minW, height: VIEW.minH, zoom: 1)
  private var started = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    skView.ignoresSiblingOrder = true
    skView.showsFPS = DevOptions.shared.showFps
    skView.preferredFramesPerSecond = 60
    #if os(iOS)
    skView.isMultipleTouchEnabled = true
    #endif
    view.addSubview(skView)
    Assets.preloadAll()
    Sfx.preload()
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    layoutGameView()
  }

  override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()
    layoutGameView()
  }

  private func layoutGameView() {
    let bounds = view.bounds
    guard bounds.width > 0, bounds.height > 0 else { return }
    let scale = view.window?.screen.scale ?? traitCollection.displayScale
    let wPx = floor(bounds.width * scale)
    let hPx = floor(bounds.height * scale)
    let zoom = max(1, min(floor(hPx / VIEW.minH), floor(wPx / VIEW.minW)))
    let viewW = min(VIEW.maxW, floor(wPx / zoom))
    let viewH = min(VIEW.maxH, floor(hPx / zoom))
    let leftPx = max(0, floor((wPx - viewW * zoom) / 2))
    let topPx = max(0, floor((hPx - viewH * zoom) / 2))
    skView.frame = CGRect(x: leftPx / scale, y: topPx / scale, width: viewW * zoom / scale, height: viewH * zoom / scale)

    // How far the device's safe area reaches into the game view, in game pixels.
    let insets = view.safeAreaInsets
    func inset(_ points: CGFloat, _ marginPx: CGFloat) -> CGFloat {
      max(0, ceil((points * scale - marginPx) / zoom))
    }
    let rightPx = wPx - leftPx - viewW * zoom
    let bottomPx = hPx - topPx - viewH * zoom
    metrics = ViewMetrics(
      width: viewW,
      height: viewH,
      zoom: zoom,
      safeLeft: inset(insets.left, leftPx),
      safeRight: inset(insets.right, rightPx),
      safeTop: inset(insets.top, topPx),
      safeBottom: inset(insets.bottom, bottomPx)
    )

    if let scene = skView.scene as? PixelScene {
      scene.apply(metrics)
    } else if !started {
      // An iPad can lay out once in portrait before it turns to landscape; wait for the real size.
      guard bounds.width >= bounds.height else { return }
      started = true
      if let start = DevOptions.shared.start { startGame(start) } else { showTitle() }
    }
  }

  // MARK: SceneRouter

  func showTitle() {
    present(TitleScene(metrics: metrics))
    // On the title screen the Apple TV remote's Back button leaves the app, as tvOS expects.
    controllerUserInteractionEnabled = true
    UIApplication.shared.isIdleTimerDisabled = false
  }

  func startGame(_ start: GameStart) {
    present(GameScene(metrics: metrics, start: start))
    // In a level, controller input goes only to the game, so Back can pause instead.
    controllerUserInteractionEnabled = false
    // Controller input does not reset the screen saver timer, so keep the screen awake in a level.
    UIApplication.shared.isIdleTimerDisabled = true
  }

  private func present(_ scene: PixelScene) {
    scene.router = self
    skView.presentScene(scene)
  }

  #if os(iOS)
  override var prefersStatusBarHidden: Bool { true }
  override var prefersHomeIndicatorAutoHidden: Bool { true }
  override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
  override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
  #endif
}
