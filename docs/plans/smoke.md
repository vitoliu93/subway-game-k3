# 整机冒烟 `tools/smoke.gd`

单元测试直接调场景函数，测不到「窗口坐标 → 画面坐标 → `_input` / `_unhandled_input`」这条链。冒烟脚本从主场景启动，用 `Input.parse_input_event` 注入真实触摸，走完整条链。

## 运行

`godot --path . --resolution 720x540 -s tools/smoke.gd`

不能加 `--headless`：要截图。窗口 720×540 小于 1440×1080 画面，坐标换算才测得到。

跑导出的 pck 时换到一个空目录，pck 和脚本都给绝对路径，这样缺的文件不会从工作树补上：

```
ROOT=$PWD; mkdir -p tmp/pckrun && cd tmp/pckrun
godot --main-pack "$ROOT/build/ios/MetroMuseum.pck" --resolution 720x540 -s "$ROOT/tools/smoke.gd"
```

## 两个文件

`-s` 脚本在自动加载之前编译，引用 `SaveStore`、`Nav`、`ContentDB`，或引用了它们的 `class_name` 类（`TouchLog` 等），都会编译失败。所以 `tools/smoke.gd` 只装错误钩子（`Logger`）和超时看门狗，等一帧后加载同目录的 `tools/smoke_driver.gd`，挂到根节点下。执行体不随切场景释放，跑完发 `finished(失败列表)`。

## 坐标

注入的触摸坐标是窗口像素。根视口用 `root.get_final_transform()`（拉伸变换）把它换成 1440×1080 画面坐标，再分发给各节点。脚本里的目标点按画面坐标算，注入前乘上这个变换。

## 隔离

- 存档改用 `user://smoke_save.cfg`，每次先删掉。内容范围设为全部。
- 触点日志改写 `user://smoke_touch_log.csv`。

## 流程

1. 切到 `run/main_scene`（hub）。
2. 首页每个入口：点入口 → 等 `Nav` 切到对应场景，从 `Nav.navigated` 起记加载耗时 → 做一次该场景的真实交互并断言 → 记 5 帧的帧时间、draw call → 截图 → 点回首页按钮 → 断言回到 hub。性能放在交互之后采，场景里的车已经进站。
3. 在 hub 两指按住左上角 3 秒 → 断言进入 parent → 截图 → 回首页。
4. 打印性能表。

## 交互断言

| 场景 | 动作 | 断言 |
|---|---|---|
| platform | 点一个固定热点；停站后点车门 | `hotspot_tapped` 发出该 id；车门是 `door` |
| train_explode | 点线路圆点；点每扇门的中心 | 换到该车；每扇都是 `door` |
| museum | 横向拖动 | 翻到下一页 |
| drive | 推杆上推并按住 | 速度 > 0 |
| count | 拖乘客到车门 | 拖动中拿着；计数 +1；乘客离队 |
| match | 拖车头到同号线路牌 | 该对配上 |
| puzzle | 拖托盘块到同形槽 | 块进槽 |
| sandbox | 托盘拖一块到底板空位 | 底板块数 +1 |
| linemap | 点搭线路按钮，从一站拖到另一站 | 模式切换；当前线路多一站 |

## 失败

任一断言失败、出现脚本错误（`Logger` 收到 `ERROR_TYPE_SCRIPT`），或总时长超过上限，都以非零退出码结束。
