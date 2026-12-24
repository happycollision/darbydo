// Sound effects, played from the files that tools/audio/render-sfx.sh renders from the
// web game's recipes (src/audio/Sfx.ts) into Audio/sfx/<name>.wav. The names match
// SfxName in the web game.
//
// The files already include the web game's 0.35 effects gain, and the music files its
// 0.5 music gain, so both play at full volume and keep the web game's balance.
//
// One AVAudioEngine with a few player nodes, every sound decoded into memory at the
// first `play` (or at `preload`), so a sound starts within one render cycle and
// several can play at once.

import AVFoundation
import QuartzCore

enum SfxName: String, CaseIterable {
  case shoot, slingshot, laser, jump, land, letter, wrong, hurt, heart, powerup
  case botShoot, warn, bossHit, bossSwat, bossDown, gateOpen, gateEnter
  case win, lose, select, pause
}

enum Sfx {
  static func play(_ name: SfxName) {
    SfxPlayer.shared?.play(name)
  }

  /// Loads every sound and starts the engine now instead of at the first `play`.
  static func preload() {
    _ = SfxPlayer.shared
  }
}

private final class SfxPlayer {
  /// Nil when muted (`-mute 1`).
  static let shared: SfxPlayer? = DevOptions.shared.mute ? nil : SfxPlayer()

  /// Sounds that can play at once; a further sound cuts off the one that ends first.
  private static let voiceCount = 8
  /// The same sound started again within this many seconds is skipped (as on the web).
  private static let replayGuard: CFTimeInterval = 0.040

  private let engine = AVAudioEngine()
  private var buffers: [SfxName: AVAudioPCMBuffer] = [:]
  private var voices: [AVAudioPlayerNode] = []
  /// When each voice finishes its current sound, in CACurrentMediaTime seconds.
  private var voiceEnds: [CFTimeInterval] = []
  private var lastStart: [SfxName: CFTimeInterval] = [:]
  private var observer: NSObjectProtocol?

  private init() {
    AudioSession.configure()

    var format: AVAudioFormat?
    for name in SfxName.allCases {
      guard let buffer = Self.load(name) else { continue }
      // Every voice is connected with one format; a buffer in another would throw.
      if let format, buffer.format != format {
        print("Sfx: \(name.rawValue).wav has format \(buffer.format), expected \(format); skipped")
        continue
      }
      format = buffer.format
      buffers[name] = buffer
    }
    guard let format else { return }

    for _ in 0..<Self.voiceCount {
      let voice = AVAudioPlayerNode()
      engine.attach(voice)
      engine.connect(voice, to: engine.mainMixerNode, format: format)
      voices.append(voice)
      voiceEnds.append(0)
    }
    // A route change (headphones, AirPlay) stops the engine; start it again.
    observer = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
    ) { [weak self] _ in
      self?.startEngine()
    }
    startEngine()
  }

  func play(_ name: SfxName) {
    guard let buffer = buffers[name] else { return }
    let now = CACurrentMediaTime()
    if let last = lastStart[name], now - last < Self.replayGuard { return }
    lastStart[name] = now

    // After an interruption (a call, Siri) the engine is stopped until asked again.
    if !engine.isRunning {
      startEngine()
      guard engine.isRunning else { return }
    }

    // The voice that is free, or else the one that finishes first.
    var index = 0
    for i in voiceEnds.indices where voiceEnds[i] < voiceEnds[index] {
      index = i
    }
    let voice = voices[index]
    voice.stop()
    voice.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    voice.play()
    voiceEnds[index] = now + Double(buffer.frameLength) / buffer.format.sampleRate
  }

  private func startEngine() {
    guard !voices.isEmpty, !engine.isRunning else { return }
    engine.prepare()
    do {
      try engine.start()
    } catch {
      print("Sfx: could not start the audio engine: \(error)")
    }
  }

  private static func load(_ name: SfxName) -> AVAudioPCMBuffer? {
    guard let url = Bundle.main.url(forResource: name.rawValue, withExtension: "wav", subdirectory: "Audio/sfx") else {
      print("Sfx: Audio/sfx/\(name.rawValue).wav is missing")
      return nil
    }
    do {
      let file = try AVAudioFile(forReading: url)
      guard
        file.length > 0,
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
      else { return nil }
      try file.read(into: buffer)
      return buffer
    } catch {
      print("Sfx: could not read \(name.rawValue).wav: \(error)")
      return nil
    }
  }
}

/// The app's audio session, shared by the effects and the music.
enum AudioSession {
  private static var configured = false

  /// Ambient: plays along with the user's own music instead of stopping it, and on
  /// iPhone and iPad is silenced by the silent switch and the lock screen.
  static func configure() {
    guard !configured else { return }
    configured = true
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.ambient, mode: .default, options: [])
      try session.setActive(true)
    } catch {
      print("Audio session: \(error)")
    }
  }
}
