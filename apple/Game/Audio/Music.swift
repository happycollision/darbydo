// Background music. PLACEHOLDER: the real player replaces these bodies.

enum Music {
  /// Starts looping track 1, 2 or 3 (LevelDef.music). Asking for the track already playing does nothing.
  static func play(_ track: Int) {}
  static func stop() {}
  /// The app went to the background.
  static func pause() {}
  /// The app came back.
  static func resume() {}
}
