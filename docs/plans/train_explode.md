# 点读列车（train_explode）

画面中间放大摆一节车头车。进场时播「拆开」动画：车顶组件往上浮，转向架和车轮往下沉，车头往前移，车钩往后移，形成爆炸图。之后部件轻微上下浮动。画面下方一排 V1 线路色圆点，按下即换车，再拆一次，播「这是 X 号线」。

## 热点过滤

`scenes.json` 加可选字段 `set_hotspots`：本场景绑定的 set 热点 id 列表。不写时绑定整套。`ContentDB.hotspots_for` 按它过滤。站台列出原有 6 个，拆解场景列出 11 个部件。拆解场景不绑司机，点到车头侧窗里的司机算车头。

## 改动

| 文件 | 改动 |
|---|---|
| `systems/train/train_builder.gd` | 窗户归到 `Car<n>/Windows`，转向架归到 `Car<n>/Bogies`；新建 `Car1/Cab`（驾驶台，合拢时藏在车头壳里，拆开时升到车头上方）、`Car1/AirCon`（含吹风片 `Wind`）、`Car1/Coupler`；腰带加 `Stripe/Glow`；车窗加反光条。`add_animations` 加 `aircon_blow`、`coupler_push`、`bogie_shake`、`belt_flash`、`window_shine`、`cab_light`。 |
| `autoload/ContentDB.gd` | `hotspots_for` 按 `set_hotspots` 过滤。 |
| `scenes/train_explode/train_explode.gd` | 重写：单节车、拆开动画、浮动、换车、热点接入、涟漪。 |
| `scenes/train_explode/line_buttons.gd` | 新增 `LineButtons`：线路色圆点一排，按下吞掉事件并发 `pressed(index)`。 |
| `content/*.json` | 新增 6 个 set 热点（驾驶室、车窗、转向架、车钩、空调、腰带），`scenes.json` 登记 `vehicle_id`、`set_hotspots`、`miss_sfx`、`sfx`。 |
| `scripts-ts/src/*` | `Scene.set_hotspots`，校验 id 存在且是 set 行；新音效配方。 |
| `tests/unit/test_train_explode.gd` | 新增：热点数、中心命中、点击区 ≥110 像素、离边缘 ≥80 像素、避开回首页按钮、换车按钮、换车后命中。 |

## 写入者

拆开和浮动由场景每帧写部件的 `position`。部件自己的动画只改子节点（受电弓臂、车钩头、吹风片），不改部件的 `position`。

## 测试入口

`load_vehicle(i)` 换车并重新拆开；`skip_explode()` 直接拆完并停住浮动；`advance(delta)` 推进。

## 驾驶室为什么单独做驾驶台

拾取规则让车头的子节点优先。车头的挡风玻璃覆盖车头中心往相机方向的射线，挂在玻璃上会让车头中心点不中车头。所以驾驶室做成 `Car1/Cab` 驾驶台（台面、屏幕、座椅），和车头同级，拆开时升到车头上方。
