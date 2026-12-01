# 找一找和小任务（quiz）计划

## 组件（`systems/quiz/`）

- `ModeButton`：左下角圆形大按钮（直径 150，离边缘 ≥80）。拆解场景底部是线路按钮，模式按钮放在那排上面；图鉴左下压着车，放在两排展台之间、左箭头右边。图形是放大镜（找一找）或旗子（小任务）。按下即触发，吞掉事件，`TapRouter` 收不到。进入模式后按钮变黄。
- `QuizModes`：每个支持的场景挂一个。读 `scenes.json` 的 `modes`，建按钮、`QuizRunner`、`TaskRunner`、`Celebration`、`HintRing`。两个模式互斥，再按一次回到探索。
- `QuizRunner`：找一找。题目来自热点行的 `quiz: { text_zh, voice }`。图鉴的车型题由场景按线路生成（台词 `museum_quiz_<线路>`）。
- `TaskRunner`：小任务。步骤来自 `scenes.json` 的 `task`：`{ hotspot, action, voice }`。动作由场景执行，Runner 只问「做完没有」。
- `Celebration`：彩色纸屑和星星从目标处飞散，1.6 秒，欢呼音效来自场景 `sfx.cheer`。只画，不接输入。
- `HintRing`：2D 光圈，每帧跟住热点在屏幕上的位置。慢闪（任务下一步）和快闪三下（提示）两种。

## TapRouter

加 `quiet`。为 true 时命中只弹跳、发 `hotspot_tapped(id, 0)`，不推进层级、不播内容，由 Runner 决定播什么。退出模式时 `quiet = false` 并归零层级。点空白不变。

## 找一找

- 出题：场景给 `can_ask(id)`。Runner 再要求热点存在、中心在屏幕安全区内、拾取中心点到的是它自己。站台车上的热点只在停站且剩余停站时间够时出；图鉴只出当前页的车。
- `can_ask` 只管选题。问出去的题只要目标还点得到就保留；目标开出画面、翻页后换一题。
- 点对：弹跳、庆祝、「找到啦」，1.8 秒后出下一题。点错：播被点物体第 1 层，问题保留，2 秒后重问；连续错 3 次，目标闪一下。
- 时间全部走 `advance(delta)`，测试手动推进。

## 小任务（站台）

步骤：关门（车门）→ 发车（车头）→ 到站（站牌）→ 开门（车门）。

站台加 `task_hold`。为 true 时：停站不自动关门；关门后不自动出站；出站后不自动来下一班；进站后门不自动开。站台提供 `task_ready()`、`task_do(action)`、`task_busy()`。任务完成或退出时 `task_hold = false`，默认流程接着走。

进入任务时车不在站（进站中或正在出站），下一班照常进站开门，Runner 等门全开后再出第一步。只有孩子自己发的车开走后，站台才停住不来下一班。

## 内容

- `hotspots.json`：每个热点加 `quiz`。
- `scenes.json`：`modes`、`task`、`sfx.cheer`。
- `voice_lines.json`：模式语音、找到啦、任务提示、完成、图鉴车型题。
- 校验：支持找一找的场景至少 6 题；任务步骤热点属于本场景，台词存在。
