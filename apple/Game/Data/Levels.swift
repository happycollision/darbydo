// Platform layouts per theme in tile coordinates. Mirrors src/data/levels.ts; change both.
//
// Ground surface is row 12. A jump clears 3 rows, so every platform is at most
// 3 rows above the ground or above a platform it overlaps or nearly touches.

private func p(_ x: Int, _ y: Int, _ w: Int) -> PlatformDef { PlatformDef(x: x, y: y, w: w) }

private let FEW: [ThemeKey: [PlatformDef]] = [
  .hills: [p(11, 9, 5), p(27, 9, 6)],
  .forest: [p(15, 9, 6), p(33, 9, 4)],
  .jungle: [p(13, 9, 5), p(30, 9, 5)],
]

private let FULL: [ThemeKey: [PlatformDef]] = [
  .hills: [
    p(8, 9, 6), p(13, 6, 5), p(19, 5, 4), p(28, 9, 5), p(33, 6, 6),
    p(45, 9, 6), p(50, 6, 4), p(55, 5, 5), p(64, 9, 5),
  ],
  .forest: [
    p(10, 9, 4), p(15, 7, 4), p(20, 9, 5), p(31, 9, 7), p(34, 6, 4),
    p(38, 5, 5), p(52, 9, 5), p(57, 7, 4), p(61, 5, 6),
  ],
  .jungle: [p(14, 9, 6), p(24, 9, 5), p(27, 6, 6), p(40, 9, 6), p(52, 9, 5), p(55, 6, 4)],
]

func platformLayout(_ kind: PlatformKind, _ theme: ThemeKey) -> [PlatformDef] {
  switch kind {
  case .few: return FEW[theme] ?? []
  case .full: return FULL[theme] ?? []
  case .none: return []
  }
}
