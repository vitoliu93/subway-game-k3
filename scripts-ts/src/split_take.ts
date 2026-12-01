import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { type Batch, EDGE_PAD, loadContent, RECORDINGS_FILE, segments, sheet, WHO, type Who } from "./recording";

// 把一条长录音按停顿切开，按清单顺序写进同名语音文件，并登记到 content/recordings.json。
// bun run split-take <录音文件> --who reader|guide [--batch first|all] [--dry-run]
const SILENCE = "silencedetect=noise=-35dB:d=0.8";
const root = process.env.METRO_ROOT ?? resolve(import.meta.dir, "../..");
const args = process.argv.slice(2);
const opt = (name: string) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : undefined;
};
const input = args[0];
const who = opt("--who") as Who;
const batch = (opt("--batch") ?? "first") as Batch;
if (!input || input.startsWith("--") || !WHO.includes(who) || !["first", "all"].includes(batch)) {
  console.error("usage: split-take <录音文件> --who reader|guide [--batch first|all] [--dry-run]");
  process.exit(2);
}

function run(cmd: string[]): string {
  const r = Bun.spawnSync(cmd, { stderr: "pipe", stdout: "pipe" });
  if (r.exitCode !== 0) throw new Error(`${cmd[0]} failed: ${r.stderr.toString().slice(-400)}`);
  return r.stdout.toString() + r.stderr.toString();
}

const contentDir = join(root, "content");
const content = loadContent(contentDir);
const rows = sheet(content, who, batch);
const total = Number(run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", input]).trim());
const parts = segments(run(["ffmpeg", "-hide_banner", "-nostats", "-i", input, "-af", SILENCE, "-f", "null", "-"]), total);
parts.forEach(([a, b], i) => console.log(`${i + 1}. ${a.toFixed(2)}–${b.toFixed(2)} 秒  ${rows[i]?.text ?? "（清单外）"}`));
if (parts.length !== rows.length) {
  console.error(`切出 ${parts.length} 段，清单有 ${rows.length} 句，没有写文件。`);
  process.exit(1);
}
if (args.includes("--dry-run")) process.exit(0);

const work = mkdtempSync(join(tmpdir(), "metro-take-"));
parts.forEach(([a, b], i) => {
  const out = join(root, "assets", rows[i].voice);
  const wav = join(work, "o.wav");
  const start = Math.max(0, a - EDGE_PAD);
  const len = Math.min(total, b + EDGE_PAD) - start;
  mkdirSync(dirname(out), { recursive: true });
  run(["ffmpeg", "-y", "-loglevel", "error", "-ss", String(start), "-t", String(len), "-i", input, "-af", "loudnorm=I=-16:TP=-1.5", "-ac", "1", "-ar", "44100", wav]);
  run(["sox", wav, "-C", "5", out]);
});
rmSync(work, { recursive: true, force: true });
const recorded = [...content.recordings.filter((r) => !rows.some((s) => s.voice === r.voice)), ...rows.map((s) => ({ voice: s.voice, by: who }))];
writeFileSync(join(contentDir, RECORDINGS_FILE), `${JSON.stringify(recorded, null, 2)}\n`);
console.log(`写入 ${rows.length} 个文件，登记在 content/${RECORDINGS_FILE}`);
