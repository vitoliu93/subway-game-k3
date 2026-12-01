# 路线图交付清单与共享约定

本文件列出方案 PDF 路线图的全部交付物和状态，并定下各系统共用的约定。每做完一个系统，更新这里的状态。

## 交付清单

状态：✅ 完成　⏳ 进行中　⬜ 未开始　👤 只能由用户完成

### 验证版

| 交付物 | 状态 |
|---|---|
| 站台、3 节 1 号线灰盒列车 | ✅ |
| 10 个热点各两层，占位语音和音效 | ✅ |
| 语音打断、150 毫秒去抖、按下即触发 | ✅ |
| 触点日志和「显示触点」开关（F2） | ✅ |
| Mac 窗口整机冒烟（`tools/smoke.gd`）：720×540 窗口里注入真实触摸，经窗口到画面的坐标换算，点进 10 个入口、各做一次点按或拖动、回首页、两指进家长区，全部通过；截图里能看到触点。没有用真鼠标逐个实点 | ✅ |
| 一键装 iPad 脚本 `tools/ipad.sh` | ✅ |
| 真机运行、听声音、孩子试玩 | 👤 |

### V1

| 交付物 | 系统 | 状态 |
|---|---|---|
| 场景导航：首页四个入口，各场景回首页按钮 | nav | ✅ |
| 列车生成器按车型参数化：车头造型、腰带色、门数、无人驾驶 | train | ✅ |
| 图鉴 V1 车型 10 辆数据（1、2、3、4、7、8、9、10、14、15 号线） | train | ✅ |
| 轨道：Path3D、车厢跟随、进度积分 | track | ✅ |
| 点读站台：列车进站、出站，热点补到 10–15 个，含司机、站务员、自动扶梯、安全线 | platform | ✅ |
| 点读列车：拆解图，逐个点部件，10–15 个热点 | train_explode | ✅ |
| 图鉴：8–10 辆，点车听名字、线路、颜色，已看标记 | museum | ✅ |
| 找一找：语音提问，点对庆祝，点错只报名字，问题保留 | quiz | ✅ |
| 小任务：按顺序点「关门、发车、到站、开门」，下一步闪一下 | quiz | ✅ |
| 单推杆驾驶：上推加速、下拉刹车，到站停下开门，停不准也开 | drive | ✅ |
| 家长区：左上角双指按住 3 秒进入；显示触点开关、音量、清图鉴标记 | parent | ✅ |
| TestFlight 稳定版 | — | 👤 需付费开发者账号 |

### V2

| 交付物 | 系统 | 状态 |
|---|---|---|
| 乘客上下车并数数（1–10） | count | ✅ |
| 线路数字、颜色、车头三者配对（拖放） | match | ✅ |
| 简单拼轨：3–4 段大块轨道拼成一个圈，车跑起来 | puzzle | ✅ |
| 图鉴铺到全部线路（含浦江线） | museum | ✅ |

### V3

| 交付物 | 系统 | 状态 |
|---|---|---|
| 简化线路图（3–5 站），坐车到站，自己搭线路 | linemap | ✅ |
| 换乘 | linemap | ✅ |
| 红绿灯信号：红灯停、绿灯走 | linemap | ✅ |
| 轨道沙盒和道岔，转向架各自跟随曲线 | sandbox | ✅ |

### 试玩准备

依据 `docs/plans/next-phase.md` 第二节「试玩前的准备」。

| 交付物 | 系统 | 状态 |
|---|---|---|
| 触点日志加 `scene`、`finger`、`edge_px` 三列，按场景统计，首页和驾驶接日志 | hotspot、parent | ✅ |
| 事件日志 `user://play_log.csv` | playlog | ✅ |
| 分场景报表 `bun run play-report`，读 Mac 上的日志 | playlog | ✅ |
| 模拟孩子脚本 `tools/sim_child.gd` | simchild | ✅ |
| 第 1 轮模拟测试 | simchild | ✅ |
| 配对：配好的车头不压同一行没配的车头 | match | ✅ |
| 点偏命中率低于 70% 的 8 个热点 | hotspot | ✅ |
| 驾驶辅助停站（驾驶系统、家长区开关） | drive、parent | ✅ |
| 录音工具 `record-sheet`、`split-take`，`--force` 不冲掉真人录音 | scripts-ts | ✅ |
| 难度参数：数一数提问降难，配对一直挑颜色差得远的线路 | count、match | ✅ |
| 线路图地图背景：河、绿地、街道，形状来自 `linemap.json` | linemap | ✅ |
| 洗车：首页 10 个入口（5 列 2 行）、wash 场景、内容；模拟孩子「来回抹」、冒烟加洗车 | nav、wash | ✅ |
| 一个场景多个小任务：`tasks`，每个一个模式按钮 | quiz | ✅ |
| 坐地铁小任务：刷卡进站、站到黄线后、开车门、先下后上；模拟孩子「坐地铁」、冒烟加坐地铁 | platform | ✅ |
| 第 2 轮模拟测试，导出包冒烟查漏打包 | simchild | ✅ |
| 手测清单 `docs/plans/hand-test.md` | docs | ✅ |
| 录音清单 `docs/plans/record-list.md`，第一批含新玩法台词 | scripts-ts | ✅ |

### 只能由用户完成

- 插上 iPad 跑 `tools/ipad.sh`，听声音、看延迟。
- 买开发者账号，上传 TestFlight。
- 真人录音：`bun run record-sheet` 出两个人的清单，录好后 `bun run split-take`。地铁实地录音。
- 孩子试玩，按触点日志调热区。
- 真机看家长区中文是否缺字（`Heiti SC` 只在 Mac 上验证过替代字体），试左上角两指按 3 秒是否顺手。
- 真机看站牌、线路按钮、线路图站名的中文字形，它们用默认字体。
- 试听全部语音和音效。语音是本机 `say` 生成的占位，音效是 ffmpeg 合成的，没人听过。
- 真机测帧率和启动时间。Mac 上的帧时间被 120Hz 垂直同步卡在 8.3 毫秒，不代表 iPad。
- 车型全是代码灰盒，`vehicles.json` 没有 `model` 字段，`TrainBuilder` 不读模型。换真实模型的做法见 `docs/plans/next-phase.md`。
- 家长区「内容范围」默认是全部（V1–V3 十个入口），按孩子年龄重选。

## 共享约定

### 场景与导航

- 场景 id 对应 `scenes/<id>/<id>.tscn`，在 `content/scenes.json` 登记，在 `tools/build_scenes.gd` 的 `SCENES` 登记。
- autoload `Nav`：`Nav.go(scene_id)` 切场景，`Nav.home()` 回首页。切场景时停掉当前语音。
- 主场景是 `hub`。首页入口来自 `scenes.json` 里带 `hub_icon` 的行，按 `release` 过滤。4 个以内排两列，6 个以内排三列，8 个以内排四列（7 个是 4+3，8 个是 4+4），9 个排成 3×3，10 个排成 5 列 2 行。
- 版本开关只有一个：家长区「内容范围」，存档键 `content_release`，三档：`v1` 只看 V1，`v2` 看到 V2，空串看全部（含 V3）。首页入口（`ContentDB.hub_entries`）和图鉴车型（`ContentDB.vehicles_up_to`）都用 `SaveStore.content_release()` 过滤，空串表示全部。新版本的入口登记 `release` 后自动受它控制，不再加别的版本开关。
- 除首页外，每个场景右上角有一个大的回首页按钮（`HomeButton`），按下即触发。左上角 220×220 留给家长手势（autoload `ParentGate`），那里的触摸被吞掉，不放可点的东西。
- 孩子不识字：入口、按钮、提示一律用图形和语音，不用文字。线路号数字和站牌除外。

### 内容数据

- 新的台词统一放 `content/voice_lines.json`：`{ id, text_zh, voice }`，`text_zh` 不超过 10 个字。代码按 id 取，`ContentDB.voice(id)` 返回资源路径。
- 新音效配方加进 `scripts-ts/src/gen_audio.ts` 的 `SFX`，语音用本机 `say` 婷婷生成。不调用外部 TTS。
- 车型字段扩展（`vehicles.json`）：
  - `head_style`：`round`、`flat`、`wedge`、`trapezoid`、`apm`
  - `doors_per_side`：每节每侧门数
  - `driverless`：是否无人驾驶
  - `head_color`：`line` 车头涂线路色，`white` 车头白色加线路色面罩
- 热点行可以用 `set` 代替 `scene`：带 `set` 的热点属于一套车型热点（`hotspot_set`），由加载了该车型的场景绑定。`ContentDB.hotspots_for(scene_id, hotspot_set)` 返回本场景热点加该套热点。
- 场景用 `scenes.json` 的 `set_hotspots` 选套里的热点，不写时绑定整套。一个热点要多绑几个节点时写 `hotspot_also`（热点 id 到节点路径，每段可用 `*`）：拆解列车用它让每扇车门都是车门，站台远景不用。小部件只在放大的场景里绑，站台这种远景不绑，免得点击区太小。内容校验检查列出的 id 属于该场景车型的套。
- 所有新字段同步写进 `scripts-ts/src/schema.ts` 和校验。
- 地铁车型共用热点套 `metro`（A、C 型节点命名一致），浦江线单独 `apm_type`。
- 场景自动流程的音效写在 `scenes.json` 的 `sfx`（键到路径），`gen_audio.ts` 和校验都会收集。
- 配对的挑线路规则写在 `scenes.json` match 行的 `pick`：`{ far_rounds, far_gap }`。不写 `vehicle_id`。
- 数一数的难度表写在 `scenes.json` count 行的 `rounds`，轮换车型写在 `vehicles`。不写 `vehicle_id`：带 `vehicle_id` 的场景按版本轮换全部车型，校验会要求每条线路有进站台词。
- 驾驶场景的车站写在 `scenes.json` 的 `stations`：`{ id, name_zh }`，最多 3 个。每站要有 `drive_next_<站>`、`drive_arrive_<站>` 两条台词，另有一条 `drive_go`，校验会查。
- 站牌和屏蔽门用 `systems/common/station_kit.gd`（`StationKit`），站台和驾驶共用。
- 线路图写在 `content/linemap.json`：`route` 行是坐地铁的地图（站、两条线、信号灯位置、自动车、题目），`build` 行是搭线路的站位和两种笔色。坐标是 1440×1080 设计像素，画在 CanvasLayer 上。详见 `docs/plans/linemap.md`。
- 轨道块定义写在 `content/track_pieces.json`：`cells` 占的格子，`ports` 端口（`{ cell, side }`，side 为 N/E/S/W，端口在这条边的中点、朝外），`routes` 相通的端口对（可选 `bend` 手柄长度）。拼轨关卡写在 `content/puzzles.json`：`slots`（`{ piece, at, rot }`）、`fixed`、`tray`。两个端口在同一条边上、朝向相反就相连；环是否闭合由 `TrackKit.trace` 按端口算。沙盒和道岔沿用这套定义：道岔是 3 个端口、2 条 route，岔尖端口同时在两条 route 里；摆放的 `state` 选从岔尖进去走哪条，从两条腿进去总是回岔尖。沙盒的底板、托盘、车库、车型写在 `scenes.json` sandbox 行的 `sandbox` 字段，详见 `docs/plans/sandbox.md`。

### 交互

- 点按走 `TapRouter`。拖动、拖放、推杆用独立的输入处理，不经过 150 毫秒全屏去抖。
- 拖放用 `systems/drag/` 的 `DragHold`：一根手指拿一个东西，移动超过 16 像素才算拖，`DragHold.nearest` 找吸附半径内最近的目标。
- 拖放目标要大，松手离目标近就吸附。
- 模式按钮放左下角（`QuizModes`），底部被别的按钮占了时往上挪。庆祝和提示光圈用 `systems/quiz/` 的 `Celebration`、`HintRing`，新玩法复用。
- 不计分、不计时、没有失败画面和奖励贴纸。点错只报出点到的是什么。
- 可点的东西离屏幕边缘至少 80 像素（按 1440×1080 计）。

### 验收

每个系统做完：`tools/check.sh` 通过；对受影响场景截图并看图；在本文件更新状态。改了输入、导航或布局，再跑一次整机冒烟 `godot --path . --resolution 720x540 -s tools/smoke.gd`，看它存的 12 张截图。改动超过 200 行时，先在 `docs/plans/<系统>.md` 写计划。
