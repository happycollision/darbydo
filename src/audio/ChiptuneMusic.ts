// XM tracker music player using chiptune3 (libopenmpt)
//
// MUSIC ATTRIBUTION:
// All music tracks by Drozerix - Released to Public Domain
// https://modarchive.org/member.php?84702
//
// Tracks used:
// - cabin_fever.xm (Level 1) - https://modarchive.org/module.php?174833
// - chip_overture.xm (Level 2) - https://modarchive.org/module.php?172185
// - augmented_emotions.xm (Level 3) - https://modarchive.org/module.php?172184

import { ChiptuneJsPlayer } from 'chiptune3'
import { audioContext } from './Sfx'

// Map level numbers to .xm file paths
const LEVEL_TRACKS: Record<number, string> = {
  1: './music/cabin_fever.xm',      // Upbeat adventure (rated 9/10)
  2: './music/chip_overture.xm',    // Mid-game exploration (rated 7/10)
  3: './music/augmented_emotions.xm', // Boss battle (rated 8/10)
}

export class ChiptuneMusic {
  private player: ChiptuneJsPlayer | null = null
  private isPlaying = false
  private currentLevel = 0
  private volume = 0.5
  private initialized = false
  /** The tune to start as soon as the player can play. */
  private pendingPlay: number | null = null

  constructor() {}

  /**
   * Creates the player on the page's one AudioContext, the one the sound effects
   * use. A browser only lets a context make sound once a tap or key press has
   * started it, and main.ts does that for this context on every tap and key press.
   * A context of the player's own would never be started.
   */
  private initPlayer(context: AudioContext) {
    const player = new ChiptuneJsPlayer({
      repeatCount: -1, // Loop forever
      context,
    })
    // Given a context, chiptune3 leaves its output unconnected.
    player.gain.connect(context.destination)
    this.player = player

    player.onInitialized(() => {
      this.initialized = true
      player.setVol(this.volume)
      this.resume()
    })

    player.onEnded(() => {
      // Track ended (shouldn't happen with repeatCount -1)
      this.isPlaying = false
    })

    player.onError((err: { type: string }) => {
      console.error('Chiptune player error:', err.type)
    })
  }

  private playTrack(level: number) {
    if (!this.player || !this.initialized) return

    const trackPath = LEVEL_TRACKS[level] || LEVEL_TRACKS[1]
    this.player.load(trackPath)
    this.isPlaying = true
    this.currentLevel = level
  }

  /**
   * Starts the waiting tune if it can start now. `play` calls this, and main.ts
   * calls it on every tap and key press, because the audio context does not exist
   * before the first one (a level opened with `?play=` starts without one).
   */
  resume() {
    if (this.pendingPlay === null) return
    const context = audioContext()
    if (!context) return
    if (!this.player) {
      this.initPlayer(context)
      return
    }
    if (!this.initialized) return
    const level = this.pendingPlay
    this.pendingPlay = null
    this.playTrack(level)
  }

  play(level: number) {
    // If already playing the same level, don't restart
    if (this.isPlaying && this.currentLevel === level) return

    // Stop current playback
    this.stop()

    this.pendingPlay = level
    this.resume()
  }

  stop() {
    this.isPlaying = false
    this.pendingPlay = null
    if (this.player && this.initialized) {
      this.player.stop()
    }
  }

  setVolume(vol: number) {
    this.volume = Math.max(0, Math.min(1, vol))
    if (this.player) {
      this.player.setVol(this.volume)
    }
  }

  getVolume(): number {
    return this.volume
  }

  isCurrentlyPlaying(): boolean {
    return this.isPlaying
  }

  getCurrentLevel(): number {
    return this.currentLevel
  }

  destroy() {
    this.stop()
    // ChiptuneJsPlayer doesn't have a destroy method, but stopping is sufficient
    this.player = null
    this.initialized = false
  }
}
