# 真人录音工具

## 目标

按 `docs/plans/next-phase.md` 第四节「真人录音」，让爸爸妈妈各录一条长录音，切开后替换 `say` 生成的占位音。`gen-audio --force` 不能冲掉真人录音。

## 两个人

- 点读人 `reader`：热点每一层的台词（名字、知识，站牌第二层的 `sign_*` 也在这里），车名和车的线路、颜色（`museum_name_*`、`museum_line_*`、`museum_color_*`），线路图站名 `linemap_name_*`，轨道块名 `piece_*`。同一个热点的几层都由他录，连点时不换声音。
- 提示人 `guide`：其余全部。包括首页入口、模式、夸奖、小任务、驾驶、找一找的问句，以及数一数、配对、拼轨、线路图、沙盒的提示。

## 清单

`bun run record-sheet [--who reader|guide] [--batch first|all] [--json]`。不写 `--who` 时两个人都列，`--batch` 默认 `first`。

第一批的顺序：

1. 提示人：
   - `v1` 范围的首页入口 `go_*`。
   - 模式和夸奖：`mode_quiz`、`mode_explore`、`quiz_found_1..3`。
   - 站台每个小任务：`mode_<任务 id>`、每步提示、`<任务 id>_done`（旗子任务和坐地铁）。
   - 驾驶：`drive_go`，每站 `drive_next_*`、`drive_arrive_*`，以及新玩法的 `drive_hint_push`、`drive_hint_release`。
   - 洗车：`wash_start`、`wash_done`，每个部件 `wash_clean_<热点>`。
2. 点读人：
   - 10 个热点的第 1 层和第 3 层：屏蔽门、站牌、闸机、自动扶梯、乘客、车头、车门、车轮、车灯、司机。
   - `v1` 车型的 `museum_name_*`。

`all` 是全部台词按上面的分工分给两个人：先列第一批，再按内容文件的顺序列其余的。已录过的跳过。

每行写成「序号. 文本（语音文件）」，录的时候照着念，每句之间停 1 秒以上。

## 切分

`bun run split-take <录音文件> --who reader|guide [--batch first|all] [--dry-run]`。

1. 用 ffmpeg 的 `silencedetect` 找出 0.8 秒以上的停顿（-35 dB），切成段，太短的段（不到 0.25 秒）丢掉。
2. 段数必须等于这个人当前清单的条数，否则不写任何文件，报出两个数。
3. 每段统一响度（`loudnorm=I=-16:TP=-1.5`），首尾留 0.1 秒，用 sox 编成 Ogg，按清单顺序写进同名文件。
4. 写进的文件记到 `content/recordings.json`：`[{ voice, by }]`。

`--dry-run` 只打印切出的段和对应的台词。

## 保护

`gen-audio` 读 `content/recordings.json`。表里的文件即使用 `--force` 也跳过。`scripts-ts/test/recording.test.ts` 在临时目录里用 ffmpeg 合成一条「静音、音、静音、音、静音」的录音，`split-take` 切成两句并登记，再跑 `gen-audio --force`，断言这两个文件的修改时间和大小不变，没登记的那句照常生成。

内容校验：`recordings.json` 里每条的 `voice` 是某条台词的语音文件，文件存在，`by` 是 `reader` 或 `guide`。

## 结构

- `scripts-ts/src/recording.ts`：`loadContent(目录)` 读内容表（`recordings.json` 可以没有）；`speech(content)` 列出全部台词并分好工，按语音文件去重；`sheet(content, who, batch)` 出清单，已录过的跳过；`segments(silence 日志, 总时长)` 算切点；`shouldGenerate(语音, 已存在, force, 已录集合)` 判断要不要生成。
- `record_sheet.ts`、`split_take.ts`：命令行。根目录同样可以用 `METRO_ROOT` 换掉。
- `gen_audio.ts`：接上 `shouldGenerate`。为了测试，根目录可以用环境变量 `METRO_ROOT` 换掉。
