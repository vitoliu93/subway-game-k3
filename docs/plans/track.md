# 轨道系统（track）

轨道是一条 Path3D 曲线。列车每节车厢跟着自己的 PathFollow3D 走，车头进度为 `s`，第 i 节在 `s - i * 间距`。驾驶只改速度，速度积分成进度，列车不会脱轨。转向架各自跟随只在沙盒里用（`BogieFollower`），其他场景仍用整节车厢跟随。

## 文件

| 文件 | 职责 |
|---|---|
| `systems/track/track_path.gd` | `TrackPath`（Path3D）。点列连成平滑曲线（Catmull-Rom 转贝塞尔手柄），直线和闭合环都支持（环用 `Curve3D.closed`）。沿曲线挤出两根钢轨（一个 ArrayMesh），轨枕用 MultiMesh。提供 `length()`、`wrap(s)`、`position_at(s)`、`forward_at(s)`。 |
| `systems/track/poly_path.gd` | `PolyPath`。折线路径，按弧长取位置和前向，s 夹在两端。不建节点。 |
| `systems/track/bogie_follower.gd` | `BogieFollower`。转向架跟随：每节车前后两个转向架点各自沿路径取位置，车体取中点、朝向取两点连线。沙盒用它，路径由块链动态拼接，见 `docs/plans/sandbox.md`。 |
| `systems/track/train_follower.gd` | `TrainFollower`（Node）。给每节车厢建一个 PathFollow3D，挂在 TrackPath 下；每步把 PathFollow3D 的变换抄给车厢节点。`s` 驱动位置，`speed` 积分成 `s`。提供 `stop_at(目标 s)` 缓动停车、`accelerate_to(速度, 加速度)` 起步。车轮按走过的距离转。 |

## 关键取舍

- **车厢节点不搬家。** PathFollow3D 只能做 Path3D 的直接子节点。车厢如果改挂到 PathFollow3D 下，`Train/CarN/...` 路径全断，热点表、动画、检查脚本都认这个路径。所以车厢留在 `Train` 下，跟随器每步把 PathFollow3D 的全局变换（补 90°：PathFollow3D 前向是 -Z，车厢前向是 +X）写给车厢。
- **直线夹紧夹的是 `s`**，范围是 `[(节数-1) × 间距, 长度]`，整列车始终在轨道上。环线 `s` 取模。
- **停车用二次缓出**：`s(t) = s0 + d·(1-(1-u)²)`。时长按当前速度取 `T = 2d/v`，刹车起点速度连续。环线上目标跨过取模点时，用未取模的距离插值。
- **车轮转角按增量加**：每步 `rotation.z -= ds / 半径`。停着时不写，点按动画可以照常转车轮。
- 跟随器自带 `_process` 积分；场景要自己控制节奏时 `set_process(false)`，改调 `step(delta)`。

## 测试（GUT）

- 直线长度、按进度取位置和朝向。
- 第 i 节进度 = `s - i × 间距`，车厢节点真的到了曲线上那一点，车头朝前。
- 环线取模；直线夹紧到两端。
- 停车辅助最终停在目标点，误差 < 0.05；直线和环线（跨取模点）都测。
- 速度积分成进度，车轮跟着转。
