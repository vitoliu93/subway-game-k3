# 家长区计划

## 家长手势

autoload `ParentGate`（`autoload/ParentGate.gd`），排在 `Nav` 之后。它是一个 CanvasLayer，在 `_input` 里读触摸。

- 左上角 220×220（按 1440×1080 计）是手势区，负坐标（4:3 黑边）也算。区内点不中任何场景的热点，由测试断言。手势区里的按下、拖动、松开一律吞掉，`TapRouter` 收不到。
- 手势区里同时有两根手指按住，开始计时。任一根手指松开、移出手势区，或离按下点超过 60 像素，就取消。
- 按满 3 秒调 `Nav.go("parent")`。已经在家长区时不触发。
- 按住期间在角上画一个细圆环，随时间填满。不出声。
- 调试捷径：debug 版、桌面平台按住 P 键 3 秒，效果同上。
- 时钟可注入（`clock`），测试不用真等 3 秒。

## 音量

`systems/parent/volume.gd`（`Volume`）：建音频总线 `Voice`、`Sfx`，5 档（0 静音，1–4 对应 25%–100%）。设置键 `voice_volume`、`sfx_volume`，默认 4。`VoiceQueue` 和 `SfxPool` 的播放器走各自总线。`SaveStore._ready` 读完存档后调 `Volume.apply_saved()`。

## 家长场景

`scenes/parent/parent.gd` 用 Control 搭两栏，按钮按下即触发。

- 左栏：显示触点（`show_touches`）、内容范围（`content_release`：`v1` 或空串，同时管首页入口和图鉴车型）、语音音量、音效音量、清除图鉴已看标记、引导式访问说明。
- 右栏：驾驶车型（`drive_vehicle`，列出 `ContentDB.swappable_vehicles("drive")`，带线路色块）、触点日志统计和清空日志。
- 右上角挂 `HomeButton` 回首页，和其他场景一致。可点的东西都在左上角手势区外。
- 清除类按钮用 `ConfirmButton`：按一次变成「再按一次确认」，3 秒内再按才执行。

## 触点统计

`TouchLog.stats(path, last_n)` 读 CSV 最近 N 行，返回次数、命中数、命中率、未命中次数、未命中点离最近热点的平均距离和中位距离。`TouchLog.clear(path)` 删日志。日志路径常量 `TouchLog.LOG_PATH`。

## 导出

`project.godot` 显式写 `display/window/ios/hide_home_indicator`、`hide_status_bar`、`suppress_ui_gesture` 为 true（4.7 默认已是 true，iOS 导出预设里没有对应选项）。
