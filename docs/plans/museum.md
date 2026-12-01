# 图鉴（museum）

图鉴是一面展墙。每页 2 行 2 列，放 4 个展台，每个展台上一节侧视的车头车，车头微微朝向镜头。左右两侧各一个大箭头，按下即翻页。也可以水平拖动翻页。翻页时相机平滑横移。

## 车型和版本

展出的车型来自 `ContentDB.vehicles_up_to(max_release)`：release 不高于 `max_release` 的车型，按表里顺序。`max_release` 取家长区的内容范围 `SaveStore.content_release()`。空串表示全部展出。

## 点车

每辆车一个热点，热点行在代码里拼，交给 `TapRouter`。三层：

1. 名字：`museum_name_<车型 id>`。有昵称说「1号线列车，胖头鱼」，没有说「这是3号线列车」。
2. 线路：`museum_line_<线路 id>`，说「它在1号线上跑」。同时鸣笛（`scenes.json` 的 `sfx.horn`），车灯闪。
3. 颜色：`museum_color_<线路 id>`，说「它是红色的」。同时腰带闪光。

车灯和腰带动画每辆车单独建，动画名带车型 id（`blink_<车型 id>`、`belt_<车型 id>`）。`LayerPlayer` 按名字找第一个播放器，同名动画只会播第一辆车。

## 已看标记

点到一辆车就 `SaveStore.mark_seen`。没看过的车，展台上方有一颗闪烁的小星光，看过后淡出。星光不在车的节点下，不撑大点击区。不显示数量和进度。

## 输入

- 点车、点空白：`TapRouter`。点空白处有涟漪和 `miss_sfx`。
- 箭头：`PageArrows`（CanvasLayer），`_input` 里按下即翻页并吞掉事件。到头那侧的箭头隐藏，也不吞事件。
- 拖动：`PageSwiper`，`_input` 里读触摸和 `InputEventScreenDrag`，不吞事件，不经过去抖。拖动时相机跟手，松手超过阈值翻一页，否则回弹。到头时阻尼。按下即触发，所以从车上起手的拖动会先触发这辆车。

## 存档隔离

`SaveStore` 加 `use_path(path)` 和 `clear_seen()`。测试和截图脚本切到测试专用路径，测完切回。

## 改动

| 文件 | 改动 |
|---|---|
| `scenes/museum/museum.gd` | 重写：展墙、展台、翻页、点车、星光。 |
| `scenes/museum/page_arrows.gd` | 新增 `PageArrows`。 |
| `scenes/museum/page_swiper.gd` | 新增 `PageSwiper`。 |
| `autoload/ContentDB.gd` | `vehicles_up_to`。 |
| `autoload/SaveStore.gd` | `use_path`、`clear_seen`。 |
| `content/scenes.json`、`content/voice_lines.json` | museum 的音效，57 条台词。 |
| `scripts-ts/src/*` | 台词 id 规则，校验每辆车三条台词齐全。 |
| `tests/unit/test_museum.gd` | 新增。 |
