import { join, resolve } from "node:path";
import { type Batch, loadContent, sheet, WHO, type Who } from "./recording";

// 待录清单：bun run record-sheet [--who reader|guide] [--batch first|all] [--json]
const root = process.env.METRO_ROOT ?? resolve(import.meta.dir, "../..");
const args = process.argv.slice(2);
const opt = (name: string) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : undefined;
};
const who = opt("--who") as Who | undefined;
const batch = (opt("--batch") ?? "first") as Batch;
if ((who && !WHO.includes(who)) || !["first", "all"].includes(batch)) {
  console.error("usage: record-sheet [--who reader|guide] [--batch first|all] [--json]");
  process.exit(2);
}
const content = loadContent(join(root, "content"));
const people = who ? [who] : WHO;
const TITLE: Record<Who, string> = { reader: "点读人（热点名字、知识，车名）", guide: "提示人（入口、模式、夸奖、小任务、驾驶）" };
if (args.includes("--json")) {
  console.log(JSON.stringify(Object.fromEntries(people.map((p) => [p, sheet(content, p, batch)])), null, 2));
} else {
  for (const p of people) {
    const rows = sheet(content, p, batch);
    console.log(`## ${TITLE[p]}：${rows.length} 句，每句之间停 1 秒以上\n`);
    rows.forEach((r, i) => console.log(`${i + 1}. ${r.text}（${r.voice}）`));
    console.log("");
  }
}
