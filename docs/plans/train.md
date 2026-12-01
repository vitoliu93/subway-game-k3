# 列车生成器参数化与车型数据（train）

## 数据

- `vehicles.json` 每行加 `head_style`（`round`、`flat`、`wedge`、`trapezoid`、`apm`）、`head_color`（`line` 车头涂线路色，`white` 车头白色）、`doors_per_side`、`driverless`。
- 补齐 19 条线路的代表车型。V1 10 辆，其余 9 辆标 `v2`。
- `hotspot_set`：A、C 型车共用 `metro`，APM `apm_type`。
- 热点行用 `scene` 或 `set`，二选一。`set` 必须被某个车型的 `hotspot_set` 引用。
- `ContentDB.hotspots_for(scene_id, hotspot_set)` 返回本场景热点加该套热点。

## 代码

- `TrainBuilder.layout(vehicle)` 是纯函数，返回车长、门偏移、门板宽、开门滑动距离。`build`、`add_animations`、platform 屏蔽门和测试都用它。
- 门沿车长均分，窗放在相邻两门之间。门板宽随门间距缩放。
- 车头按 `head_style` 搭不同的鼻子，节点仍是 `Car1/Head`，`Head/Headlight` 不变。
- 有司机的车在车头侧窗里有一个司机头像（`Head/Driver`），无人驾驶车没有。
- `car_type` 为 `APM` 时车厢短、胶轮、没有受电弓，`add_animations` 跳过 `panto_up`。
- `TrainBuilder.build_single_car` 只搭车头车，给图鉴展台用。
- 车头前脸两盏车灯之间写线路号（线路号数字允许出现）。浅色线路用深色字。
- 门板上贴一段线路色腰带，腰带连贯穿过车门。门板后是深色门洞（`Door<n>/Opening`），开门时露出来。白车头两侧贴一段腰带（`Head/Belt`），接上车厢腰带。
- `Geo.cylinder` 加段数参数，`rings` 为 0，压低三角面。

## 工具

- `check_hotspots.gd`：带 `vehicle_id` 的场景按 `hotspots_for` 检查；`set` 行不再报 unknown scene。
- `tmp/fleet/fleet.gd`：把 V1 10 辆车头车排成 2×5 渲染到 `tmp/screenshots/fleet.png`。

## 测试

- 每辆车都能建出来；每节门数等于 `doors_per_side`；三角面少于 3000，且大于 500 防空过。
- `hotspots_for` 合并本场景热点和该套热点，不混入别的套。
- platform 原有测试继续通过。
