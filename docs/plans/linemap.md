# 简化线路图、换乘、红绿灯信号（linemap）

V3 的线路图场景。两种模式，左下角两个模式按钮切换：

- 坐地铁（默认）：两条线、一个换乘站。语音出题「我们去有船的站」，孩子点相邻站让车开过去，到换乘站点另一条线的车换乘，到站庆祝。1 号线上另有一列自动车，区间有车时信号灯红，孩子的车在站里等，车走了灯变绿，自动出发。
- 搭线路：画面散着 5 个站。孩子从一站拖到另一站画线段，一条线连满 3 站后列车跑一趟、每站报站名。第二条线和第一条线共享的站自动变成换乘站。两条线都跑完后庆祝，换一轮。

轨道沙盒和道岔不在这一步。

## 画法

场景根节点是 `Node3D`（`tools/build_scenes.gd` 固定），线路图画在 `CanvasLayer`（layer 1）里的一个 `Control` 上，坐标是 1440×1080 设计像素，直接写在 content 里。地图层在 `TapRipple`（5）、`Celebration`（7）、按钮（10）下面。

车站 = 线上的站点圆（换乘站是圆环）+ 旁边一张站牌卡片（130×130，上面是图案，下面是站名）。卡片在站点的哪一边由 content 的 `card` 定（N、E、S、W、NE、NW、SE、SW）。列车是线路色的小车，停在站点上，不挡卡片。孩子的车上站着一个小人。

## 数据：`content/linemap.json`

对象数组，每行带 `id` 和 `kind`。ContentDB 按可选表读入 `linemaps`，有 `linemap` 场景时校验要求它存在。

```json
{ "id": "city", "kind": "route",
  "stations": [{ "id": "boat", "name_zh": "轮船站", "icon": "boat", "at": [800, 300], "card": "E" }],
  "lines": [{ "id": "green", "line_id": "sh_L2", "stations": ["boat", "star", "sun", "flower"],
              "signals": [{ "section": 0, "at": [710, 450] }] }],
  "auto_train": { "line": "red", "speed": 0.5, "dwell": 2.0 },
  "quests": [{ "from": "house", "to": "boat" }] }
{ "id": "board", "kind": "build", "map": "city",
  "stations": [{ "station": "house", "at": [300, 420], "card": "N" }],
  "pens": ["sh_L8", "sh_L7"], "stations_per_line": 3 }
```

- `icon`：`house`、`tree`、`star`、`tower`、`boat`、`sun`、`flower`，图形在 `MapIcons` 里画。
- `section` k 是线路第 k 站和第 k+1 站之间的区间。`at` 是信号灯的位置。
- `quests` 按顺序轮，每题把孩子的车放到 `from`。
- 搭线路的站引用 route 地图的站（名字、图案、台词共用），位置另写。

台词（`voice_lines.json`）：每站 `linemap_name_<站>`（站名）、`linemap_ask_<站>`（「我们去有船的站」）；固定的 `linemap_mode_route`、`linemap_mode_build`、`linemap_transfer_here`、`linemap_transfer_done`、`linemap_arrive`、`linemap_red`、`linemap_green`、`linemap_signal`、`linemap_build_start`、`linemap_build_transfer`、`linemap_build_next`、`linemap_build_done`；入口 `go_linemap`。

校验（`validate.ts`）：`line_id` 和 `pens` 在 `lines.json`；route 地图恰好 2 条线、每线 3–5 站不重复、恰好 1 个站同属两线；信号区间在范围内不重复；题目起终点存在、不相同、可达；搭线路的站在 route 地图里、4–6 个、`stations_per_line` 在 2 到站数之间；台词齐全。位置不进安全区（左上家长区、右上回首页、左下模式按钮、边距 80）、点击区不重叠，由 GUT 测试查。

## 规则

区间闭塞：一个有信号灯的区间同时只放一列车进；车站不限车数。车要进的区间里有别的车，就在站里等（红灯停），区间空了自动出发（绿灯行）。自动车守同一条规则，在线路两端来回跑，每站停 `dwell` 秒。这样不会死锁：等着的车只等区间里那列车开到下一站。信号灯显示区间是否有车（有车红、没车绿），点灯播「红灯停，绿灯行」。

坐地铁：
- 车停在站里时，点同一条线上的相邻站 → 开过去，到站报站名。点别的站只报站名。
- 到达目标站 → 庆祝，「到啦」，3.5 秒后下一题。
- 停在换乘站时，另一条线的车停在旁边的区间里等，占着这个区间（自动车也要等它）。小人上车后，车先开回站里。目标在另一条线 → 报站名后播「在这里换乘」，那列车闪。点它 → 小人跳过去，换成那条线的车。
- 空闲 12 秒 → 重播题目，下一步该点的站闪一下。

搭线路（`LineBuilder`，纯逻辑）：
- 当前笔从第一种颜色开始。线是空的：从任一站拖到另一站成第一段。线不空：只能从线的两端拖出，接到不在本线上的站。其他拖法松手后线段消失，不报错。
- 新接的站已在之前画好的线上 → 它变成换乘站，播「这是换乘站」。
- 本线连满 `stations_per_line` 站 → 列车从头跑到尾，每站报站名。跑完换下一种颜色（「再搭一条线」）。两条都跑完 → 庆祝，「线路搭好啦」，4 秒后清空重来。
- 5 个站、每线 3 站，第二条线必然和第一条共享至少一个站。

连续的语音（站名接「在这里换乘」）用场景里的小队列串起来，按语音长度计时，不靠 `is_playing()`。

## 文件

| 文件 | 职责 |
|---|---|
| `content/linemap.json` | 线路图、题目、搭线路站位。 |
| `systems/linemap/line_map.gd` | `LineMap`：站、线、相邻、换乘站、按「站 + 线」广搜出路线。纯逻辑，搭线路的结果也用它。 |
| `systems/linemap/map_train.gd` | `MapTrain`：线上的一列车，位置按站序号计；`BlockSignals`：区间占用和信号灯颜色。 |
| `systems/linemap/line_builder.gd` | `LineBuilder`：搭线路的规则。 |
| `systems/linemap/map_icons.gd` | `MapIcons`：画站标图案、站牌卡片、列车、小人、信号灯。 |
| `systems/common/zh_font.gd` | `ZhFont`：简体中文字体，家长区和线路图共用。 |
| `systems/quiz/mode_button.gd` | 加两种图标：坐地铁、搭线路。 |
| `scenes/linemap/linemap.gd` | 场景：画图、输入、出题、换乘、信号、搭线路、语音队列。 |
| `systems/nav/hub_icons.gd` | 首页入口小模型 `linemap`。 |
| `scenes/parent/parent.gd` | 内容范围改三档：只看 V1、到 V2、全部。 |

首页入口 8 个（4+4）。V3 只在「全部」里出现。
