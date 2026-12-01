# 简单拼轨（puzzle）

画面中间是底板，上面有一个环的空槽轮廓（浅色凹槽）。环由 3–4 个槽组成，其中 1 段已经摆好，上面停着一列 2 节小车。屏幕下方的托盘里放着缺的轨道块，后几轮多给 1 块干扰块。孩子把块拖到底板上：松手时离某个形状相同的空槽够近，块就吸进去，自动转到正确方向，咔哒一声，说「拼上啦」。形状不对或太远：块滑回托盘，说它的名字（「这是弯道」）。

摆上的块连成闭合环后：轨道闪一下，列车鸣笛，沿环跑两圈，停下，庆祝，下一轮。环是否闭合由端口配对算出，不数槽位。

## 轨道块定义

`content/track_pieces.json`，每行一种块。网格坐标 x 朝右、y 朝屏幕下方（世界 +Z）。

```json
{ "id": "curve", "name_zh": "弯道", "voice": "piece_curve", "color": "#F28C28",
  "cells": [[0, 0]],
  "ports": [{ "cell": [0, 0], "side": "W" }, { "cell": [0, 0], "side": "S" }],
  "routes": [{ "ports": [0, 1] }] }
```

- `cells`：块占的格子（未旋转时）。
- `ports`：端口。`cell` 加 `side`（N、E、S、W）表示端口在这个格子的哪条边的中点，朝向就是这条边的外法线。
- `routes`：哪两个端口相通。可选 `bend`：贝塞尔手柄长度（格），不写时按圆弧算。V3 的道岔是 3 个端口、2 条 route。
- 旋转 `rot` 是顺时针 90° 的次数（俯视）。

两个端口相连的条件：两边格子相邻，方向相反（A 的格子加 A 的方向等于 B 的格子，且 B 的方向是 A 的反方向）。闭合的条件：每个端口都有对端；从第一块沿 route 走，回到起点，且经过全部块。

## 关卡表

`content/puzzles.json`，按顺序轮，走完从头再来。

```json
{ "id": "ring", "slots": [{ "piece": "curve", "at": [0, 0], "rot": 3 }, ...], "fixed": 0, "tray": ["curve", "curve", "curve"] }
```

- `slots`：槽位。`at` 是块的格子 [0,0] 旋转后所在的格子。
- `fixed`：已经摆好的槽的下标。
- `tray`：托盘里的块，按顺序从左到右。必须盖住其余各槽，最多多 1 块。

| 关卡 | 形状 | 托盘 |
|---|---|---|
| ring | 4 个弯道的小圆 | 3 弯 |
| ring_u | 大弯道 + 2 弯 | 大弯 + 弯 |
| oval | 2 大弯道 + 2 直道（长圆） | 大弯 + 2 直 |
| ring_plus | 同 ring | 3 弯 + 1 直（干扰） |
| ring_u_plus | 同 ring_u | 大弯 + 弯 + 1 直（干扰） |
| oval_plus | 同 oval | 大弯 + 2 直 + 1 弯（干扰） |

## 文件

| 文件 | 职责 |
|---|---|
| `content/track_pieces.json`、`content/puzzles.json` | 块定义和关卡表。ContentDB 读入 `track_pieces`、`puzzles`；示例数据里没有这两张表，缺文件就是空表。 |
| `scripts-ts/src/track.ts` | 校验用的同一套端口配对和闭合判断。 |
| `systems/puzzle/track_kit.gd` | `TrackKit`。块定义的旋转、端口、配对、环遍历、route 取样点。纯逻辑。 |
| `systems/puzzle/block_builder.gd` | `BlockBuilder`。搭块（底板、路基、钢轨）和空槽轮廓。 |
| `systems/puzzle/puzzle_levels.gd` | `PuzzleLevels`。从 ContentDB 读关卡，按轮次取。 |
| `scenes/puzzle/puzzle.gd` | 摆放、拖放、吸附、闭合、跑车、庆祝、下一轮。 |

## 交互和布局

- 相机正交斜俯视（俯角 65°），一格 8 个世界单位、230 像素宽、约 208 像素高。底板居中偏上，托盘在下方，托盘块按原尺寸摆，未旋转。
- 一格弯道的半径只有半格，标准车放上去太挤。块上的轨道和闭合环的轨道整体缩小 0.6（`BlockBuilder.TRACK_SCALE`），车跟着变小。跟随器的进度、车距、车速都按轨道自己的单位算。
- 闭合后用全部块的 route 取样点连成闭合 TrackPath，它自己的钢轨和轨枕藏起来（块上已经有）。列车从开局摆好的那块换到环上，进度不变。
- 拖动用射线和地面求交。吸附：在形状相同的空槽里找离块中心最近的，屏幕距离 ≤ 吸附半径。
- 按下即拿起并报名字。车：鸣笛。已摆好的块：报名字。空白：涟漪加音效。
- 可点的东西离边缘 ≥ 80 像素，不碰左上角 220×220 和回首页按钮。每块点击区 ≥ 200 像素。

## 内容

- `scenes.json` 登记 `puzzle`：`release: v2`、`hub_icon: puzzle`、`hub_color`、`miss_sfx`、`sfx`（snap、horn、shine、run、cheer）。不写 `vehicle_id`。
- 台词：`go_puzzle`、`puzzle_start`、`puzzle_snap`、`puzzle_go`、`puzzle_done`，每种块一条名字（`piece_straight`、`piece_curve`、`piece_uturn`），块的 `voice` 写台词 id。
- 新音效 `sfx/track_click.ogg`（咔哒）。
- 校验：有 puzzle 场景时查台词、音效、两张表非空；每关的块存在、托盘盖住空槽且最多多 1 块、整圈按端口配对闭合；块的 route 端口下标合法、端口在块的格子里。

## 首页

入口数 ≤4 排 2 列，≤6 排 3 列，≤8 排 4 列（7 个入口为 4+3），9 个排成 3×3。

## 测试

端口配对和闭合（正例、缺一块、错块）；拖到匹配槽吸附并自动转向；不匹配或太远滑回并报名字；闭合后生成闭合 TrackPath，车跑完一圈（s 取模）；关卡从 content 读；点击区和边距；首页入口数随版本开关变化。
