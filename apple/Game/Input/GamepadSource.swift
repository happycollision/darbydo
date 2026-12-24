// Game controllers and the Siri Remote, merged into one player.
//
// Game controllers (any controller with an extendedGamepad: Xbox, PlayStation,
// Switch and compatible pads): d-pad or left stick move, A jumps, X, B, the right
// shoulder and the right trigger shoot, Menu pauses.
//
// Siri Remote (a controller with only a microGamepad, on tvOS): the touch surface
// moves, clicking it (buttonA) jumps, Play/Pause (buttonX) shoots, Back/Menu pauses.
//
// How the remote is read, and why:
//
// - reportsAbsoluteDpadValues = true. With the default (false) the first point a
//   finger touches becomes the centre, so a child who puts a thumb down on the left
//   edge and keeps it there reads as no direction at all; she would have to swipe and
//   then hold still. With absolute values the reading is the thumb's position from
//   the physical centre of the pad, so "thumb on the left side" means left for as long
//   as the thumb stays there, which is what a 3-year-old does. Clicking to jump
//   presses where the thumb already is, so the direction holds through the click.
//   https://developer.apple.com/documentation/gamecontroller/gcmicrogamepad/reportsabsolutedpadvalues
//
// - allowsRotation = false. Rotation swaps the axes when the first-generation remote
//   is turned sideways; a small child tilts the remote about while playing, and the
//   directions must not change under her thumb. The second-generation remote has no
//   motion sensors and always reports false anyway.
//   https://developer.apple.com/documentation/gamecontroller/gcmicrogamepad/allowsrotation
//   https://developer.apple.com/documentation/gamecontroller/gcdirectionalgamepad
//
// - The second-generation remote (a GCDirectionalGamepad) reports, as microGamepad.dpad,
//   touches anywhere on its clickpad, outer ring and centre alike, and as buttonA a
//   click anywhere on it. It also reports clicks on the outer ring as an 8-way digital
//   dpad, GCInputDirectionalCardinalDpad, and clicks on the centre as
//   GCInputDirectionalCenterButton. So the same rule works on both generations: the
//   thumb's position on the surface gives the direction, a click anywhere jumps. The
//   ring's cardinal dpad also gives a direction, so a child who presses and holds the
//   left of the ring moves left even if the touch reading drifts; that press also holds
//   buttonA, which gives one jump, as any click does. Using the centre button alone
//   as jump was rejected: a thumb holding a direction is on the ring, so it could
//   never jump without letting go of the direction.
//   https://developer.apple.com/documentation/gamecontroller/letting-players-use-their-second-generation-siri-remote-as-a-game-controller
//   https://developer.apple.com/documentation/gamecontroller/directional-gamepad-input-names
//
// - A touch direction turns on past `touchOn` from the centre and off only inside
//   `touchOff`, so a resting thumb near the threshold, or the small slide of the
//   touch point during a click, does not make the hero stutter.
//
// Directions are read live; buttons are also latched from the value-changed handlers
// (called on the main queue, GCController.handlerQueue's default), which catches the
// Menu button's very short press.

import GameController

final class GamepadSource: InputSource {
  /// Left stick deflection that counts as a direction.
  private static let stickThreshold: Float = 0.4
  /// Siri Remote touch position, from the centre (-1...1), that turns a direction on.
  private static let touchOn: Float = 0.3
  /// Position inside which a direction that is on turns off again.
  private static let touchOff: Float = 0.15

  private let latch = PressLatch()
  /// Per remote, the touch direction last reported on each axis: -1, 0 or 1.
  private var touchX: [ObjectIdentifier: Int] = [:]
  private var touchY: [ObjectIdentifier: Int] = [:]
  private var observers: [NSObjectProtocol] = []

  init() {
    for controller in GCController.controllers() {
      configure(controller)
    }
    let center = NotificationCenter.default
    observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
      guard let controller = note.object as? GCController else { return }
      self?.configure(controller)
    })
    observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
      guard let controller = note.object as? GCController else { return }
      self?.touchX[ObjectIdentifier(controller)] = nil
      self?.touchY[ObjectIdentifier(controller)] = nil
    })
  }

  deinit {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  func isDown(_ action: Action) -> Bool {
    let latched = latch.take(action)
    for controller in GCController.controllers() {
      if let pad = controller.extendedGamepad {
        if Self.padDown(pad, action) { return true }
      } else if let remote = controller.microGamepad {
        if remoteDown(controller, remote, action) { return true }
      }
    }
    return latched
  }

  private func configure(_ controller: GCController) {
    if let pad = controller.extendedGamepad {
      pad.valueChangedHandler = { [weak self] pad, _ in
        guard let self else { return }
        for action in Action.allCases where Self.padDown(pad, action) {
          self.latch.note(action)
        }
      }
      pad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
        if pressed { self?.latch.note(.pause) }
      }
    } else if let remote = controller.microGamepad {
      remote.reportsAbsoluteDpadValues = true
      remote.allowsRotation = false
      remote.valueChangedHandler = { [weak self] remote, _ in
        guard let self else { return }
        if remote.buttonA.isPressed { self.latch.note(.jump) }
        if remote.buttonX.isPressed { self.latch.note(.shoot) }
        if remote.buttonMenu.isPressed { self.latch.note(.pause) }
      }
      remote.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
        if pressed { self?.latch.note(.pause) }
      }
    }
  }

  private static func padDown(_ pad: GCExtendedGamepad, _ action: Action) -> Bool {
    let dpad = pad.dpad
    let stick = pad.leftThumbstick
    let threshold = stickThreshold
    switch action {
    case .left: return dpad.left.isPressed || stick.xAxis.value <= -threshold
    case .right: return dpad.right.isPressed || stick.xAxis.value >= threshold
    case .up: return dpad.up.isPressed || stick.yAxis.value >= threshold
    case .down: return dpad.down.isPressed || stick.yAxis.value <= -threshold
    case .jump: return pad.buttonA.isPressed
    case .shoot:
      return pad.buttonX.isPressed || pad.buttonB.isPressed
        || pad.rightShoulder.isPressed || pad.rightTrigger.isPressed
    case .pause: return pad.buttonMenu.isPressed
    }
  }

  private func remoteDown(_ controller: GCController, _ remote: GCMicroGamepad, _ action: Action) -> Bool {
    switch action {
    case .left: return remoteX(controller, remote) < 0
    case .right: return remoteX(controller, remote) > 0
    case .up: return remoteY(controller, remote) > 0
    case .down: return remoteY(controller, remote) < 0
    case .jump: return remote.buttonA.isPressed
    case .shoot: return remote.buttonX.isPressed
    case .pause: return remote.buttonMenu.isPressed
    }
  }

  /// The second-generation remote's outer-ring clicks, if this remote has them.
  private static func ring(_ controller: GCController) -> GCControllerDirectionPad? {
    controller.physicalInputProfile.dpads[GCInputDirectionalCardinalDpad]
  }

  private func remoteX(_ controller: GCController, _ remote: GCMicroGamepad) -> Int {
    let id = ObjectIdentifier(controller)
    var direction = Self.touchDirection(remote.dpad.xAxis.value, previous: touchX[id] ?? 0)
    if let ring = Self.ring(controller) {
      if ring.left.isPressed { direction = -1 } else if ring.right.isPressed { direction = 1 }
    }
    touchX[id] = direction
    return direction
  }

  private func remoteY(_ controller: GCController, _ remote: GCMicroGamepad) -> Int {
    let id = ObjectIdentifier(controller)
    var direction = Self.touchDirection(remote.dpad.yAxis.value, previous: touchY[id] ?? 0)
    if let ring = Self.ring(controller) {
      if ring.down.isPressed { direction = -1 } else if ring.up.isPressed { direction = 1 }
    }
    touchY[id] = direction
    return direction
  }

  /// One touch axis as -1, 0 or 1, with hysteresis around the thresholds.
  private static func touchDirection(_ value: Float, previous: Int) -> Int {
    if value <= -touchOn { return -1 }
    if value >= touchOn { return 1 }
    if previous < 0 && value < -touchOff { return -1 }
    if previous > 0 && value > touchOff { return 1 }
    return 0
  }
}
