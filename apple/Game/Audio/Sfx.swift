// Sound effects. PLACEHOLDER: the real player replaces the body of `play`.
// The names match SfxName in src/audio/Sfx.ts of the web game.

enum SfxName: String, CaseIterable {
  case shoot, slingshot, laser, jump, land, letter, wrong, hurt, heart, powerup
  case botShoot, warn, bossHit, bossSwat, bossDown, gateOpen, gateEnter
  case win, lose, select, pause
}

enum Sfx {
  static func play(_ name: SfxName) {}
}
