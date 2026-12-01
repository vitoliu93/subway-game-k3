// 分场景报表：读触点日志和事件日志，按 docs/plans/next-phase.md 第二节「该改」表算指标。
// 用法：bun run play-report [--dir 目录] [--prefix smoke_] [--sim ../tmp/sim/sim_result.json] [--json]
// 默认目录是 Mac 上 Godot 的 user://（~/Library/Application Support/Godot/app_userdata/地铁博物馆）。
import { existsSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

export const NEAR_MISS_PX = 40;
const NEAR_RATE = 0.25;
const NEAR_MIN_SAMPLE = 8;

type Row = Record<string, string>;
const num = (s: string | undefined) => Number(s ?? "NaN");

export function parseCsv(text: string): Row[] {
  const lines = text.split("\n").filter((l) => l.trim() !== "");
  if (lines.length === 0) return [];
  const head = lines[0].split(",");
  return lines.slice(1).map((l) => l.split(",")).filter((c) => c.length === head.length)
    .map((c) => Object.fromEntries(head.map((h, i) => [h, c[i]])));
}

export function parseDetail(s: string): Record<string, string> {
  return Object.fromEntries(s.split(";").filter(Boolean).map((p) => { const i = p.indexOf("="); return i < 0 ? [p, ""] : [p.slice(0, i), p.slice(i + 1)]; }));
}

const median = (xs: number[]) => { if (!xs.length) return null; const s = [...xs].sort((a, b) => a - b); const m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
const quantile = (xs: number[], q: number) => { if (!xs.length) return null; const s = [...xs].sort((a, b) => a - b); return s[Math.min(s.length - 1, Math.ceil(q * s.length) - 1)]; };
const rate = (a: number, b: number) => (b > 0 ? a / b : null);

export function report(touchCsv: string, playCsv: string) {
  const taps = parseCsv(touchCsv);
  const events = parseCsv(playCsv).map((r) => ({ time: num(r.unix_time), scene: r.scene, event: r.event, d: parseDetail(r.detail ?? "") }));
  const scenes: Record<string, any> = {};
  const scene = (id: string) => (scenes[id] ??= { taps: 0, hits: 0, second_finger: 0, hotspots: {} as Record<string, any>, visits: 0, dwell_secs: [] as number[], home_within_5s: 0 });

  for (const t of taps) {
    const s = scene(t.scene);
    s.taps++;
    if (t.hit_id) s.hits++;
    if (t.finger !== "0") s.second_finger++;
    const id = t.hit_id || t.nearest_id;
    if (!id) continue;
    const h = (s.hotspots[id] ??= { hits: 0, near: 0, near_edges: [] as number[] });
    if (t.hit_id) h.hits++;
    else if (num(t.edge_px) <= NEAR_MISS_PX) { h.near++; h.near_edges.push(num(t.edge_px)); }
  }

  const flags: string[] = [];
  for (const [id, s] of Object.entries(scenes)) {
    for (const [hid, h] of Object.entries<any>(s.hotspots)) {
      h.sample = h.hits + h.near;
      h.near_rate = rate(h.near, h.sample);
      h.expand_px = quantile(h.near_edges, 0.8);
      delete h.near_edges;
      if (h.sample >= NEAR_MIN_SAMPLE && h.near_rate > NEAR_RATE) flags.push(`${id}/${hid}：近失率 ${pct(h.near_rate)}（${h.sample} 次），点击区外扩约 ${h.expand_px} 像素`);
    }
  }

  const drive = { visits: 0, secs: 0, dock_open: 0, overshoot: 0, no_throttle_20s: 0 };
  const quiz: Record<string, number[]> = {};
  const count: Record<string, { first: number; right: number }> = { "1-3": { first: 0, right: 0 }, "4-5": { first: 0, right: 0 }, "6+": { first: 0, right: 0 } };
  const drops: Record<string, Record<string, number>> = { match: {}, puzzle: {} };
  const museumPages: number[] = [];
  let parentOpen = 0;
  let latency: number | null = null;
  const enterAt: Record<string, number> = {};
  let throttleSeen = false;
  let page: { at: number; page: number } | null = null;
  const closePage = (until: number) => {
    if (page && page.page >= 1) museumPages.push(taps.filter((t) => t.scene === "museum" && t.hit_id && num(t.unix_time) >= page!.at && num(t.unix_time) < until).length);
    page = null;
  };

  for (const e of events) {
    if (e.event === "app_start") latency = num(e.d.latency_ms);
    if (e.event === "enter") { scene(e.scene).visits++; enterAt[e.scene] = e.time; throttleSeen = false; }
    if (e.event === "leave") {
      const secs = num(e.d.secs);
      scene(e.scene).dwell_secs.push(secs);
      if (e.scene === "drive") { drive.visits++; drive.secs += secs; if (!throttleSeen && secs >= 20) drive.no_throttle_20s++; }
      if (e.scene === "museum") closePage(e.time);
    }
    if (e.event === "home" && num(e.d.secs) < 5) scene(e.scene).home_within_5s++;
    if (e.event === "parent_open") parentOpen++;
    if (e.event === "throttle_first") { throttleSeen = true; if (num(e.d.secs) > 20) drive.no_throttle_20s++; }
    if (e.event === "dock_open") drive.dock_open++;
    if (e.event === "overshoot") drive.overshoot++;
    if (e.event === "quiz_found") (quiz[e.scene] ??= []).push(num(e.d.taps));
    if (e.event === "count_answer" && e.d.first === "1") {
      const a = num(e.d.answer);
      const b = count[a <= 3 ? "1-3" : a <= 5 ? "4-5" : "6+"];
      b.first++; if (e.d.right === "1") b.right++;
    }
    if (e.event === "match_drop" || e.event === "puzzle_drop") { const k = e.event.split("_")[0]; drops[k][e.d.result] = (drops[k][e.d.result] ?? 0) + 1; }
    if (e.event === "page") { closePage(e.time); page = { at: e.time, page: num(e.d.page) }; }
  }

  for (const [id, s] of Object.entries(scenes)) {
    s.hit_rate = rate(s.hits, s.taps);
    s.second_finger_share = rate(s.second_finger, s.taps);
    s.dwell_median_secs = median(s.dwell_secs);
    delete s.dwell_secs;
    s.home_within_5s_share = rate(s.home_within_5s, s.visits);
    if (s.visits >= 3 && s.home_within_5s_share >= 0.3) flags.push(`${id}：进场 5 秒内回首页占 ${pct(s.home_within_5s_share)}`);
    if (s.second_finger_share !== null && s.second_finger_share >= 0.15) flags.push(`${id}：第二根手指的按下占 ${pct(s.second_finger_share)}`);
  }
  if (drive.secs >= 180 && drive.dock_open === 0) flags.push("驾驶：玩满 3 分钟没有开过门，做「驾驶辅助停站」");
  if (drive.no_throttle_20s > 0) flags.push(`驾驶：${drive.no_throttle_20s} 次进场 20 秒推杆没动过`);
  const quizOut = Object.fromEntries(Object.entries(quiz).map(([k, v]) => [k, { questions: v.length, within_3_share: rate(v.filter((x) => x <= 3).length, v.length) }]));
  for (const [k, q] of Object.entries<any>(quizOut)) if (q.within_3_share !== null && q.within_3_share < 0.5) flags.push(`找一找 ${k}：3 次以内点对的题只有 ${pct(q.within_3_share)}`);
  const countOut = Object.fromEntries(Object.entries(count).map(([k, v]) => [k, { ...v, first_right_share: rate(v.right, v.first) }]));
  if ((countOut["1-3"].first_right_share ?? 1) < 0.5) flags.push("数一数：答案 3 以内首次答对率低于 50%");
  const dropOut = Object.fromEntries(Object.entries(drops).map(([k, v]) => { const total = Object.values(v).reduce((a, b) => a + b, 0); return [k, { ...v, total, snap_share: rate(v.snap ?? 0, total) }]; }));
  for (const [k, v] of Object.entries<any>(dropOut)) if (v.total >= 5 && v.snap_share < 0.6) flags.push(`${k}：拖放吸附率 ${pct(v.snap_share)}`);
  const museumOut = { page_visits: museumPages.length, taps_per_page: museumPages.length ? museumPages.reduce((a, b) => a + b, 0) / museumPages.length : null };
  if (museumOut.taps_per_page !== null && museumOut.taps_per_page < 1) flags.push("图鉴：第 2 页起每页点车不到 1 次");
  if (parentOpen > 0) flags.push(`进了家长区 ${parentOpen} 次（孩子进的需家长裁定）`);
  return { latency_ms: latency, scenes, drive, quiz: quizOut, count: countOut, drops: dropOut, museum: museumOut, parent_open: parentOpen, flags };
}

// 模拟孩子的结果（tools/sim_child.gd 写的 tmp/sim/sim_result.json），按 next-phase.md「电脑模拟测试」的该改表判定。
export function renderSim(sim: any): string {
  const out = ["## 模拟孩子", ""];
  const flags: string[] = [];
  for (const e of sim.errors ?? []) flags.push(`当场修：${e.where} ${e.type} ${e.line}`);
  out.push("| 场景 | 乱点次数 | 回首页被点到 | 进了家长区 | 卡死 |", "|---|---|---|---|---|");
  for (const [id, r] of Object.entries<any>(sim.random ?? {})) {
    out.push(`| ${id} | ${r.taps} | ${r.home_hits} | ${r.parent_opened ? "是" : "否"} | ${r.stuck ? "是" : "否"} |`);
    if (r.parent_opened || r.stuck) flags.push(`当场修：乱点 ${id} ${r.parent_opened ? "进了家长区" : "卡死"}`);
  }
  out.push("", "| 场景 | 热点 | 偏 30 像素命中率 | 偏 50 像素命中率 |", "|---|---|---|---|");
  for (const [id, rows] of Object.entries<any>(sim.offset ?? {})) for (const [h, r] of Object.entries<any>(rows)) {
    out.push(`| ${id} | ${h} | ${pct(r.hit_30)}${r.low ? " ⚠" : ""} | ${pct(r.hit_50)} |`);
    if (r.low) flags.push(`点击区外扩：${id}/${h} 偏 30 像素命中率 ${pct(r.hit_30)}`);
  }
  out.push("", "| 推法 | 到站开门 | 冲过站 |", "|---|---|---|");
  for (const [m, r] of Object.entries<any>(sim.drive ?? {})) out.push(`| ${m} | ${r.dock_open} | ${r.overshoot} |`);
  const firstThree = ["full", "pulse", "release_on_announce"].map((m) => sim.drive?.[m]?.dock_open);
  if (firstThree.every((n) => n === 0)) flags.push("做「驾驶辅助停站」：前三种推法的到站开门次数都是 0");
  out.push("");
  for (const [k, r] of Object.entries<any>(sim.wrong ?? {})) {
    out.push(`- 总答错 ${k}：${r.ok ? "通过" : "卡住"}，${r.note}`);
    if (!r.ok) flags.push(`当场修：总答错 ${k} ${r.note}`);
  }
  out.push("", "### 模拟测试该改的信号", "", ...(flags.length ? flags.map((f) => `- ${f}`) : ["- 无"]));
  return out.join("\n") + "\n";
}

const pct = (x: number | null | undefined) => (x == null ? "—" : `${Math.round(x * 100)}%`);

export function render(r: ReturnType<typeof report>): string {
  const out = [`# 试玩报表`, "", `音频输出延迟：${r.latency_ms ?? "—"} 毫秒`, "", "## 场景", "", "| 场景 | 进场 | 停留中位秒 | 5 秒内回首页 | 点按 | 命中率 | 第二根手指 |", "|---|---|---|---|---|---|---|"];
  for (const [id, s] of Object.entries<any>(r.scenes)) out.push(`| ${id} | ${s.visits} | ${s.dwell_median_secs ?? "—"} | ${pct(s.home_within_5s_share)} | ${s.taps} | ${pct(s.hit_rate)} | ${pct(s.second_finger_share)} |`);
  out.push("", "## 热点近失", "", "| 场景 | 热点 | 命中 | 近失 | 近失率 | 外扩建议像素 |", "|---|---|---|---|---|---|");
  for (const [id, s] of Object.entries<any>(r.scenes)) for (const [h, v] of Object.entries<any>(s.hotspots)) if (v.sample > 0) out.push(`| ${id} | ${h} | ${v.hits} | ${v.near} | ${pct(v.near_rate)} | ${v.expand_px ?? "—"} |`);
  out.push("", "## 玩法", "", `- 驾驶：进场 ${r.drive.visits} 次，共 ${Math.round(r.drive.secs)} 秒，到站开门 ${r.drive.dock_open} 次，冲过站 ${r.drive.overshoot} 次。`);
  for (const [k, q] of Object.entries<any>(r.quiz)) out.push(`- 找一找 ${k}：${q.questions} 题，3 次以内点对 ${pct(q.within_3_share)}。`);
  out.push(`- 数一数首次答对率：${Object.entries<any>(r.count).map(([k, v]) => `${k} 人 ${pct(v.first_right_share)}（${v.first} 次）`).join("，")}。`);
  for (const [k, v] of Object.entries<any>(r.drops)) out.push(`- ${k} 松手 ${v.total} 次：吸附 ${v.snap ?? 0}，配错 ${v.wrong ?? 0}，弹回 ${(v.none ?? 0) + (v.back ?? 0)}，吸附率 ${pct(v.snap_share)}。`);
  out.push(`- 图鉴第 2 页起：翻到 ${r.museum.page_visits} 次，每页平均点车 ${r.museum.taps_per_page?.toFixed(1) ?? "—"} 次。`);
  out.push("", "## 该改的信号", "", ...(r.flags.length ? r.flags.map((f) => `- ${f}`) : ["- 无"]));
  return out.join("\n") + "\n";
}

if (import.meta.main) {
  const args = process.argv.slice(2);
  const opt = (k: string, d: string) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : d; };
  const dir = opt("--dir", join(homedir(), "Library/Application Support/Godot/app_userdata/地铁博物馆"));
  const prefix = opt("--prefix", "");
  const read = (f: string) => { const p = join(dir, prefix + f); return existsSync(p) ? readFileSync(p, "utf8") : ""; };
  const r = report(read("touch_log.csv"), read("play_log.csv"));
  const simPath = opt("--sim", "");
  const sim = simPath && existsSync(simPath) ? JSON.parse(readFileSync(simPath, "utf8")) : null;
  console.log(args.includes("--json") ? JSON.stringify(sim ? { ...r, sim } : r, null, 2) : render(r) + (sim ? "\n" + renderSim(sim) : ""));
}
