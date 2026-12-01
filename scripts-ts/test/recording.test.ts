import { expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { loadContent, segments, sheet, shouldGenerate, speech } from "../src/recording";
import { validate } from "../src/validate";

const root = resolve(import.meta.dir, "../..");
const content = loadContent(join(root, "content"));

test("first batch splits into prompts and tap content", () => {
  const guide = sheet(content, "guide", "first");
  const reader = sheet(content, "reader", "first");
  expect(guide.map((s) => s.voice)).toContain("voice/go_platform.ogg");
  expect(guide.map((s) => s.voice)).toContain("voice/drive_go.ogg");
  expect(reader.map((s) => s.voice)).toContain("voice/psd_1.ogg");
  const prompts = guide.map((s) => s.voice.replace(/^voice\/|\.ogg$/g, ""));
  const plays = ["go_wash", "wash_start", "wash_done", "wash_clean_train_head", "wash_clean_window", "wash_clean_door", "wash_clean_belt", "wash_clean_wheel",
    "mode_ride", "ride_gate", "ride_line", "ride_door", "ride_board", "ride_done", "drive_hint_push", "drive_hint_release", "mode_task", "task_done"];
  expect(plays.filter((id) => !prompts.includes(id))).toEqual([]);
  expect(reader.map((s) => s.voice)).toContain("voice/museum_name_sh_01A05.ogg");
  expect(guide.length + reader.length).toBeGreaterThanOrEqual(50);
  expect(guide.every((s) => s.who === "guide") && reader.every((s) => s.who === "reader")).toBe(true);
});

test("all layers of one hotspot go to the same person, and every line goes to someone once", () => {
  const all = speech(content);
  for (const h of content.hotspots) {
    const who = new Set(h.layers.flatMap((l) => all.filter((s) => s.voice === l.voice).map((s) => s.who)));
    expect(who.size).toBeLessThanOrEqual(1);
  }
  const both = [...sheet(content, "guide", "all"), ...sheet(content, "reader", "all")].map((s) => s.voice);
  expect(new Set(both).size).toBe(both.length);
  expect(both.length).toBe(all.length);
});

test("recorded lines leave the sheet", () => {
  const recorded = { ...content, recordings: [{ voice: "voice/psd_1.ogg", by: "reader" as const }] };
  expect(sheet(recorded, "reader", "first").map((s) => s.voice)).not.toContain("voice/psd_1.ogg");
});

test("segments are the speech between silences", () => {
  const log = "silence_start: 0\nsilence_end: 0.5 | silence_duration: 0.5\nsilence_start: 1.5\nsilence_end: 2.6\nsilence_start: 2.7\nsilence_end: 3.6\nsilence_start: 4.4\n";
  expect(segments(log, 5)).toEqual([[0.5, 1.5], [3.6, 4.4]]);
  expect(segments("", 2)).toEqual([[0, 2]]);
});

test("force never regenerates a recording", () => {
  const recorded = new Set(["voice/a.ogg"]);
  expect(shouldGenerate("voice/a.ogg", true, true, recorded)).toBe(false);
  expect(shouldGenerate("voice/a.ogg", false, true, recorded)).toBe(false);
  expect(shouldGenerate("voice/b.ogg", true, true, recorded)).toBe(true);
  expect(shouldGenerate("voice/b.ogg", true, false, recorded)).toBe(false);
});

function run(cmd: string[], env: Record<string, string> = {}) {
  const r = Bun.spawnSync(cmd, { cwd: join(root, "scripts-ts"), env: { ...process.env, ...env }, stderr: "pipe", stdout: "pipe" });
  return { code: r.exitCode, out: r.stdout.toString() + r.stderr.toString() };
}

test("split-take writes the sheet in order, then gen-audio --force keeps it", () => {
  const dir = mkdtempSync(join(tmpdir(), "metro-rec-"));
  mkdirSync(join(dir, "content"));
  const lines = [
    { id: "go_a", text_zh: "去甲", voice: "voice/go_a.ogg" },
    { id: "go_b", text_zh: "去乙", voice: "voice/go_b.ogg" },
    { id: "sign_x", text_zh: "这是线", voice: "voice/sign_x.ogg" },
  ];
  writeFileSync(join(dir, "content/voice_lines.json"), JSON.stringify(lines));
  const take = join(dir, "take.wav");
  const tone = (f: number) => `sine=f=${f}:d=0.6`;
  const gap = "anullsrc=r=44100:cl=mono:d=1.2";
  const r = run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", gap, "-f", "lavfi", "-i", tone(440), "-f", "lavfi", "-i", gap, "-f", "lavfi", "-i", tone(660), "-f", "lavfi", "-i", gap,
    "-filter_complex", "[0][1][2][3][4]concat=n=5:v=0:a=1", "-ac", "1", "-ar", "44100", take]);
  expect(r.code).toBe(0);
  const env = { METRO_ROOT: dir };
  const wrong = run(["bun", "src/split_take.ts", take, "--who", "reader", "--batch", "all"], env);
  expect(wrong.code).toBe(1);
  expect(existsSync(join(dir, "content/recordings.json"))).toBe(false);
  const split = run(["bun", "src/split_take.ts", take, "--who", "guide", "--batch", "all"], env);
  expect(split.code).toBe(0);
  expect(JSON.parse(readFileSync(join(dir, "content/recordings.json"), "utf8"))).toEqual([
    { voice: "voice/go_a.ogg", by: "guide" },
    { voice: "voice/go_b.ogg", by: "guide" },
  ]);
  const before = statSync(join(dir, "assets/voice/go_a.ogg"));
  const gen = run(["bun", "src/gen_audio.ts", "--force"], env);
  expect(gen.out).toContain("generated 1 file");
  const after = statSync(join(dir, "assets/voice/go_a.ogg"));
  expect(after.mtimeMs).toBe(before.mtimeMs);
  expect(after.size).toBe(before.size);
  expect(existsSync(join(dir, "assets/voice/sign_x.ogg"))).toBe(true);
  rmSync(dir, { recursive: true });
}, 60000);

test("validation flags a recording whose file is missing or is not a voice line", () => {
  const dir = mkdtempSync(join(tmpdir(), "metro-recv-"));
  for (const f of ["lines.json", "vehicles.json", "hotspots.json", "scenes.json", "voice_lines.json", "track_pieces.json", "puzzles.json", "linemap.json"]) writeFileSync(join(dir, f), readFileSync(join(root, "content", f)));
  writeFileSync(join(dir, "recordings.json"), JSON.stringify([{ voice: "voice/psd_1.ogg", by: "reader" }, { voice: "voice/nobody.ogg", by: "guide" }]));
  const errors = validate(dir, join(root, "assets"));
  expect(errors).toEqual(["recordings.json: voice/nobody.ogg is not a voice line", "missing asset (recording by guide): voice/nobody.ogg"]);
  rmSync(dir, { recursive: true });
});
