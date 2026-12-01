# 模拟孩子脚本

## 目标

按 `docs/plans/next-phase.md` 第二节「电脑模拟测试」的四种画像，加上洗车的「来回抹」和站台的「坐地铁」，跑一遍，输出机器可读的结果，判定「该改」表里能模拟的信号：脚本错误、卡死、进了家长区、点偏命中率、驾驶开门次数。

## 用法

`godot --headless --path . -s tools/sim_child.gd [-- 画像...]`

- 画像取 `random`、`offset`、`drive`、`wrong`、`scrub`、`ride`，不写时六种都跑。
- 可以不开窗口：拾取靠物理射线和相机投影，不用渲染。注入的触摸坐标按根视口的拉伸变换换算，开窗口跑也对。
- 存档用 `user://sim_save.cfg`（内容范围设为全部），触点日志和事件日志用 `user://sim_touch_log.csv`、`user://sim_play_log.csv`，每次开跑先清空。
- 结果写 `tmp/sim/sim_result.json`，终端打印摘要。`bun run play-report --prefix sim_ --sim ../tmp/sim/sim_result.json` 把模拟结果和日志指标放进同一份报表。
- 有脚本错误、卡死或进了家长区，退出码非零。随机数固定种子，结果可重复。

## 结构

和冒烟一样分两个文件。`tools/sim_child.gd` 是 `SceneTree` 入口：装错误钩子（记下出错时正在跑的画像和场景）、总超时看门狗，等自动加载就绪后加载 `tools/sim_child_driver.gd` 执行。

## 六种画像

### 乱点 `random`

10 个入口各进一次（`Nav.go`），场景进入后：

- 全屏随机点 200 次。每次 75% 是点按，25% 是 20–80 像素的短拖动（分 4 步），10% 的点按同时按下第二根手指。两次之间隔 2–6 个物理帧，不等去抖。
- 有模式按钮的场景（站台、拆解列车、图鉴），10% 的落点改到随机一个模式按钮里。每个按钮按了几次记在 `mode_taps`，有按钮一次没按到就报问题。
- 当前场景变成首页：记一次回首页按钮被点到，重新 `Nav.go` 回来接着点。
- 当前场景变成家长区：记为错误。
- 卡死：任何一帧墙钟超过 1 秒，或者 200 次点完时场景还没在跑（`get_tree().current_scene` 为空）。

### 点偏 `offset`

不注入事件，直接用 `TapRouter.pick` 判定，快且不出声：

- 场景和状态：首页；站台停站（`skip_to_dwell(0)`）；拆解列车拆开后（`skip_explode()`）；图鉴每一页（`go_to_page(p, false)`）；驾驶停站（`skip_to_dwell(0)`）；数一数上车阶段（`skip_to_boarding()`）。
- 每个热点取 `TapRouter.aim(id)` 作瞄准点，x、y 各加正态偏移，标准差 30 和 50 像素两档，每档 200 次（50 次时同一热点两次跑相差可达 10 个百分点）。
- 落点出了画面、在家长手势区里、被会吞掉事件的控件盖住（回首页按钮、模式按钮、推杆、线路圆点、翻页箭头、数字按钮），算没点中。否则 `pick` 得到的热点 id 等于目标才算命中。
- 输出每个热点两档的命中率，30 像素一档低于 70% 的标出来；另记没点中的落点去了哪里（`miss_30`、`miss_50`：`blank` 空白，`control` 画面外、手势区或控件，其余是接走它的热点 id）。
- 配对、拼轨、线路图、沙盒不走 TapRouter，不在这一项里。

### 驾驶四种推法 `drive`

驾驶场景关掉 `_process`，用 `advance(1/60)` 快进 180 秒，每步直接写推杆档位：

1. `full`：一直推到顶。
2. `pulse`：推 3 秒、松 2 秒，循环。
3. `release_on_announce`：推到顶；车离目标站进入「前方到站」距离后松手，直到停站开门或开过这一站，再推到顶。
4. `brake_on_announce`：推到顶；进入「前方到站」距离后拉到底，直到车停住，再推到顶。

停站时（门开着）档位不起作用，照写不误。输出每种推法的到站开门次数（进 `DWELL` 的次数）和冲过站次数。

### 总答错 `wrong`

每项都关掉场景 `_process`，用 `advance` 快进，点按走场景自己的入口（`TapRouter.press`、`hud.press`、`touch_down/move/up`），每一步限时，超时算卡死：

- 数一数：上车 3 人，逐个点上车，提问后连点 5 次错的数字按钮（每次等重数完回到提问），再点对，要能进下一轮。
- 配对：每辆车头先拖到一个还没配好的错牌子上，再拖到对的牌子上。三对配完要能进下一轮。最后一辆没有错的空牌子可拖，直接配对。
- 找一找：站台停站，进找一找，每题先点 3 个不是答案的热点，再点答案，连答 3 题，要能问出下一题。

### 来回抹 `scrub`

洗车场景关掉 `_process`，快进到车停好。手指按在车的投影框左上，不松手，用真实拖动事件（`InputEventScreenDrag`，每步 40 像素）左右来回横扫，每扫完一行往下挪一个刷子半径，扫到车底算一遍。一遍后还有泥点就再扫，最多 4 遍。泥点要全部擦掉，之后快进 20 秒内要来下一辆车。结果记泥点数、剩几块、扫了几遍、拖动步数。

### 坐地铁 `ride`

站台关掉 `_process`，用 `advance` 快进。用真实触摸按小人按钮，要进入坐地铁小任务。之后每一步等提示出来（限时 60 秒），用 `TapRouter.press` 点提示的热点的瞄准点，这一步要开始做。四步做完要回到探索，`Platform/Passenger` 要留在站台上、看得见，之后要有下一班车进站。结果记点过的热点和出错说明。

## 输出

`tmp/sim/sim_result.json`：

```json
{
  "errors": [{ "where": "random/platform", "line": "..." }],
  "random": { "<场景>": { "taps": 200, "home_hits": 3, "parent_opened": false, "stuck": false } },
  "offset": { "<场景>": { "<热点>": { "hit_30": 0.92, "hit_50": 0.71, "low": false } } },
  "drive": { "full": { "dock_open": 0, "overshoot": 9 } },
  "scrub": { "ok": true, "spots": 10, "left": 0, "passes": 1, "moves": 138, "next_car": true },
  "ride": { "ok": true, "steps": ["gate", "safety_line", "door", "passenger"], "note": "" },
  "wrong": { "count": { "ok": true, "note": "" } }
}
```

## 验收

- 六种画像都能跑完，生成结果文件，`play-report` 能读。
- `tools/check.sh` 通过（脚本不进 GUT，但不能破坏现有检查）。
