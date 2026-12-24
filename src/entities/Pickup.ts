import Phaser from 'phaser'
import { DEPTH, GROUND_Y, TEX, WORLD_W } from '../config'

export type PickupKind = 'heart' | 'bigHeart' | 'slingshot' | 'blaster'

const LOOK: Record<PickupKind, { tex: string; frame: number }> = {
  heart: { tex: TEX.pickups, frame: 0 },
  bigHeart: { tex: TEX.pickups, frame: 1 },
  slingshot: { tex: TEX.weapons, frame: 0 },
  blaster: { tex: TEX.weapons, frame: 1 },
}
/** Where each weapon pickup may appear, as fractions of the world width. */
const WEAPON_SPANS: { kind: PickupKind; from: number; to: number }[] = [
  { kind: 'slingshot', from: 0.25, to: 0.45 },
  { kind: 'blaster', from: 0.55, to: 0.75 },
]
const HEART_KINDS: PickupKind[] = ['heart', 'bigHeart', 'heart', 'bigHeart', 'heart']
/** Half size of the touch box around a pickup's centre. */
const HALF = 8
const BOB_PX = 2
const BOB_MS = 450
/** Pickup centre above a standing surface, and the highest a jump comfortably reaches. */
const LIFT = 14
const JUMP_LIFT = 40

export class Pickup {
  readonly sprite: Phaser.GameObjects.Sprite
  taken = false
  private phase = Math.random() * Math.PI * 2

  constructor(
    scene: Phaser.Scene,
    readonly kind: PickupKind,
    x: number,
    private baseY: number,
  ) {
    this.sprite = scene.add.sprite(x, baseY, LOOK[kind].tex, LOOK[kind].frame).setDepth(DEPTH.pickup)
  }

  update(now: number) {
    this.sprite.y = this.baseY + Math.round(Math.sin(now / BOB_MS + this.phase) * BOB_PX)
  }

  overlaps(left: number, top: number, right: number, bottom: number): boolean {
    const s = this.sprite
    return right > s.x - HALF && left < s.x + HALF && bottom > s.y - HALF && top < s.y + HALF
  }

  take() {
    this.taken = true
    this.sprite.setVisible(false)
  }
}

type Surface = { left: number; right: number; y: number }

/** Five hearts over the middle 60% of the world, plus one slingshot and one blaster when wanted. */
export function spawnPickups(scene: Phaser.Scene, canJump: boolean, surfaces: Surface[], withWeapons: boolean): Pickup[] {
  const from = WORLD_W * 0.2
  const zoneW = (WORLD_W * 0.6) / HEART_KINDS.length
  const pickups = HEART_KINDS.map((kind, i) => {
    const x = Math.round(from + zoneW * i + Phaser.Math.Between(12, zoneW - 12))
    return new Pickup(scene, kind, x, pickY(x, canJump, surfaces))
  })
  if (withWeapons) {
    for (const { kind, from: a, to: b } of WEAPON_SPANS) {
      const x = Phaser.Math.Between(Math.round(WORLD_W * a), Math.round(WORLD_W * b))
      pickups.push(new Pickup(scene, kind, x, pickY(x, canJump, surfaces)))
    }
  }
  return pickups
}

function pickY(x: number, canJump: boolean, surfaces: Surface[]): number {
  if (!canJump) return GROUND_Y - LIFT
  const over = surfaces.find((s) => x >= s.left + 4 && x <= s.right - 4)
  if (over && Math.random() < 0.6) return over.y - LIFT
  return GROUND_Y - Phaser.Math.Between(LIFT, JUMP_LIFT)
}
