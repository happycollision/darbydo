import Phaser from 'phaser'
import { DEPTH, GROUND_Y, TEX, WORLD_W } from '../config'

export type PickupKind = 'heart' | 'bigHeart' | 'spray'

const FRAME: Record<PickupKind, number> = { heart: 0, bigHeart: 1, spray: 2 }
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
    this.sprite = scene.add.sprite(x, baseY, TEX.pickups, FRAME[kind]).setDepth(DEPTH.pickup)
    if (kind === 'spray') this.sprite.play('orb')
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
    this.sprite.setVisible(false).stop()
  }
}

type Surface = { left: number; right: number; y: number }

/** Five hearts over the middle 60% of the world, plus the spray orb in the middle third when wanted. */
export function spawnPickups(scene: Phaser.Scene, canJump: boolean, surfaces: Surface[], withSpray: boolean): Pickup[] {
  const from = WORLD_W * 0.2
  const zoneW = (WORLD_W * 0.6) / HEART_KINDS.length
  const pickups = HEART_KINDS.map((kind, i) => {
    const x = Math.round(from + zoneW * i + Phaser.Math.Between(12, zoneW - 12))
    return new Pickup(scene, kind, x, pickY(x, canJump, surfaces))
  })
  if (withSpray) {
    const x = Phaser.Math.Between(WORLD_W / 3 + 20, (WORLD_W * 2) / 3 - 20)
    pickups.push(new Pickup(scene, 'spray', x, pickY(x, canJump, surfaces)))
  }
  return pickups
}

function pickY(x: number, canJump: boolean, surfaces: Surface[]): number {
  if (!canJump) return GROUND_Y - LIFT
  const over = surfaces.find((s) => x >= s.left + 4 && x <= s.right - 4)
  if (over && Math.random() < 0.6) return over.y - LIFT
  return GROUND_Y - Phaser.Math.Between(LIFT, JUMP_LIFT)
}
