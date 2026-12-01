# 场景导航与首页（nav）

## 数据

- `scenes.json` 每行加 `release`。首页入口行再加 `hub_icon`（`platform`、`train`、`museum`、`drive`）和 `hub_color`（底座颜色）。
- `voice_lines.json`：`{ id, text_zh, voice }`。入口台词 id 固定为 `go_<场景 id>`，校验检查每个入口都有台词。
- `ContentDB.voice(id)` 返回资源路径；`ContentDB.hub_entries(release)` 返回带 `hub_icon` 且 `release` 不高于给定版本的行。
- `gen_audio.ts` 生成 `voice_lines.json` 里的语音。

## 代码

- `autoload/Nav.gd`：`go(scene_id)`、`home()`、`scene_path(scene_id)`。切场景前 `VoiceQueue.stop()`。实际切换走可替换的 `changer`，测试里换成实例化。
- `systems/nav/hub_icons.gd`：按 `hub_icon` 用 `Geo` 拼小模型。首页和占位场景共用。
- `systems/nav/home_button.gd`：`CanvasLayer`，右上角圆形按钮，代码画小房子。在 `_input` 里只认 `InputEventScreenTouch` 按下，命中圆内就吞掉事件并 `Nav.home()`。
- `systems/nav/placeholder.gd`：占位场景搭建：地面、相机、图标、`HomeButton`。
- 首页：2×2 排入口。点击走 `TapRouter`，热点行由入口行合成，一层：入口语音。按下后上锁，等语音播完（上限 2 秒，最长的入口语音约 1.7 秒）再 `Nav.go`。
- 新场景 train_explode、museum、drive、parent 各一个根脚本，调占位搭建。platform 加 `HomeButton`。
- 主场景改为 hub。

## 测试

- Nav 切到每个登记场景；HomeButton 按下触发 home，按钮外不触发。
- 首页入口数等于 v1 入口行数；每个 `hub_icon` 有图标；入口碰撞盒投影在边距 80 像素内；点入口后切到对应场景。
- platform 热点中心不落在回首页按钮圆内。
- voice_lines 加载。
