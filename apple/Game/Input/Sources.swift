// Input sources other than touch. PLACEHOLDER: the real sources (game controllers,
// Siri Remote, keyboard, scripted input) replace this file.

/// Every source besides the touch pad, created once at launch.
func makeInputSources() -> [InputSource] {
  []
}

/// Whether a game controller with a full button set is connected.
func hasGameController() -> Bool {
  false
}
