// Scripted input for tests, from `-script "<steps>"` (DevOptions.script).
//
// Steps are separated by `;`:
//   wait:<ms>            wait
//   down:<action>        hold an action down, without waiting
//   up:<action>          let it go, without waiting
//   tap:<action>         hold it for 80 ms, and wait for that
//   hold:<action>:<ms>   hold it for that long, and wait for that
// Action names are the `Action` case names (left, right, jump, shoot, pause, up, down).
// The timeline starts the first time the source is polled and runs on wall-clock time.
// Example: wait:1500;down:right;wait:1200;tap:jump;wait:400;tap:shoot;up:right

import Foundation
import QuartzCore

final class ScriptSource: InputSource {
  private static let tapMs = 80.0

  private struct Change {
    let atMs: Double
    let action: Action
    let down: Bool
  }

  /// In time order.
  private let changes: [Change]
  private var next = 0
  private var startTime: CFTimeInterval?
  private var held = Set<Action>()
  private let latch = PressLatch()

  init(_ script: String) {
    changes = Self.parse(script)
  }

  func isDown(_ action: Action) -> Bool {
    let now = CACurrentMediaTime()
    let start = startTime ?? now
    startTime = start
    let elapsedMs = (now - start) * 1000
    while next < changes.count, changes[next].atMs <= elapsedMs {
      let change = changes[next]
      if change.down {
        held.insert(change.action)
        // A tap that started and ended since the last poll still counts once.
        latch.note(change.action)
      } else {
        held.remove(change.action)
      }
      next += 1
    }
    let latched = latch.take(action)
    return held.contains(action) || latched
  }

  private static func parse(_ script: String) -> [Change] {
    var changes: [Change] = []
    var timeMs = 0.0
    for rawStep in script.split(separator: ";") {
      let step = rawStep.trimmingCharacters(in: .whitespaces)
      if step.isEmpty { continue }
      let parts = step.split(separator: ":", omittingEmptySubsequences: false).map { String($0) }
      let action = parts.count > 1 ? Action.named(parts[1]) : nil
      switch (parts[0], parts.count) {
      case ("wait", 2):
        if let ms = Double(parts[1]) {
          timeMs += ms
          continue
        }
      case ("down", 2):
        if let action {
          changes.append(Change(atMs: timeMs, action: action, down: true))
          continue
        }
      case ("up", 2):
        if let action {
          changes.append(Change(atMs: timeMs, action: action, down: false))
          continue
        }
      case ("tap", 2):
        if let action {
          changes.append(Change(atMs: timeMs, action: action, down: true))
          timeMs += tapMs
          changes.append(Change(atMs: timeMs, action: action, down: false))
          continue
        }
      case ("hold", 3):
        if let action, let ms = Double(parts[2]) {
          changes.append(Change(atMs: timeMs, action: action, down: true))
          timeMs += ms
          changes.append(Change(atMs: timeMs, action: action, down: false))
          continue
        }
      default:
        break
      }
      print("ScriptSource: ignoring step '\(step)'")
    }
    return changes
  }
}

private extension Action {
  static func named(_ name: String) -> Action? {
    allCases.first { "\($0)" == name }
  }
}
