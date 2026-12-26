// Bundled by render-sfx.sh and run in Chrome. Defines renderAllSfx(), which renders
// every recipe in sfx-recipes.ts with an OfflineAudioContext and returns JSON:
// { "<name>": "<base64 of mono 16-bit little-endian PCM at 44.1 kHz>", ... }.
import { renderSfx, SFX_NAMES } from './sfx-recipes.ts'

const RATE = 44100
// Longer than the longest recipe (bossDown, about 1.01 s).
const RENDER_SECONDS = 2
// Trailing samples quieter than half a 16-bit step round to 0 and are cut off.
const SILENT = 0.5 / 32768

globalThis.renderAllSfx = async () => {
  const out = {}
  for (const name of SFX_NAMES) {
    const ctx = new OfflineAudioContext(1, RATE * RENDER_SECONDS, RATE)
    renderSfx(ctx, name)
    const samples = (await ctx.startRendering()).getChannelData(0)
    let end = samples.length
    while (end > 0 && Math.abs(samples[end - 1]) < SILENT) end--
    const bytes = new Uint8Array(end * 2)
    const view = new DataView(bytes.buffer)
    for (let i = 0; i < end; i++) {
      const s = Math.max(-1, Math.min(1, samples[i]))
      view.setInt16(i * 2, Math.round(s * 32767), true)
    }
    let binary = ''
    for (let i = 0; i < bytes.length; i += 0x8000) {
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000))
    }
    out[name] = btoa(binary)
  }
  return JSON.stringify(out)
}
