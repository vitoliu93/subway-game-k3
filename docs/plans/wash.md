# 洗车

玩法定义见 `docs/plans/next-phase.md` 第三节玩法 B。本文件只写做法。

## 改动顺序

每次只改一个系统，每次都要通过 `tools/check.sh`：

1. nav：
   - `Hub.LAYOUTS` 加 10 个入口的档：5 列 2 行。
   - `HubIcons` 加 `wash` 图标：一个车头车加一个喷头，下面几颗水珠。
   - 测试断言 `layout_for(10)` 是 5 列。
2. wash 场景和 `systems/wash/`：
   - `tools/build_scenes.gd` 的 `SCENES` 登记 `wash`。
3. 内容：
   - `scenes.json` 的 `wash` 行，8 条台词，`scrub` 和 `splash` 两个音效配方。
   - `schema.ts` 和校验同步。

第 2、3 步互相依赖：场景读内容，内容校验要知道场景。所以第 3 步的内容先写进去，再写场景代码。两步一起跑 `check.sh`，分两段写进结果文件。

## 内容

`scenes.json` 的 wash 行：

```json
{
  "id": "wash", "release": "v1", "name_zh": "洗车",
  "hub_icon": "wash", "hub_color": "#4FC3E8", "miss_sfx": ["sfx/pop.ogg"],
  "sfx": { "scrub": "sfx/scrub.ogg", "pop": "sfx/pop.ogg", "splash": "sfx/splash.ogg",
           "horn": "sfx/horn.ogg", "run": "sfx/train_run.ogg", "cheer": "sfx/cheer.ogg" },
  "wash": {
    "vehicles": ["sh_01A05", "sh_02A05", "..."],
    "brush_px": 70,
    "parts": [
      { "hotspot": "train_head", "node": "Car1/Head", "spots": 2 },
      { "hotspot": "window", "node": "Car1/Windows/Window*", "spots": 2 },
      { "hotspot": "door", "node": "Car1/Door*", "spots": 2 },
      { "hotspot": "belt", "node": "Car1/Stripe", "spots": 2 },
      { "hotspot": "wheel", "node": "Car1/Bogies/Bogie*", "spots": 2 }
    ]
  }
}
```

`node` 的路径相对车（`Train`），每段可以用 `*`，用 `HotspotBinder.match_nodes` 展开。一个部件有几个节点时，泥点轮流挂在这几个节点上。车轮用转向架节点：转向架在侧视时是一整块，比单个车轮大。

内容校验查这些：

- 车型存在、属于 `metro` 套、不是 APM。
- 每个 `hotspot` 属于 `metro` 套，有 `wash_clean_<hotspot>` 台词。
- 泥点总数 8–10。
- `wash_start`、`wash_done`、`go_wash` 三句台词。
- 6 个音效键。

`node` 在车上找不找得到，TypeScript 查不了，由 GUT 测试对每辆车逐个检查。

## 场景（`scenes/wash/wash.gd`）

- 正交侧视，相机在车的 +Z 一侧，车门朝镜头。
- 车头车 `TrainBuilder.build_single_car`，车头朝 +X：从左边开进来，停在正中，洗完往右开出去。
- 车宽约占画面的六成。
- 流程分 5 个阶段：
  - `ARRIVING`：开进来，播 `run`。
  - `WASHING`：播 `wash_start`。
  - `SPLASH`：1.5 秒。
  - `CHEER`：庆祝、鸣笛、`wash_done`。
  - `LEAVING`：开出去，然后换下一辆车，回到 `ARRIVING`。
- 输入不走 `TapRouter` 的去抖：
  - `_input` 读触摸，用 `DragHold` 只跟一根手指。
  - 在车的投影框里按下，才算按到车：出海绵，播擦洗声，按中的泥点立刻擦掉，吞掉事件。
  - 没按到车的触摸，交给空行的 `TapRouter`，出涟漪和空白音效。
  - 拖动时，每次移动都擦掉海绵 `brush_px` 范围内的泥点。擦除只在屏幕空间判定。
- 每擦掉一块泥点：播 `pop`（`SfxPool` 最多叠 3 个），泥点缩小消失。
- 一个部件的泥点擦完：部件节点放大再缩回，闪一下，播 `wash_clean_<hotspot>`。新语音打断旧语音。
- 全部擦完：
  - 喷淋 1.5 秒：画面上方落下水珠，播 `splash`。
  - 然后庆祝、鸣笛、`wash_done`，车开出。
- 10 秒没人动：一块没擦的泥点跳一下，重播 `wash_start`。
- 海绵、泡泡、水珠画在 CanvasLayer 上，只画不接输入。

## `systems/wash/`

- `MudKit`：
  - `build_spot(父节点, 位置, 半径, 种子)`：不受光照的扁片，扇形 9 个三角面，边缘不规则。
  - `place(部件节点列表, 个数, rng)`：在部件朝镜头那面的包围盒里，留边取点。
- `WashFx`：CanvasLayer 上的 Control，画海绵、泡泡、水珠。只画，`mouse_filter` 为 IGNORE。

## 事件日志

- `wash_part`：`{part}`，一个部件擦完时记。
- `wash_done`：`{seconds}`，从开始擦到全部擦完用的秒数。

两个事件先在 `docs/plans/playlog.md` 登记。

## 测试（`tests/unit/test_wash.gd`）

- 每辆车的每个部件节点都找得到；泥点总数和内容一致；整车加泥点少于 3000 个三角面。
- 泥点离屏幕边缘至少 80 像素，不进左上角 220×220。
- 按在泥点上，这块立刻擦掉；在车上拖动，路过的泥点擦掉；在空白处按下，`TapRouter` 发出 `missed`。
- 一个部件擦完播 `wash_clean_<hotspot>`；全部擦完后依次是喷淋、庆祝、`wash_done`，车开出，下一辆是下一个车型。
- 10 秒没动，重播 `wash_start`。

测试接口：`start_round(i)`、`advance(delta)`、`touch_down/move/up(手指, 位置)`、`spot_screen(i)`、`spots_left()`、`car_rect()`。

## 模拟和冒烟

- 模拟孩子：
  - 乱点画像加上洗车。
  - 新加一个检查：手指在车的投影框里按「之」字形来回拖。要求泥点全部擦掉，流程走到下一辆车，拖动次数不设上限。
- 整机冒烟：
  - 洗车入口：进入后在车上来回拖，断言至少擦掉一块泥点。
  - `ENTRY_COUNT` 改为 10。
