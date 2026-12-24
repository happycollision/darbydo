// Background music: the web game's three tracker tunes, rendered once through by
// tools/audio/render-music.sh to Audio/music/track<n>.m4a (with the web game's 0.5
// music gain applied) and looped here. Every tune restarts at its first order, so
// looping the file plays like the web game's endless repeat.
//
// While the user's own music is playing on iPhone or iPad, the game's music stays
// silent and the effects still play (Apple's "secondary audio" hint for games).

import AVFoundation

enum Music {
  private static var player: AVAudioPlayer?
  /// The track asked for, even if its file could not be played.
  private static var track: Int?
  /// Between `pause` and `resume`: the app is in the background.
  private static var paused = false
  #if os(iOS)
  private static var hintObserver: NSObjectProtocol?
  #endif

  /// Starts looping track 1, 2 or 3 (LevelDef.music). Asking for the track already playing does nothing.
  static func play(_ track: Int) {
    guard !DevOptions.shared.mute, track != self.track else { return }
    stop()
    self.track = track
    AudioSession.configure()
    observeOtherAudio()

    guard let url = Bundle.main.url(forResource: "track\(track)", withExtension: "m4a", subdirectory: "Audio/music") else {
      print("Music: Audio/music/track\(track).m4a is missing")
      return
    }
    do {
      let player = try AVAudioPlayer(contentsOf: url)
      player.numberOfLoops = -1
      player.volume = volume
      player.prepareToPlay()
      if !paused { player.play() }
      self.player = player
    } catch {
      print("Music: could not play track\(track).m4a: \(error)")
    }
  }

  static func stop() {
    player?.stop()
    player = nil
    track = nil
  }

  /// The app went to the background.
  static func pause() {
    paused = true
    player?.pause()
  }

  /// The app came back.
  static func resume() {
    paused = false
    guard let player else { return }
    player.volume = volume
    player.play()
  }

  /// Silent while another app's audio asks games to hush their soundtrack.
  private static var volume: Float {
    #if os(iOS)
    return AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint ? 0 : 1
    #else
    return 1
    #endif
  }

  private static func observeOtherAudio() {
    #if os(iOS)
    guard hintObserver == nil else { return }
    hintObserver = NotificationCenter.default.addObserver(
      forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: .main
    ) { _ in
      Music.player?.volume = Music.volume
    }
    #endif
  }
}
