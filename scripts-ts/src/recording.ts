import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { z } from "zod";
import { Hotspot, Recording, Scene, Vehicle, VoiceLine, WASH_SCENE, washVoiceIds } from "./schema";

// 真人录音的纯逻辑：列台词、分给两个人、出清单、按停顿算切点、判断 gen-audio 要不要生成。设计见 docs/plans/recording.md。
export type Who = "reader" | "guide";
export type Batch = "first" | "all";
export type Speech = { voice: string; text: string; who: Who };
export type Content = {
  hotspots: z.infer<typeof Hotspot>[];
  scenes: z.infer<typeof Scene>[];
  vehicles: z.infer<typeof Vehicle>[];
  voiceLines: z.infer<typeof VoiceLine>[];
  recordings: z.infer<typeof Recording>[];
};

export const WHO: Who[] = ["guide", "reader"];
export const RECORDINGS_FILE = "recordings.json";
// 第一批的 10 个热点，各录第 1 层名字和第 3 层知识。
export const FIRST_HOTSPOTS = ["psd", "station_sign", "gate", "escalator", "passenger", "train_head", "door", "wheel", "headlight", "driver"];
const FIRST_LAYERS = [0, 2];
const FIRST_RELEASE = "v1";
const READER_PREFIXES = ["museum_name_", "museum_line_", "museum_color_", "sign_", "linemap_name_", "piece_"];
const GUIDE_FIRST = ["mode_quiz", "mode_explore", "quiz_found_1", "quiz_found_2", "quiz_found_3"];

function table<T extends z.ZodType>(dir: string, file: string, schema: T): z.infer<T>[] {
  const path = join(dir, file);
  return existsSync(path) ? z.array(schema).parse(JSON.parse(readFileSync(path, "utf8"))) : [];
}

export function loadContent(dir: string): Content {
  return {
    hotspots: table(dir, "hotspots.json", Hotspot),
    scenes: table(dir, "scenes.json", Scene),
    vehicles: table(dir, "vehicles.json", Vehicle),
    voiceLines: table(dir, "voice_lines.json", VoiceLine),
    recordings: table(dir, RECORDINGS_FILE, Recording),
  };
}

export function whoOfLine(id: string): Who {
  return READER_PREFIXES.some((p) => id.startsWith(p)) ? "reader" : "guide";
}

// 全部台词，按语音文件去重。热点每一层归点读人，找一找的问句归提示人。
export function speech(c: Content): Speech[] {
  const out = new Map<string, Speech>();
  const add = (voice: string | undefined, text: string | undefined, who: Who) => {
    if (voice && text && !out.has(voice)) out.set(voice, { voice, text, who });
  };
  for (const h of c.hotspots) for (const l of h.layers) add(l.voice, l.text_zh, "reader");
  for (const h of c.hotspots) add(h.quiz?.voice, h.quiz?.text_zh, "guide");
  for (const v of c.voiceLines) add(v.voice, v.text_zh, whoOfLine(v.id));
  return [...out.values()];
}

function firstBatch(c: Content): string[] {
  const line = (id: string) => c.voiceLines.find((v) => v.id === id)?.voice;
  const scene = (id: string) => c.scenes.find((s) => s.id === id);
  const lines = [
    ...c.scenes.filter((s) => s.hub_icon && s.release === FIRST_RELEASE).map((s) => `go_${s.id}`),
    ...GUIDE_FIRST,
    ...(scene("platform")?.tasks ?? []).flatMap((t) => [`mode_${t.id}`, ...t.steps.map((s) => s.voice), `${t.id}_done`]),
    "drive_go",
    ...(scene("drive")?.stations ?? []).flatMap((s) => [`drive_next_${s.id}`, `drive_arrive_${s.id}`]),
    ...(scene("drive")?.assist ? ["drive_hint_push", "drive_hint_release"] : []),
    ...washVoiceIds((scene(WASH_SCENE)?.wash?.parts ?? []).map((p) => p.hotspot)),
  ].map(line);
  const hotspots = FIRST_HOTSPOTS.flatMap((id) => {
    const layers = c.hotspots.find((h) => h.id === id)?.layers ?? [];
    return FIRST_LAYERS.map((i) => layers[i]?.voice);
  });
  const names = c.vehicles.filter((v) => v.release === FIRST_RELEASE).map((v) => line(`museum_name_${v.id}`));
  return [...lines, ...hotspots, ...names].filter((v): v is string => !!v);
}

// 某个人要录的清单：先第一批，batch 为 all 时再接其余的；已录过的跳过。
export function sheet(c: Content, who: Who, batch: Batch): Speech[] {
  const all = speech(c);
  const byVoice = new Map(all.map((s) => [s.voice, s]));
  const recorded = new Set(c.recordings.map((r) => r.voice));
  const first = firstBatch(c).flatMap((v) => byVoice.get(v) ?? []);
  const order = batch === "first" ? first : [...new Set([...first, ...all])];
  return order.filter((s) => s.who === who && !recorded.has(s.voice));
}

export const MIN_SEGMENT = 0.25;
export const EDGE_PAD = 0.1;

// 读 ffmpeg silencedetect 的输出，返回说话段 [开始, 结束]（秒），太短的丢掉。
export function segments(log: string, total: number): [number, number][] {
  const starts = [...log.matchAll(/silence_start: (-?[\d.]+)/g)].map((m) => Number(m[1]));
  const ends = [...log.matchAll(/silence_end: ([\d.]+)/g)].map((m) => Number(m[1]));
  const out: [number, number][] = [];
  let cursor = 0;
  starts.forEach((s, i) => {
    if (s - cursor >= MIN_SEGMENT) out.push([cursor, s]);
    cursor = ends[i] ?? total;
  });
  if (total - cursor >= MIN_SEGMENT) out.push([cursor, total]);
  return out;
}

// gen-audio 要不要生成这个文件：真人录的永远不动，其余缺了才生成，--force 时全部重做。
export function shouldGenerate(voice: string, exists: boolean, force: boolean, recorded: Set<string>): boolean {
  if (recorded.has(voice)) return false;
  return force || !exists;
}
