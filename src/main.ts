import Phaser from 'phaser'
import { PHYS, VIEW } from './config'
import { BootScene } from './scenes/BootScene'
import { TitleScene } from './scenes/TitleScene'
import { GameScene } from './scenes/GameScene'
import { HudScene } from './scenes/HudScene'
import { gameMusic } from './audio/music'
import { sfx } from './audio/Sfx'

async function checkForUpdates() {
  try {
    const response = await fetch('./version.json?t=' + Date.now())
    const data = await response.json()
    const currentVersion = localStorage.getItem('appVersion')

    if (currentVersion && currentVersion !== data.version) {
      localStorage.setItem('appVersion', data.version)
      window.location.reload()
    } else if (!currentVersion) {
      localStorage.setItem('appVersion', data.version)
    }
  } catch {
    // Offline or no version.json in dev: nothing to do.
  }
}

checkForUpdates()
setInterval(checkForUpdates, 30000)

/** Pixel-perfect view: integer zoom in device pixels, view size within VIEW limits. */
function computeView() {
  const dpr = window.devicePixelRatio || 1
  const wPx = Math.floor(window.innerWidth * dpr)
  const hPx = Math.floor(window.innerHeight * dpr)
  const zoom = Math.max(1, Math.min(Math.floor(hPx / VIEW.minH), Math.floor(wPx / VIEW.minW)))
  const viewW = Math.min(VIEW.maxW, Math.floor(wPx / zoom))
  const viewH = Math.min(VIEW.maxH, Math.floor(hPx / zoom))
  const left = Math.max(0, Math.floor((wPx - viewW * zoom) / 2)) / dpr
  const top = Math.max(0, Math.floor((hPx - viewH * zoom) / 2)) / dpr
  return { dpr, zoom, viewW, viewH, left, top }
}

const view = computeView()

const game = new Phaser.Game({
  type: Phaser.WEBGL,
  parent: 'game',
  width: view.viewW,
  height: view.viewH,
  zoom: view.zoom / view.dpr,
  pixelArt: true,
  roundPixels: true,
  antialias: false,
  backgroundColor: '#000000',
  scale: { mode: Phaser.Scale.NONE },
  input: { activePointers: 4 },
  render: { powerPreference: 'high-performance' },
  physics: {
    default: 'arcade',
    arcade: { gravity: { x: 0, y: PHYS.gravity }, debug: false },
  },
  scene: [BootScene, TitleScene, GameScene, HudScene],
})

// Dev aid for the console and browser-driven playtests.
if (import.meta.env.DEV) Object.assign(window, { game })

function placeCanvas(v: ReturnType<typeof computeView>) {
  game.canvas.style.left = `${v.left}px`
  game.canvas.style.top = `${v.top}px`
}

function applyView() {
  const v = computeView()
  game.scale.setZoom(v.zoom / v.dpr)
  game.scale.resize(v.viewW, v.viewH)
  placeCanvas(v)
}

game.events.once(Phaser.Core.Events.READY, () => placeCanvas(view))

let resizeQueued = false
function queueResize() {
  if (resizeQueued) return
  resizeQueued = true
  requestAnimationFrame(() => {
    resizeQueued = false
    applyView()
  })
}
window.addEventListener('resize', queueResize)
window.addEventListener('orientationchange', () => setTimeout(queueResize, 250))
window.visualViewport?.addEventListener('resize', queueResize)

// A tap or key press creates and starts the audio context, then starts any tune waiting for it.
const unlockAudio = () => {
  sfx.unlock()
  gameMusic.resume()
}
for (const type of ['pointerdown', 'touchend', 'keydown']) window.addEventListener(type, unlockAudio, { passive: true })
