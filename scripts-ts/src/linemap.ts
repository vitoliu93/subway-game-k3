import { z } from "zod";
import { Backdrop, BACKDROP_DOT, BACKDROP_NEAR, RouteMap } from "./schema";

// 和 systems/linemap/line_map.gd 同一套规则：沿线只能走到相邻站，换线只能在两线共有的站。

type Map = z.infer<typeof RouteMap>;

// 从 from 到 to 的最短路线，按经过的站排；走不到时为 null。换乘不算一步。
export function route(map: Map, from: string, to: string): string[] | null {
  const key = (line: number, station: string) => `${line}:${station}`;
  const start = map.lines.flatMap((l, i) => (l.stations.includes(from) ? [{ line: i, station: from, path: [from] }] : []));
  const seen = new Set(start.map((s) => key(s.line, s.station)));
  const queue = [...start];
  while (queue.length) {
    const cur = queue.shift()!;
    if (cur.station === to) return cur.path;
    const stations = map.lines[cur.line].stations;
    const at = stations.indexOf(cur.station);
    const next = [
      ...[at - 1, at + 1].filter((i) => i >= 0 && i < stations.length).map((i) => ({ line: cur.line, station: stations[i], path: [...cur.path, stations[i]] })),
      ...map.lines.flatMap((l, i) => (i !== cur.line && l.stations.includes(cur.station) ? [{ line: i, station: cur.station, path: cur.path }] : [])),
    ];
    for (const n of next) {
      if (seen.has(key(n.line, n.station))) continue;
      seen.add(key(n.line, n.station));
      // 换乘不加步数，排到队首。
      if (n.path === cur.path) queue.unshift(n);
      else queue.push(n);
    }
  }
  return null;
}

// 同属两条以上线路的站。
export function transfers(map: Map): string[] {
  return map.stations.map((s) => s.id).filter((id) => map.lines.filter((l) => l.stations.includes(id)).length > 1);
}

type Pt = readonly [number, number];
function segDist(p: Pt, a: Pt, b: Pt): number {
  const [dx, dy] = [b[0] - a[0], b[1] - a[1]];
  const len = dx * dx + dy * dy;
  const t = len === 0 ? 0 : Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / len));
  return Math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy);
}
function polylineDist(p: Pt, pts: readonly Pt[], closed = false): number {
  let d = Infinity;
  const n = closed ? pts.length : pts.length - 1;
  for (let i = 0; i < n; i++) d = Math.min(d, segDist(p, pts[i], pts[(i + 1) % pts.length]));
  return d;
}
function inside(p: Pt, poly: readonly Pt[]): boolean {
  let hit = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [a, b] = [poly[i], poly[j]];
    if (a[1] > p[1] !== b[1] > p[1] && p[0] < ((b[0] - a[0]) * (p[1] - a[1])) / (b[1] - a[1]) + a[0]) hit = !hit;
  }
  return hit;
}

// 背景和站的图案对上：轮船站旁边有河（不压站点），大树站、花朵站旁边有绿地。stations 是 [图案, 位置]。
export function backdropProblems(backdrop: z.infer<typeof Backdrop>, stations: { id: string; icon: string; at: Pt }[]): string[] {
  const out: string[] = [];
  const river = backdrop.river;
  for (const s of stations) {
    if (s.icon === "boat") {
      const d = polylineDist(s.at, river.points);
      if (d - river.width / 2 > BACKDROP_NEAR) out.push(`river is too far from boat station ${s.id}`);
      if (d - river.width / 2 < BACKDROP_DOT) out.push(`river covers boat station ${s.id}`);
    }
    if (s.icon === "tree" || s.icon === "flower") {
      const near = backdrop.parks.some((p) => inside(s.at, p) || polylineDist(s.at, p, true) <= BACKDROP_NEAR);
      if (!near) out.push(`no park near ${s.icon} station ${s.id}`);
    }
  }
  return out;
}
