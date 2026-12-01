# 热点系统实现计划

热点系统让场景里的部件可以点：按下即响应，连点同一处进入下一层，换一处从第一层开始。场景只摆模型，点了之后发生什么全部由 `content/hotspots.json` 决定。

## 文件

| 文件 | 职责 |
|---|---|
| `systems/hotspot/hotspot.gd` | `Hotspot`（`Area3D`）。挂在部件节点下，只带一个热点 id。按部件网格的包围盒生成碰撞盒，每边外扩 `HIT_MARGIN`；太小的部件补到 `MIN_HIT_SIZE`。自带高亮和弹性缩放。 |
| `systems/hotspot/hotspot_binder.gd` | 场景加载后，按 `scene` 字段取出本场景的热点，按 `node` 路径找到部件，挂上 `Hotspot`。路径找不到就报错，不静默跳过。同时预加载本场景的全部音效和语音。 |
| `systems/hotspot/tap_router.gd` | `TapRouter`。收按下事件，不等抬手。在下一个物理帧做射线拾取，只检测热点区域。150 毫秒去抖。命中发 `hotspot_tapped(id, layer)`，没命中发 `missed(screen_pos)`。 |
| `systems/hotspot/hotspot_cursor.gd` | 层级轮换的纯逻辑：连点同一热点，层数加一；到最后一层后回到第一层；换热点归零。 |
| `systems/hotspot/layer_player.gd` | 播放一层内容：`voice` 交给 `VoiceQueue`，会打断旧语音；`sfx` 交给 `SfxPool`，不被打断；`anim` 在场景里找 `AnimationPlayer` 播放。 |

## 顺带改动

- **新增 `content/scenes.json`**：每个场景一条，字段 `id`、`miss_sfx`（点空白处随机播一个）。`ContentDB`、Zod 校验和测试同步加这张表。
- **`VoiceQueue` 改造**：加语音缓存和 `play_stream()`。测试可以直接塞入代码生成的音频，不依赖文件。
- **`tools/check.sh` 加热点节点路径校验**：生成场景后，检查每个热点的 `node` 路径都存在。初始化时留下的这个缺口，在这一步补上。

## 关键取舍

- **射线放到物理帧里做**：Godot 要求物理查询在物理帧内进行。最多多等 16 毫秒，仍在 100 毫秒的预算内。
- **去抖是全局的**：150 毫秒内的第二次按下一律丢弃，防止孩子手掌一拍触发多个热点。
- **热区外扩先用固定值 0.3 米**：后面接上触点日志，再按真实点击数据校准。
- **不做**：触点日志、找一找、小任务、真实热点内容。这些各是后续一步。

## 测试（GUT）

- 层级轮换：同一热点 0→1→2→0；换热点归零。
- 绑定：用代码搭一个带 `Train/Car1/Pantograph` 的测试场景，绑定示例热点后，`Hotspot` 和碰撞盒都存在；路径写错时报错。
- 模拟触摸：用 `Input.parse_input_event()` 在受电弓的屏幕投影位置注入按下事件，断言收到 `hotspot_tapped("pantograph", 0)`；点空白处收到 `missed`。
- 去抖：100 毫秒内连按两次只触发一次；200 毫秒后的第二次进入第 1 层。时钟可注入，测试不真等。
- 语音打断：先播 A 再播 B，正在播的是 B。

## 规模与验收

约 450 行，其中测试约 150 行。完成标准：`tools/check.sh` 通过，新测试全部通过，节点路径校验能拦住写错的路径。
