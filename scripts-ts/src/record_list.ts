import { writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { type Batch, loadContent, sheet, type Speech, WHO, type Who } from "./recording";

// 生成 docs/plans/record-list.md：两个人的第一批和全部清单，开头是录音方法。
const root = process.env.METRO_ROOT ?? resolve(import.meta.dir, "../..");
const content = loadContent(join(root, "content"));
const id = (v: string) => v.replace(/^voice\//, "").replace(/\.ogg$/, "");
const table = (a: Speech[]) => ["| 序号 | 台词 | 语音 id |", "|---|---|---|", ...a.map((s, i) => `| ${i + 1} | ${s.text} | \`${id(s.voice)}\` |`)].join("\n");
const WHO_NAME: Record<Who, string> = { guide: "提示人 guide", reader: "点读人 reader" };
const DESC: Record<Who, string> = { guide: "录入口、模式、提示、夸奖和各玩法流程里的话。", reader: "录热点各层、车名、车的线路和颜色、站牌、线路图站名、块名。" };
let out = `# 录音清单

本文件由 \`cd scripts-ts && bun run record-list\` 生成，内容和 \`record-sheet\` 一样。台词改了以后重新生成，不要手改。两个人分开录：提示人 \`guide\`、点读人 \`reader\`。前半是第一批（\`--batch first\`），后半是全部（\`--batch all\`，第一批排在最前面）。已登记在 \`content/recordings.json\` 的句子不在清单里。

## 怎么录

1. 一个人一次录一整条：按清单从第 1 句念到最后一句，中间不停录。
2. 两句之间停至少 0.8 秒，一句话中间不要停这么久。念错了就整条重录：切分工具按停顿数段，多一段少一段都不写文件。
3. 找安静的房间，手机离嘴 20–30 厘米，用孩子听得清的语速。
4. 录好的文件放到电脑上，先试切，不写文件：

   \`\`\`
   cd scripts-ts
   bun run split-take <录音文件> --who guide --batch first --dry-run
   \`\`\`

   它会列出每一段对应哪句台词。段数和清单对不上就不写，按提示重录或调整停顿。
5. 对上了，去掉 \`--dry-run\` 再跑一次。工具按清单顺序写进同名 Ogg，登记到 \`content/recordings.json\`。之后 \`gen-audio --force\` 也不会覆盖它们。
6. 跑 \`tools/check.sh\`，确认校验通过。

第一批包含所有新玩法的台词：洗车 8 句、坐地铁 6 句、驾驶辅助停站 2 句。

`;
for (const b of ["first", "all"] as Batch[]) {
  out += `## ${b === "first" ? "第一批" : "全部"}（--batch ${b}）\n\n`;
  for (const w of WHO) {
    const a = sheet(content, w, b);
    out += `### ${WHO_NAME[w]}，${a.length} 句\n\n${DESC[w]}\n\n${table(a)}\n\n`;
  }
}
const path = join(root, "docs/plans/record-list.md");
writeFileSync(path, out.trimEnd() + "\n");
console.log(path);
