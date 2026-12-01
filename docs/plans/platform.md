# 点读站台完整版（platform）

列车从画面右侧外进站，减速停稳，车门和屏蔽门一起开。停一段时间后关门出站，下一班换一条 V1 线路的车，站牌的线路号和颜色跟着换。站台热点 14 个（无人驾驶车 13 个），每个 3 层：名字、音效加动画、一句话知识。

## 方向

车头朝屏幕左才能从右侧进站。车往 -X 开时，车门在车的左侧（+Z）才朝向站台和相机，所以 `TrainBuilder.build` 加 `door_side` 参数（默认 +1，站台传 -1）。相机 yaw 改成 -34°，画面是原来的镜像，文字照常可读。不在车两侧都建门，三角面会超预算。

## 改动

| 文件 | 改动 |
|---|---|
| `systems/train/train_builder.gd` | `build` 加 `door_side`；`set_doors_open(train, layout, 0..1)`；`add_animations` 加 `skip` 参数、返回 AnimationPlayer 列表；有司机时加 `driver_wave`。 |
| `systems/hotspot/tap_router.gd` | `rebind(rows)`：换车后按当前节点树重绑，节点换了的重挂，节点不在的跳过（无人驾驶车没有司机）。`nearest()` 跳过已释放的热点。 |
| `systems/hotspot/tap_ripple.gd` | 新增。点空白处在触点冒一圈涟漪。 |
| `autoload/ContentDB.gd` | `vehicles_in_release`、`scene_sfx(scene_id, key)`。 |
| `scenes/platform/platform.gd` | 重写：TrackPath + TrainFollower；进站、停站、出站、换车的阶段机；屏蔽门每班按车门重建；站牌换色；新建自动扶梯、站务员；安全线做成热点。 |
| `content/*.json` | `hotspot_set` 合并成 `metro`；热点补到 14 个、每个 3 层；`scenes.json` 加 `sfx`（进站叮咚、运行声、刹车声、开关门提示音）；`voice_lines.json` 加每条 V1 线路的进站播报和站牌台词。 |
| `scripts-ts/src/*` | `Scene.sfx` 字段；校验 V1 线路台词齐全；`gen_audio.ts` 收集 `Scene.sfx`，加新音效配方。 |

## 关键取舍

- **一个属性只有一个写入者。** 车门和屏蔽门的开度由场景每帧统一写：`max(停站开度, 点按开度)`。点按动画 `doors_open`、`psd_open` 只改场景上的 `train_door_tap`、`psd_tap`。停站时门已经开着，点门不会把门关上。
- **换车时先 `remove_child` 再 `queue_free`**，新节点才能用回 `Train`、`ScreenDoors` 这些名字。车的动画每班重建。
- **站牌不重建，只换色和字。** 站牌热点和动画一直有效。字色按线路色亮度选。
- **站牌第二层的线路台词由场景按当前线路播**（`sign_<line_id>`），JSON 里这一层只放音效和动画。
- **进站播报（`arrive_<line_id>`）只在没有语音在播时播**，不打断孩子刚点出来的语音。
- **孩子点过车上的部件，停站至少再延长 4 秒**，车不会在点的时候开走。
- 场景给测试和截图留入口：`advance(delta)` 推进时间，`skip_to_dwell()` 直接停站开门并保持，`load_vehicle(i)` 换车。

## 取景

相机 yaw -45°、pitch -40°、size 12.7。停站时画面只露车头车和第二节车厢，站台元素挤在第二节车厢前面，第三节和后面的屏蔽门伸出画面。摆位由 `tmp/platform/search.gd` 随机搜索得出：每个热点中心命中自己，占自己区域的三成以上，点击区最小边最大。人和信号灯放大，车门、车灯、司机用 `hit_min_size` 放大点击区。

## 测试

- 进站停稳后车头车位置误差 < 0.05；停站开门时车门和屏蔽门都开。
- 每辆 V1 车停站时：每个热点中心点下去命中它自己；所有热点的碰撞盒投影离屏幕边缘 ≥ 80 像素，中心不落在回首页按钮里；点击区投影宽高 ≥ 110 像素（司机 ≥ 100）。
- 换车后热点仍能命中；无人驾驶车没有司机热点。
- 台词 ≤ 10 字由内容校验保证。
