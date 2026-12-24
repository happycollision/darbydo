import Phaser from 'phaser'

export type Action = 'left' | 'right' | 'jump' | 'shoot'

const ACTIONS: Action[] = ['left', 'right', 'jump', 'shoot']
const KEYS: Record<Action, string[]> = {
  left: ['LEFT', 'A'],
  right: ['RIGHT', 'D'],
  jump: ['UP', 'W', 'Z'],
  shoot: ['SPACE', 'X'],
}
/** Touch pointers tracked at once (move + jump + shoot + one spare). */
const TOUCH_POINTERS = 4
/** Shared by every Controls instance so the touch buttons stay up across level restarts. */
let touchSeen = new URLSearchParams(window.location.search).has('touch')

/** Keyboard plus multi-touch zones, merged into one per-frame action state. */
export class Controls {
  private readonly input: Phaser.Input.InputPlugin
  private keys: Record<Action, Phaser.Input.Keyboard.Key[]> = { left: [], right: [], jump: [], shoot: [] }
  private zones: Partial<Record<Action, Phaser.Geom.Rectangle>> = {}
  private down: Record<Action, boolean> = { left: false, right: false, jump: false, shoot: false }
  private pressed: Record<Action, boolean> = { left: false, right: false, jump: false, shoot: false }
  private touched: Record<Action, boolean> = { left: false, right: false, jump: false, shoot: false }

  constructor(scene: Phaser.Scene) {
    this.input = scene.input
    const missing = TOUCH_POINTERS - this.input.manager.pointersTotal
    if (missing > 0) this.input.addPointer(missing)
    const kb = this.input.keyboard
    if (kb) for (const a of ACTIONS) this.keys[a] = KEYS[a].map((k) => kb.addKey(k))
    window.addEventListener('touchstart', this.onTouchStart, { passive: true })
  }

  private onTouchStart = (): void => {
    touchSeen = true
  }

  get touchSeen(): boolean {
    return touchSeen
  }

  setTouchZones(zones: Partial<Record<Action, Phaser.Geom.Rectangle>>): void {
    this.zones = zones
  }

  poll(): void {
    this.pollTouch()
    for (const a of ACTIONS) {
      const now = this.touched[a] || this.keys[a].some((k) => k.isDown)
      this.pressed[a] = now && !this.down[a]
      this.down[a] = now
    }
  }

  isDown(a: Action): boolean {
    return this.down[a]
  }

  justPressed(a: Action): boolean {
    return this.pressed[a]
  }

  destroy(): void {
    const kb = this.input.keyboard
    if (kb) for (const a of ACTIONS) for (const k of this.keys[a]) kb.removeKey(k, true)
    this.keys = { left: [], right: [], jump: [], shoot: [] }
    this.zones = {}
    window.removeEventListener('touchstart', this.onTouchStart)
  }

  private pollTouch(): void {
    for (const a of ACTIONS) this.touched[a] = false
    for (const p of this.input.manager.pointers) {
      if (!p.isDown) continue
      if (p.wasTouch) touchSeen = true
      if (!touchSeen) continue
      for (const a of ACTIONS) {
        const z = this.zones[a]
        if (z && p.x >= z.x && p.x < z.right && p.y >= z.y && p.y < z.bottom) this.touched[a] = true
      }
    }
  }
}
