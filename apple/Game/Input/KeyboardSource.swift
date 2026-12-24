// A hardware keyboard: iPad keyboards and the simulator. Arrows and WASD move;
// Up, W and Z jump; Space and X shoot; P and Escape pause; Return confirms (as jump).
// Up and Down (arrows, W and S) also give `.up` and `.down` for menus.

import GameController

final class KeyboardSource: InputSource {
  private static let keys: [Action: [GCKeyCode]] = [
    .left: [.leftArrow, .keyA],
    .right: [.rightArrow, .keyD],
    .up: [.upArrow, .keyW],
    .down: [.downArrow, .keyS],
    .jump: [.upArrow, .keyW, .keyZ, .returnOrEnter, .keypadEnter],
    .shoot: [.spacebar, .keyX],
    .pause: [.keyP, .escape],
  ]

  private let latch = PressLatch()
  private var observer: NSObjectProtocol?

  init() {
    if let keyboard = GCKeyboard.coalesced {
      configure(keyboard)
    }
    observer = NotificationCenter.default.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] note in
      guard let keyboard = note.object as? GCKeyboard else { return }
      self?.configure(keyboard)
    }
  }

  deinit {
    if let observer {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  func isDown(_ action: Action) -> Bool {
    let latched = latch.take(action)
    guard let input = GCKeyboard.coalesced?.keyboardInput, let codes = Self.keys[action] else { return latched }
    for code in codes where input.button(forKeyCode: code)?.isPressed == true {
      return true
    }
    return latched
  }

  private func configure(_ keyboard: GCKeyboard) {
    keyboard.keyboardInput?.keyChangedHandler = { [weak self] _, _, keyCode, pressed in
      guard let self, pressed else { return }
      for (action, codes) in Self.keys where codes.contains(keyCode) {
        self.latch.note(action)
      }
    }
  }
}
