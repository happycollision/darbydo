// Retro 16-bit style sound effects, synthesized at runtime with the Web Audio API.
// No audio files. Each effect is a small recipe of square/triangle/saw/sine tones
// and filtered noise bursts, scheduled on the AudioContext clock.

export type SfxName =
  | 'shoot' | 'slingshot' | 'laser' | 'jump' | 'land' | 'letter' | 'wrong' | 'hurt' | 'heart' | 'powerup'
  | 'botShoot' | 'warn' | 'bossHit' | 'bossSwat' | 'bossDown' | 'gateOpen' | 'gateEnter'
  | 'win' | 'lose' | 'select' | 'pause'

type Wave = 'square' | 'triangle' | 'sawtooth' | 'sine'

// Exponential ramps cannot reach 0, so silence is 0.0001.
const SILENT = 0.0001
const ATTACK = 0.005
// Same sound started again within this many ms is skipped (limits overlap).
const REPLAY_GUARD_MS = 40
const MASTER_GAIN = 0.35

interface AudioState {
  ctx: AudioContext
  master: GainNode
  noiseBuffer: AudioBuffer
}

let audio: AudioState | null = null
// Set only while renderSfx schedules a recipe on another context.
let renderTarget: Omit<AudioState, 'ctx'> & { ctx: BaseAudioContext } | null = null
const lastStartMs: Partial<Record<SfxName, number>> = {}

function makeNoiseBuffer(ctx: BaseAudioContext): AudioBuffer {
  const buffer = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate)
  const data = buffer.getChannelData(0)
  for (let i = 0; i < data.length; i++) {
    data[i] = Math.random() * 2 - 1
  }
  return buffer
}

// One oscillator with an exponential pitch sweep and a short enveloped gain.
function tone(
  type: Wave,
  freqStart: number,
  freqEnd: number,
  startOffset: number,
  duration: number,
  gain: number,
): void {
  const out = renderTarget ?? audio
  if (!out) return
  const { ctx, master } = out
  const t0 = ctx.currentTime + startOffset

  const osc = ctx.createOscillator()
  osc.type = type
  osc.frequency.setValueAtTime(freqStart, t0)
  osc.frequency.exponentialRampToValueAtTime(freqEnd, t0 + duration)

  const env = ctx.createGain()
  env.gain.setValueAtTime(SILENT, t0)
  env.gain.exponentialRampToValueAtTime(gain, t0 + ATTACK)
  env.gain.exponentialRampToValueAtTime(SILENT, t0 + duration)

  osc.connect(env)
  env.connect(master)
  osc.start(t0)
  osc.stop(t0 + duration + 0.01)
}

// Filtered white noise burst; the lowpass cutoff sweeps between the two frequencies.
function noise(
  startOffset: number,
  duration: number,
  gain: number,
  filterFreqStart: number,
  filterFreqEnd: number,
): void {
  const out = renderTarget ?? audio
  if (!out) return
  const { ctx, master, noiseBuffer } = out
  const t0 = ctx.currentTime + startOffset

  const src = ctx.createBufferSource()
  src.buffer = noiseBuffer

  const filter = ctx.createBiquadFilter()
  filter.type = 'lowpass'
  filter.frequency.setValueAtTime(filterFreqStart, t0)
  filter.frequency.exponentialRampToValueAtTime(filterFreqEnd, t0 + duration)

  const env = ctx.createGain()
  env.gain.setValueAtTime(SILENT, t0)
  env.gain.exponentialRampToValueAtTime(gain, t0 + ATTACK)
  env.gain.exponentialRampToValueAtTime(SILENT, t0 + duration)

  src.connect(filter)
  filter.connect(env)
  env.connect(master)
  src.start(t0)
  src.stop(t0 + duration + 0.01)
}

const RECIPES: Record<SfxName, () => void> = {
  shoot: () => {
    tone('triangle', 520, 300, 0, 0.08, 0.4)
  },
  laser: () => {
    tone('square', 1900, 700, 0, 0.07, 0.3)
    tone('sine', 2600, 1300, 0, 0.05, 0.2)
  },
  slingshot: () => {
    tone('square', 1200, 400, 0, 0.12, 0.4)
    tone('square', 800, 300, 0.03, 0.10, 0.3)
  },
  jump: () => {
    tone('square', 260, 620, 0, 0.14, 0.4)
  },
  land: () => {
    noise(0, 0.05, 0.25, 800, 200)
  },
  letter: () => {
    const notes = [784, 988, 1175, 1568]
    notes.forEach((freq, i) => {
      const last = i === notes.length - 1
      tone('square', freq, freq, i * 0.07, last ? 0.18 : 0.07, 0.4)
    })
  },
  wrong: () => {
    tone('sawtooth', 160, 110, 0, 0.22, 0.4)
    tone('square', 164, 112, 0, 0.22, 0.2)
  },
  hurt: () => {
    tone('square', 440, 110, 0, 0.25, 0.5)
    noise(0, 0.12, 0.3, 2000, 300)
  },
  heart: () => {
    tone('triangle', 1047, 1047, 0, 0.10, 0.5)
    tone('triangle', 1568, 1568, 0.08, 0.10, 0.5)
  },
  powerup: () => {
    const notes = [523, 659, 784, 1047, 1319]
    notes.forEach((freq, i) => {
      tone('square', freq, freq, i * 0.06, 0.08, 0.4)
    })
  },
  botShoot: () => {
    tone('triangle', 600, 200, 0, 0.15, 0.45)
  },
  warn: () => {
    tone('square', 1100, 1100, 0, 0.06, 0.3)
    tone('square', 1100, 1100, 0.12, 0.06, 0.3)
  },
  bossHit: () => {
    noise(0, 0.10, 0.4, 3000, 500)
    tone('square', 180, 90, 0, 0.12, 0.5)
  },
  bossSwat: () => {
    noise(0, 0.25, 0.5, 300, 2500)
  },
  bossDown: () => {
    for (let i = 0; i < 6; i++) {
      noise(i * 0.15, 0.18, 0.5, 2500, 200)
    }
    tone('sawtooth', 220, 40, 0, 1.0, 0.4)
  },
  gateOpen: () => {
    tone('triangle', 400, 1200, 0, 0.5, 0.35)
    tone('square', 800, 2400, 0.1, 0.4, 0.15)
  },
  gateEnter: () => {
    tone('sine', 1200, 300, 0, 0.4, 0.4)
  },
  win: () => {
    const notes = [523, 659, 784, 1047, 784, 1047]
    const offsets = [0, 0.12, 0.24, 0.36, 0.54, 0.66]
    notes.forEach((freq, i) => {
      const dur = i === notes.length - 1 ? 0.5 : 0.11
      tone('square', freq, freq, offsets[i], dur, 0.45)
      tone('triangle', freq / 2, freq / 2, offsets[i], dur, 0.3)
    })
  },
  lose: () => {
    const notes = [392, 330, 262, 196]
    notes.forEach((freq, i) => {
      const last = i === notes.length - 1
      tone('triangle', freq, freq, i * 0.16, last ? 0.4 : 0.15, 0.45)
    })
  },
  select: () => {
    tone('square', 660, 660, 0, 0.06, 0.35)
    tone('square', 990, 990, 0.06, 0.06, 0.35)
  },
  pause: () => {
    tone('square', 880, 880, 0, 0.07, 0.3)
    tone('square', 660, 660, 0.08, 0.07, 0.3)
  },
}

/** The page's one AudioContext, shared with the music. Null until the first `sfx.unlock()`. */
export function audioContext(): AudioContext | null {
  return audio?.ctx ?? null
}

export const SFX_NAMES = Object.keys(RECIPES) as SfxName[]

/**
 * Schedules one recipe at time 0 on the given context, through the same master gain
 * the game uses. Only tools/audio/render-sfx uses this, with an OfflineAudioContext,
 * to render the sound files of the native apps.
 */
export function renderSfx(ctx: BaseAudioContext, name: SfxName): void {
  const master = ctx.createGain()
  master.gain.value = MASTER_GAIN
  master.connect(ctx.destination)
  renderTarget = { ctx, master, noiseBuffer: makeNoiseBuffer(ctx) }
  try {
    RECIPES[name]()
  } finally {
    renderTarget = null
  }
}

export const sfx: { muted: boolean; unlock(): void; play(name: SfxName): void } = {
  muted: false,

  unlock(): void {
    try {
      if (!audio) {
        const w = window as unknown as {
          AudioContext?: typeof AudioContext
          webkitAudioContext?: typeof AudioContext
        }
        const Ctor = w.AudioContext ?? w.webkitAudioContext
        if (!Ctor) return
        const ctx = new Ctor()
        const master = ctx.createGain()
        master.gain.value = MASTER_GAIN
        master.connect(ctx.destination)
        audio = { ctx, master, noiseBuffer: makeNoiseBuffer(ctx) }
      }
      if (audio.ctx.state === 'suspended') {
        void audio.ctx.resume().catch(() => {})
      }
    } catch {
      // Audio is optional; the game must keep running without it.
    }
  },

  play(name: SfxName): void {
    try {
      if (!audio || audio.ctx.state !== 'running' || sfx.muted) return
      const now = performance.now()
      const last = lastStartMs[name]
      if (last !== undefined && now - last < REPLAY_GUARD_MS) return
      lastStartMs[name] = now
      RECIPES[name]()
    } catch {
      // Never let a sound effect break gameplay.
    }
  },
}
