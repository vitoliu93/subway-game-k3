import { z } from "zod";
import { TrackPiece } from "./schema";

// 和 systems/puzzle/track_kit.gd 同一套规则：端口在格子边的中点，两个端口在同一条边上、朝向相反就相连。
// 闭合：每个端口都有对端，没有格子重叠，从第一块沿 route 走回起点并经过全部块。
// 道岔：一个端口（岔尖）在两条 route 里，从岔尖进去按 state 选第几条，从别的端口进去只有一条。

type Piece = z.infer<typeof TrackPiece>;
export type Placement = { piece: Piece; at: [number, number]; rot: number; state?: number };

type PieceShape = Pick<Piece, "ports" | "routes">;

// 从端口 port 进去的 route，按 route 表顺序。
export const routesFrom = (piece: PieceShape, port: number) => piece.routes.filter((r) => r.ports.includes(port));

// 块定义的端口和 route 是否合法：每个端口至少在一条 route 里，最多在两条里（道岔的岔尖），
// 没有两条 route 连同一对端口，最多一个岔尖。
export function pieceProblems(piece: PieceShape): string[] {
  const problems: string[] = [];
  const pairs = new Set<string>();
  for (const r of piece.routes) {
    const key = [...r.ports].sort((a, b) => a - b).join(",");
    if (pairs.has(key)) problems.push(`route ${key} repeats`);
    pairs.add(key);
  }
  let points = 0;
  piece.ports.forEach((_, j) => {
    const n = routesFrom(piece, j).length;
    if (n === 0) problems.push(`port ${j} is in no route`);
    if (n > 2) problems.push(`port ${j} is in ${n} routes, max 2`);
    if (n === 2) points++;
  });
  if (points > 1) problems.push(`${points} switch points, max 1`);
  return problems;
}

const SIDES = ["N", "E", "S", "W"] as const;
const VEC: [number, number][] = [
  [0, -1],
  [1, 0],
  [0, 1],
  [-1, 0],
];

const rotate = ([x, y]: [number, number], rot: number): [number, number] => {
  let r: [number, number] = [x, y];
  for (let i = 0; i < ((rot % 4) + 4) % 4; i++) r = [-r[1], r[0]];
  return r;
};

export const cellsOf = (p: Placement): [number, number][] =>
  p.piece.cells.map((c) => {
    const [x, y] = rotate(c, p.rot);
    return [x + p.at[0], y + p.at[1]];
  });

const portsOf = (p: Placement) =>
  p.piece.ports.map((q) => {
    const [x, y] = rotate(q.cell, p.rot);
    const side = (SIDES.indexOf(q.side) + p.rot) % 4;
    return { key: `${2 * (x + p.at[0]) + VEC[side][0]},${2 * (y + p.at[1]) + VEC[side][1]}`, side };
  });

export function isClosedLoop(placements: Placement[]): boolean {
  if (placements.length === 0) return false;
  const seen = new Set<string>();
  for (const p of placements) {
    for (const [x, y] of cellsOf(p)) {
      if (seen.has(`${x},${y}`)) return false;
      seen.add(`${x},${y}`);
    }
  }
  const ports = placements.map(portsOf);
  const partner = (i: number, j: number): [number, number] | null => {
    const { key, side } = ports[i][j];
    for (let a = 0; a < ports.length; a++) {
      if (a === i) continue;
      const b = ports[a].findIndex((q) => q.key === key && q.side === (side + 2) % 4);
      if (b >= 0) return [a, b];
    }
    return null;
  };
  for (let i = 0; i < ports.length; i++) for (let j = 0; j < ports[i].length; j++) if (!partner(i, j)) return false;
  const startEntry = placements[0].piece.routes[0].ports[0];
  let index = 0;
  let exit = placements[0].piece.routes[0].ports[1];
  const visited = new Set<number>([0]);
  for (let guard = 0; guard <= placements.length; guard++) {
    const next = partner(index, exit);
    if (!next) return false;
    if (next[0] === 0 && next[1] === startEntry) return visited.size === placements.length;
    if (visited.has(next[0])) return false;
    const options = routesFrom(placements[next[0]].piece, next[1]);
    const route = options.length ? options[(placements[next[0]].state ?? 0) % options.length] : undefined;
    if (!route) return false;
    index = next[0];
    exit = route.ports[0] === next[1] ? route.ports[1] : route.ports[0];
    visited.add(index);
  }
  return false;
}
