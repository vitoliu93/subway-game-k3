import { existsSync, mkdirSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { loadContent, shouldGenerate } from "./recording";

// 占位音频生成：语音用 macOS say（婷婷），音效用 ffmpeg 合成。
// 已存在的文件跳过，--force 全部重做。content/recordings.json 登记的真人录音永远不动。
const VOICE = "Tingting";
const RATE = "165";
const SFX: Record<string, string> = {
  "sfx/pop.ogg": "sine=f=660:d=0.12,afade=t=out:st=0.04:d=0.08",
  "sfx/beep.ogg": "sine=f=1320:d=0.16,afade=t=out:st=0.1:d=0.06",
  "sfx/door_chime.ogg": "sine=f=880:d=0.3[a];sine=f=660:d=0.45[b];[a][b]concat=n=2:v=0:a=1,afade=t=out:st=0.55:d=0.2",
  "sfx/horn.ogg": "sine=f=220:d=0.9[a];sine=f=277:d=0.9[b];[a][b]amix=inputs=2,afade=t=in:d=0.05,afade=t=out:st=0.7:d=0.2",
  "sfx/spark.ogg": "anoisesrc=d=0.45:c=white:a=0.6,highpass=f=2500,afade=t=out:st=0.1:d=0.35",
  "sfx/ding.ogg": "sine=f=1047:d=0.6,afade=t=out:st=0.05:d=0.55",
  "sfx/arrive_chime.ogg": "sine=f=784:d=0.55,afade=t=out:st=0.1:d=0.45[a];sine=f=622:d=0.9,afade=t=out:st=0.1:d=0.8[b];[a][b]concat=n=2:v=0:a=1",
  "sfx/train_run.ogg": "anoisesrc=d=3:c=brown:a=0.9,lowpass=f=320,tremolo=f=2.5:d=0.5,volume=0.6,afade=t=in:d=0.6,afade=t=out:st=2.2:d=0.8",
  "sfx/brake.ogg": "sine=f=2300:d=1.4,vibrato=f=8:d=0.3,volume=0.5[a];anoisesrc=d=1.4:c=pink:a=0.4,highpass=f=2500[b];[a][b]amix=inputs=2,volume=2.5,afade=t=in:d=0.1,afade=t=out:st=0.8:d=0.6",
  "sfx/clack.ogg": "anoisesrc=d=0.5:c=brown:a=1,lowpass=f=900,volume=0.5,tremolo=f=5:d=1,afade=t=out:st=0.3:d=0.2",
  "sfx/whistle.ogg": "sine=f=2600:d=0.7,vibrato=f=28:d=0.5,volume=0.6,afade=t=in:d=0.03,afade=t=out:st=0.5:d=0.2",
  "sfx/switch.ogg": "sine=f=1800:d=0.05,afade=t=out:st=0.02:d=0.03[a];anullsrc=d=0.06[g];sine=f=1400:d=0.06,afade=t=out:st=0.02:d=0.04[b];[a][g][b]concat=n=3:v=0:a=1,volume=1.5",
  "sfx/shine.ogg": "sine=f=1568:d=0.5,afade=t=out:st=0.05:d=0.45[a];sine=f=2093:d=0.5,adelay=120,afade=t=out:st=0.15:d=0.35[b];[a][b]amix=inputs=2,volume=1.6",
  "sfx/sparkle.ogg": "sine=f=1319:d=0.15[a];sine=f=1568:d=0.15[b];sine=f=2093:d=0.35,afade=t=out:st=0.05:d=0.3[c];[a][b][c]concat=n=3:v=0:a=1,volume=0.8",
  "sfx/whoosh.ogg": "anoisesrc=d=1.2:c=pink:a=0.5,bandpass=f=900:w=600,afade=t=in:d=0.4,afade=t=out:st=0.6:d=0.6,volume=2",
  "sfx/clunk.ogg": "sine=f=140:d=0.18,afade=t=out:st=0.03:d=0.15[a];anoisesrc=d=0.08:c=brown:a=0.8,lowpass=f=1200[b];[a][b]amix=inputs=2,volume=2.5",
  "sfx/rattle.ogg": "anoisesrc=d=0.8:c=brown:a=0.9,lowpass=f=700,tremolo=f=12:d=0.9,afade=t=out:st=0.5:d=0.3,volume=1.5",
  "sfx/explode.ogg": "anoisesrc=d=0.9:c=pink:a=0.5,bandpass=f=1200:w=900,afade=t=in:d=0.15,afade=t=out:st=0.4:d=0.5[a];sine=f=520:d=0.25,afade=t=out:st=0.05:d=0.2,adelay=550[b];[a][b]amix=inputs=2,volume=2",
  // 驾驶运行声：没有淡入淡出，场景里循环播放，按车速调音高和音量。
  "sfx/drive_hum.ogg": "anoisesrc=d=2:c=brown:a=0.9,lowpass=f=360,tremolo=f=4:d=0.35,volume=0.9",
  // 欢呼：上行琶音加一点亮晶晶的噪声。
  "sfx/cheer.ogg": "sine=f=784:d=0.1[a];sine=f=988:d=0.1[b];sine=f=1175:d=0.1[c];sine=f=1568:d=0.55,afade=t=out:st=0.1:d=0.45[d];[a][b][c][d]concat=n=4:v=0:a=1,volume=0.9[m];anoisesrc=d=0.85:c=white:a=0.25,highpass=f=4000,afade=t=in:d=0.3,afade=t=out:st=0.4:d=0.45[n];[m][n]amix=inputs=2,volume=1.8",
  // 数数：两个高音叠在一起的短「叮」。
  "sfx/count.ogg": "sine=f=1175:d=0.22,afade=t=out:st=0.04:d=0.18[a];sine=f=1760:d=0.22,afade=t=out:st=0.04:d=0.18[b];[a][b]amix=inputs=2,volume=1.6",
  // 拼轨：轨道块卡进槽里的「咔哒」，一高一低两下短促的敲击。
  "sfx/track_click.ogg": "sine=f=1900:d=0.04,afade=t=out:st=0.01:d=0.03[a];anullsrc=d=0.05[g];sine=f=1200:d=0.07,afade=t=out:st=0.02:d=0.05[b];[a][g][b]concat=n=3:v=0:a=1[c];anoisesrc=d=0.16:c=brown:a=0.7,lowpass=f=2500,afade=t=out:st=0.02:d=0.14[n];[c][n]amix=inputs=2,volume=2.5",
  // 沙盒：点块转 90° 的「咔啦」，三下越来越高的短促齿轮声。
  "sfx/track_turn.ogg": "sine=f=1500:d=0.03,afade=t=out:st=0.01:d=0.02[a];anullsrc=d=0.035[g1];sine=f=1700:d=0.03,afade=t=out:st=0.01:d=0.02[b];anullsrc=d=0.035[g2];sine=f=2000:d=0.05,afade=t=out:st=0.01:d=0.04[c];[a][g1][b][g2][c]concat=n=5:v=0:a=1[t];anoisesrc=d=0.2:c=brown:a=0.5,lowpass=f=3000,afade=t=out:st=0.02:d=0.18[n];[t][n]amix=inputs=2,volume=2.5",
  // 沙盒：扳道岔，低沉的「哐」接一声金属「当」。
  "sfx/switch_throw.ogg": "sine=f=110:d=0.25,afade=t=out:st=0.03:d=0.22[a];anoisesrc=d=0.12:c=brown:a=0.9,lowpass=f=900[n];[a][n]amix=inputs=2[low];sine=f=1240:d=0.35,afade=t=out:st=0.02:d=0.33,adelay=140[hi];[low][hi]amix=inputs=2,volume=2.8",
  // 洗车：海绵来回擦的「沙沙」声，带一点起伏。
  "sfx/scrub.ogg": "anoisesrc=d=0.45:c=pink:a=0.6,bandpass=f=2200:w=1800,tremolo=f=9:d=0.7,afade=t=in:d=0.04,afade=t=out:st=0.3:d=0.15,volume=1.8",
  // 洗车：喷淋冲水 1.5 秒，宽带水声，前后淡入淡出。
  "sfx/splash.ogg": "anoisesrc=d=1.6:c=white:a=0.5,highpass=f=900,lowpass=f=7000,tremolo=f=14:d=0.3,afade=t=in:d=0.15,afade=t=out:st=1.1:d=0.5,volume=1.4",
  "sfx/escalator.ogg": "anoisesrc=d=2:c=pink:a=0.35,lowpass=f=500,tremolo=f=6:d=0.6,volume=2,afade=t=in:d=0.2,afade=t=out:st=1.5:d=0.5",
};

const root = process.env.METRO_ROOT ?? resolve(import.meta.dir, "../..");
const assets = join(root, "assets");
const force = process.argv.includes("--force");
const work = mkdtempSync(join(tmpdir(), "metro-audio-"));

function run(cmd: string[]): void {
  const r = Bun.spawnSync(cmd, { stderr: "pipe" });
  if (r.exitCode !== 0) throw new Error(`${cmd[0]} failed: ${r.stderr.toString().slice(-400)}`);
}

// ffmpeg 负责合成和响度统一，sox 负责编码 Ogg Vorbis（本机 ffmpeg 没有 libvorbis）。
function encode(input: string[], out: string, normalize: boolean): void {
  mkdirSync(dirname(out), { recursive: true });
  const wav = join(work, "o.wav");
  const filters = normalize ? ["-af", "loudnorm=I=-16:TP=-1.5"] : [];
  run(["ffmpeg", "-y", "-loglevel", "error", ...input, ...filters, "-ac", "1", "-ar", "44100", wav]);
  run(["sox", wav, "-C", "5", out]);
}

const { hotspots, scenes, voiceLines, recordings } = loadContent(join(root, "content"));
const recorded = new Set(recordings.map((r) => r.voice));
let made = 0;
const missing: string[] = [];

const speech: [string, string][] = [
  ...hotspots.flatMap((h) => h.layers.flatMap((l): [string, string][] => (l.voice && l.text_zh ? [[l.voice, l.text_zh]] : []))),
  ...hotspots.flatMap((h): [string, string][] => (h.quiz ? [[h.quiz.voice, h.quiz.text_zh]] : [])),
  ...voiceLines.map((v): [string, string] => [v.voice, v.text_zh]),
];
for (const [voice, text] of speech) {
  const out = join(assets, voice);
  if (!shouldGenerate(voice, existsSync(out), force, recorded)) continue;
  const aiff = join(work, "v.aiff");
  run(["say", "-v", VOICE, "-r", RATE, "-o", aiff, text]);
  encode(["-i", aiff], out, true);
  made++;
}

const sfxPaths = new Set<string>([...scenes.flatMap((s) => [...s.miss_sfx, ...Object.values(s.sfx ?? {})]), ...hotspots.flatMap((h) => h.layers.flatMap((l) => (l.sfx ? [l.sfx] : [])))]);
for (const path of sfxPaths) {
  const out = join(assets, path);
  if (existsSync(out) && !force) continue;
  const recipe = SFX[path];
  if (!recipe) {
    missing.push(path);
    continue;
  }
  encode(["-f", "lavfi", "-i", recipe], out, false);
  made++;
}

rmSync(work, { recursive: true, force: true });
for (const m of missing) console.error(`no recipe for ${m}`);
console.log(`generated ${made} file(s)`);
process.exit(missing.length ? 1 : 0);
