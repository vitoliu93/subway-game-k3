# 事件日志

## 目标

试玩和模拟测试的「该改」表要算停留时间、回首页、翻页、答题、拖放、驾驶开门。触点日志只记 TapRouter 收到的点按，算不出这些。事件日志补上它们，只记「该改」表用得到的事件。

## 文件

`user://play_log.csv`，表头 `unix_time,scene,event,detail`。

- `scene` 是场景 id（`.tscn` 文件名），和触点日志的 `scene` 列一致。启动事件的 `scene` 为空。
- `detail` 是 `键=值`，多个用 `;` 隔开。值里的逗号、分号、换行换成空格。
- 写入沿用触点日志的做法：文件不存在先写表头，存在就追加。表头不同时改名成 `.old`。

## 事件

| event | 什么时候记 | detail | 「该改」表里的用途 |
|---|---|---|---|
| `app_start` | 首页第一次载入 | `latency_ms`（`AudioServer.get_output_latency()`） | 音频延迟 |
| `enter` | 进场景 | `from`（上一个场景） | 停留时间、主动进场次数 |
| `leave` | 离开场景 | `secs`（停留秒数）、`to` | 停留时间 |
| `home` | 按回首页按钮 | `secs`（进场后多少秒） | 进场 5 秒内按回首页 |
| `parent_open` | 家长手势成功 | 无 | 孩子进了家长区 |
| `page` | 图鉴翻页（箭头或拖动） | `page`（翻到第几页，从 0 起） | 第 2 页起每页点车次数（和触点日志按时间拼） |
| `count_answer` | 数一数按数字按钮 | `value`、`answer`、`right`（1 或 0）、`first`（本轮第一次答为 1） | 首次答对率 |
| `match_drop` | 配对松手 | `item`（`train:<线路>` 或 `sign:<线路>`）、`result`（`snap` 配上、`wrong` 配错弹回、`none` 附近没目标） | 错配次数、吸附率 |
| `puzzle_drop` | 拼轨松手 | `piece`、`result`（`snap` 或 `back`） | 吸附率 |
| `throttle_first` | 本次进驾驶后第一次抓推杆 | `secs` | 进场 20 秒推杆没动过 |
| `dock_open` | 驾驶到站开门 | `station` | 到站开门次数 |
| `overshoot` | 驾驶冲过站（目标站换成下一站，没停） | `station` | 冲过站次数 |
| `quiz_found` | 找一找答对 | `target`、`taps`（这题点了几次，含答对那次） | 3 次以内点对的比例 |
| `wash_part` | 洗车一个部件的泥点擦完 | `part`（热点 id） | 每辆车擦完几个部件 |
| `wash_done` | 洗车泥点全部擦完 | `seconds`（从开始擦到擦完） | 擦完一辆车的秒数 |

停留时间用 `enter` 到下一个 `leave` 算。`Nav` 记下当前场景和进场时刻；首页是主场景，不经过 `Nav.go`，由首页 `_ready` 调 `Nav.boot("hub")` 记 `app_start` 和 `enter`。

## 代码

- `systems/playlog/play_log.gd`：`class_name PlayLog`，静态类。`PlayLog.path`（默认 `user://play_log.csv`）、`event(scene, event, detail)`、`scene_of(node)`（往上找第一个有 `scene_file_path` 的节点）、`read(path)`、`clear(path)`。
- 接入点：`Nav.go`、`Nav.boot`（`enter`、`leave`）；`HomeButton`（`home`）；`ParentGate.tick`（`parent_open`）；`museum.turn`；`count._on_answered`；`match.touch_up`；`puzzle.touch_up`；`drive`（推杆 `grabbed`、`_dock` 开门、`_run` 里目标站跳过）；`QuizRunner`（`quiz_found`，加一个每题点击计数）；`wash._clean`（`wash_part`、`wash_done`）。
- 测试和冒烟换文件：`tests/pre_run_hook.gd` 设 `PlayLog.path = "user://test_play_log.csv"`，`tools/smoke_driver.gd` 设 `user://smoke_play_log.csv`，和 `TouchLog.default_log_path` 一样。
- 家长区「清空日志」同时清空触点日志和事件日志。

## 验收

- GUT：每种事件至少一条断言，`detail` 拆得开；测试不写真实日志。
- 整机冒烟后 `smoke_play_log.csv` 里有 9 个入口的 `enter`、`leave`、`home` 和一次 `parent_open`。
- `tools/check.sh` 通过。
