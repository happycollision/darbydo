// The HUD's tweens: the native form of the Phaser `tweens.add` / `tweens.killTweensOf`
// calls in src/scenes/HudScene.ts. They are stepped by `Hud.update(dt:)` rather than
// run as SKActions, so they keep running while GameScene pauses the world, as the web
// HUD scene keeps running while the game scene is paused.

import Foundation

/// Phaser's easing curves, by the names the web HUD uses.
enum HudEase {
  static func linear(_ v: Double) -> Double {
    v
  }

  /// Phaser `Quad.easeOut`.
  static func quadOut(_ v: Double) -> Double {
    v * (2 - v)
  }

  /// Phaser `Quad.easeInOut`.
  static func quadInOut(_ v: Double) -> Double {
    let t = v * 2
    if t < 1 { return 0.5 * t * t }
    let u = t - 1
    return -0.5 * (u * (u - 2) - 1)
  }

  /// Phaser `Back.easeOut` with its default overshoot.
  static func backOut(_ v: Double) -> Double {
    let s = 1.70158
    let t = v - 1
    return t * t * ((s + 1) * t + s) + 1
  }

  /// Phaser `Bounce.easeOut`.
  static func bounceOut(_ v: Double) -> Double {
    if v < 1 / 2.75 { return 7.5625 * v * v }
    if v < 2 / 2.75 {
      let t = v - 1.5 / 2.75
      return 7.5625 * t * t + 0.75
    }
    if v < 2.5 / 2.75 {
      let t = v - 2.25 / 2.75
      return 7.5625 * t * t + 0.9375
    }
    let t = v - 2.625 / 2.75
    return 7.5625 * t * t + 0.984375
  }
}

final class HudTweens {
  private final class Tween {
    let target: ObjectIdentifier
    let duration: Double
    let delay: Double
    let ease: (Double) -> Double
    let apply: (Double) -> Void
    let complete: (() -> Void)?
    var elapsed: Double = 0
    var done = false

    init(
      target: ObjectIdentifier, duration: Double, delay: Double, ease: @escaping (Double) -> Double,
      apply: @escaping (Double) -> Void, complete: (() -> Void)?
    ) {
      self.target = target
      self.duration = duration
      self.delay = delay
      self.ease = ease
      self.apply = apply
      self.complete = complete
    }
  }

  private var tweens: [Tween] = []

  /// Runs `apply` with the eased progress (0 to 1) every step for `duration` ms after
  /// `delay` ms, then `complete`. `target` is what `killTweensOf` matches.
  func add(
    _ target: AnyObject, duration: Double, delay: Double = 0, ease: @escaping (Double) -> Double,
    apply: @escaping (Double) -> Void, complete: (() -> Void)? = nil
  ) {
    tweens.append(
      Tween(
        target: ObjectIdentifier(target), duration: duration, delay: delay, ease: ease, apply: apply,
        complete: complete))
  }

  /// Stops every tween of `target` where it is, without calling `complete`, like Phaser.
  func killTweensOf(_ target: AnyObject) {
    let id = ObjectIdentifier(target)
    for tween in tweens where tween.target == id { tween.done = true }
  }

  /// Advances every tween by `ms` milliseconds.
  func update(_ ms: Double) {
    // Completions may add or kill tweens; new ones start on the next step.
    let current = tweens
    for tween in current where !tween.done {
      tween.elapsed += ms
      let t = tween.elapsed - tween.delay
      if t < 0 { continue }
      let progress = tween.duration > 0 ? min(1, t / tween.duration) : 1
      tween.apply(tween.ease(progress))
      if progress >= 1 {
        tween.done = true
        tween.complete?()
      }
    }
    tweens.removeAll { $0.done }
  }
}
