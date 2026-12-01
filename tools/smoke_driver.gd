extends Node
## 整机冒烟的执行体，由 tools/smoke.gd 在自动加载就绪后加进根节点，切场景时不被释放。
## 坐标说明见 tools/smoke.gd。

signal finished(failures: PackedStringArray)

const SMOKE_SAVE := "user://smoke_save.cfg"
const SMOKE_TOUCH_LOG := "user://smoke_touch_log.csv"
const SMOKE_PLAY_LOG := "user://smoke_play_log.csv"
const SHOT_DIR := "res://tmp/screenshots/smoke"
const NAV_TIMEOUT_S := 5.0
const SETTLE_S := 0.6
const PERF_FRAMES := 5
const DRAG_STEPS := 12
## 同一场景两次点按之间至少隔开 TapRouter 的 150 毫秒去抖。
const TAP_GAP_S := 0.2
const PARENT_HOLD_S := 3.3
const ENTRY_COUNT := 10
const RIDE_TIME_SCALE := 4.0
const RIDE_STEP_S := 20.0

var failures: PackedStringArray = []
var _perf: Array[Dictionary] = []
var _nav_ms := -1


func run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SMOKE_SAVE))
	SaveStore.use_path(SMOKE_SAVE)
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "")
	TouchLog.default_log_path = SMOKE_TOUCH_LOG
	TouchLog.clear(SMOKE_TOUCH_LOG)
	PlayLog.path = SMOKE_PLAY_LOG
	PlayLog.clear(SMOKE_PLAY_LOG)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	Nav.navigated.connect(func(_id: String) -> void: _nav_ms = Time.get_ticks_msec())

	_nav_ms = Time.get_ticks_msec()
	get_tree().change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	if await _wait_scene("hub"):
		await _measure("hub")
		await _shoot("hub")
		var entries := ContentDB.hub_entries("")
		_check(entries.size() == ENTRY_COUNT, "hub shows %d entries with content range all (got %d)" % [ENTRY_COUNT, entries.size()])
		await _wait(0.3)
		for entry: Dictionary in entries:
			var id := str(entry["id"])
			if not await _enter_from_hub(id):
				continue
			await _play(id)
			await _measure(id)
			await _shoot(id)
			await _go_home(id)
		await _parent_gesture()
	_print_table()
	finished.emit(failures)


# ---------- 导航 ----------

func _enter_from_hub(id: String) -> bool:
	var hub: Variant = get_tree().current_scene
	var router: TapRouter = hub.router()
	var hotspot := router.hotspot(id)
	if not _check(hotspot != null, "hub entry %s bound" % id):
		return false
	await _tap(_project(hotspot.center()))
	return await _wait_scene(id)


func _go_home(id: String) -> void:
	var button := get_tree().current_scene.get_node_or_null("HomeButton") as HomeButton
	if not _check(button != null, "%s has HomeButton" % id):
		return
	await _tap(button.center())
	if await _wait_scene("hub"):
		await _wait(0.3)


## 等到当前场景是 id。从 Nav.navigated 发出起算加载耗时（不含首页等入口语音的时间）。
func _wait_scene(id: String) -> bool:
	var path := Nav.scene_path(id)
	var deadline := Time.get_ticks_msec() + int(NAV_TIMEOUT_S * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if get_tree().current_scene != null and get_tree().current_scene.scene_file_path == path:
			var load_ms := Time.get_ticks_msec() - _nav_ms
			_perf.append({"id": id, "load_ms": load_ms})
			_check(true, "Nav -> %s" % id)
			await get_tree().process_frame
			return true
		await get_tree().process_frame
	return _check(false, "Nav switched to %s (current %s)" % [id, get_tree().current_scene.scene_file_path if get_tree().current_scene != null else "none"])


# ---------- 各场景交互 ----------

func _play(id: String) -> void:
	match id:
		"platform":
			await _play_platform()
		"train_explode":
			await _play_train_explode()
		"museum":
			await _play_museum()
		"drive":
			await _play_drive()
		"count":
			await _play_count()
		"match":
			await _play_match()
		"puzzle":
			await _play_puzzle()
		"sandbox":
			await _play_sandbox()
		"linemap":
			await _play_linemap()
		"wash":
			await _play_wash()
		_:
			_fail("no smoke interaction for %s" % id)


func _play_platform() -> void:
	var scene: Variant = get_tree().current_scene
	var router: TapRouter = scene.router()
	var camera := get_tree().root.get_camera_3d()
	var target := ""
	for id: String in router.bound_ids():
		if not router.row(id).has("scene"):
			continue
		var p := camera.unproject_position(router.hotspot(id).center())
		var picked := router.pick(p)
		if picked != null and picked.hotspot_id == id:
			target = id
			break
	if not _check(target != "", "platform has a reachable fixed hotspot"):
		return
	var got: Array[String] = []
	router.hotspot_tapped.connect(func(id: String, _layer: int) -> void: got.append(id))
	await _tap(camera.unproject_position(router.hotspot(target).center()))
	_check(got == [target], "platform tap -> hotspot_tapped(%s) (got %s)" % [target, got])
	scene.skip_to_dwell()
	await _physics(2)
	got.clear()
	await _tap(camera.unproject_position(router.hotspot("door").center()))
	_check(got == ["door"], "platform train door at stop -> door (got %s)" % [got])
	await _play_ride(scene)


## 坐地铁小任务：按小人按钮，每步等提示出来再点提示的东西，走到庆祝、回到探索。
## 流程要走半分钟，期间时间放快 RIDE_TIME_SCALE 倍；点按之间按真实时间隔开去抖。
func _play_ride(scene: Variant) -> void:
	var modes: QuizModes = scene.modes()
	var router: TapRouter = scene.router()
	var index := -1
	for i: int in modes.tasks.size():
		if modes.tasks[i].task_id == "ride":
			index = i
	if not _check(index >= 0, "platform has a ride task"):
		return
	var runner := modes.tasks[index]
	Engine.time_scale = RIDE_TIME_SCALE
	await _tap(modes.task_buttons[index].center())
	await _real_wait(TAP_GAP_S)
	var ok := _check(modes.active_task() == runner, "platform ride button -> ride task")
	for step: int in runner.steps.size():
		if not ok:
			break
		ok = _check(await _real_until(func() -> bool: return runner.step == step and runner.state == TaskRunner.State.PROMPT, RIDE_STEP_S), "ride step %d prompted" % step)
		if ok:
			await _tap(router.aim(runner.target_id()))
			await _real_wait(TAP_GAP_S)
	if ok:
		ok = _check(await _real_until(func() -> bool: return runner.state == TaskRunner.State.IDLE, RIDE_STEP_S), "ride finished")
	if ok:
		var stream := VoiceQueue.current_stream()
		_check(stream != null and stream.resource_path.ends_with(ContentDB.voice("ride_done")), "ride says ride_done")
		_check(modes.mode == QuizModes.Mode.EXPLORE, "ride back to explore")
	Engine.time_scale = 1.0


func _real_wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _real_until(check: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not check.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


func _play_train_explode() -> void:
	var scene: Variant = get_tree().current_scene
	var buttons: LineButtons = scene.buttons()
	var pick := 3
	await _tap(buttons.center(pick))
	_check(int(scene.vehicle_index()) == pick, "train_explode line dot %d -> vehicle %d (got %d)" % [pick, pick, scene.vehicle_index()])
	await _wait(1.6)
	scene.bobbing = false
	await _wait(TAP_GAP_S)
	var router: TapRouter = scene.router()
	var got: Array[String] = []
	router.hotspot_tapped.connect(func(id: String, _layer: int) -> void: got.append(id))
	var doors := HotspotBinder.match_nodes(get_tree().current_scene, "Train/Car1/Door*")
	if not _check(doors.size() > 1, "train_explode has %d doors" % doors.size()):
		return
	for door: Node3D in doors:
		await _tap(_project(door.global_position))
	var want: Array[String] = []
	for door: Node3D in doors:
		want.append("door")
	_check(got == want, "train_explode every door center -> door (got %s)" % [got])


func _play_museum() -> void:
	var scene: Variant = get_tree().current_scene
	_check(int(scene.page()) == 0, "museum starts on page 0")
	await _swipe(Vector2(1000.0, 400.0), Vector2(560.0, 400.0))
	await _wait(0.6)
	_check(int(scene.page()) == 1, "museum swipe left -> page 1 (got %d)" % scene.page())


func _play_drive() -> void:
	var scene: Variant = get_tree().current_scene
	var throttle: Throttle = scene.throttle()
	var follower: TrainFollower = scene.follower()
	var from := throttle.handle_center(0.0)
	var to := throttle.handle_center(1.0)
	_touch(0, from, true)
	await _physics(2)
	for i: int in DRAG_STEPS:
		_drag(0, from.lerp(to, float(i + 1) / DRAG_STEPS), (to - from) / DRAG_STEPS)
		await get_tree().process_frame
	_check(throttle.is_held(), "drive throttle held")
	_check(throttle.notch > 0.9, "drive throttle pushed up (notch %.2f)" % throttle.notch)
	await _wait(1.0)
	_check(follower.speed > 0.0, "drive speed > 0 after push (got %.2f)" % follower.speed)
	_touch(0, to, false)
	await _physics(2)
	_check(not throttle.is_held() and is_zero_approx(throttle.notch), "drive throttle released to 0")


func _play_count() -> void:
	var scene: Variant = get_tree().current_scene
	scene.skip_to_boarding()
	await _wait(0.3)
	var queue: Array = scene.queue()
	if not _check(not queue.is_empty(), "count has a queue"):
		return
	var passenger := queue[0] as Node3D
	var id := str(passenger.get_meta("id"))
	var router: TapRouter = scene.router()
	var before := int(scene.boarded)
	var from := _project(router.hotspot(id).center())
	var to: Vector2 = scene.door_screen()
	_touch(0, from, true)
	await _physics(2)
	var held := false
	for i: int in DRAG_STEPS:
		_drag(0, from.lerp(to, float(i + 1) / DRAG_STEPS), (to - from) / DRAG_STEPS)
		await get_tree().process_frame
		held = held or bool(scene.is_holding())
	_touch(0, to, false)
	await _physics(2)
	_check(held, "count passenger held while dragging")
	_check(int(scene.boarded) == before + 1, "count boarded %d -> %d" % [before, scene.boarded])
	_check(scene.passenger(id) == null, "count passenger %s left the queue" % id)
	await _wait(0.8)


## 洗车：等车停好，手指按在第一块泥点上，横着拖过整辆车，至少擦掉一块，松手后海绵消失。
func _play_wash() -> void:
	var scene: Variant = get_tree().current_scene
	var washing: int = scene.Phase.WASHING
	var t := 0.0
	while scene.phase != washing and t < 8.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	if not _check(scene.phase == washing, "wash car stopped to be washed"):
		return
	var before := int(scene.spots_left())
	var from: Vector2 = scene.spot_screen(0)
	var rect: Rect2 = scene.car_rect()
	var to := Vector2(rect.end.x - 20.0, from.y)
	_touch(0, from, true)
	await _physics(2)
	var sponge := bool(scene.fx().sponge_visible)
	for i: int in DRAG_STEPS:
		_drag(0, from.lerp(to, float(i + 1) / DRAG_STEPS), (to - from) / DRAG_STEPS)
		await get_tree().process_frame
	_touch(0, to, false)
	await _physics(2)
	_check(sponge, "wash sponge under the finger")
	_check(int(scene.spots_left()) < before, "wash mud spots %d -> %d" % [before, scene.spots_left()])
	_check(not bool(scene.fx().sponge_visible), "wash sponge gone after release")
	await _wait(0.5)


func _play_match() -> void:
	var scene: Variant = get_tree().current_scene
	await _wait(0.8)
	var train: Variant = scene.train_piece(0)
	var sign: Variant = scene.sign_piece(0)
	var from: Vector2 = (scene.train_hit_rect(train) as Rect2).get_center()
	var to: Vector2 = scene.sign_center(sign)
	await _swipe(from, to)
	_check(bool(train.matched) and int(scene.matched_count) == 1, "match train 0 -> sign 0 matched (count %d)" % scene.matched_count)
	await _wait(0.6)


func _play_puzzle() -> void:
	var scene: Variant = get_tree().current_scene
	await _wait(0.5)
	var tray: Array = scene.tray_blocks()
	if not _check(not tray.is_empty(), "puzzle tray has blocks"):
		return
	var block: Variant = tray[0]
	var slot := -1
	for i: int in scene.empty_slots():
		if str(scene.slots[i].placement["piece"]["id"]) == str(block.piece["id"]):
			slot = i
			break
	if not _check(slot >= 0, "puzzle has an empty slot for the tray block"):
		return
	var from: Vector2 = scene.block_center(block)
	var to: Vector2 = scene.slot_center(scene.slots[slot])
	await _swipe(from, to)
	_check(int(block.slot) == slot, "puzzle block -> slot %d (got %d)" % [slot, block.slot])
	await _wait(0.6)


func _play_sandbox() -> void:
	var scene: Variant = get_tree().current_scene
	await _wait(0.5)
	var tray: Array = scene.tray
	if not _check(not tray.is_empty(), "sandbox tray not empty"):
		return
	var piece: Dictionary = tray[0].piece
	var board: SandboxBoard = scene.board
	var anchors := board.free_anchors(piece, 0)
	if not _check(not anchors.is_empty(), "sandbox board has room for %s" % piece["id"]):
		return
	var before := board.blocks.size()
	var at := anchors[anchors.size() / 2]
	var from: Vector2 = scene.tray_center(str(piece["id"]))
	var world: Vector3 = scene.grid_to_world(TrackKit.center(TrackKit.placement(piece, at, 0)), BlockBuilder.PLATE_HEIGHT)
	var to: Vector2 = scene.screen(world)
	await _swipe(from, to)
	_check(board.blocks.size() == before + 1, "sandbox tray %s -> board (blocks %d -> %d)" % [piece["id"], before, board.blocks.size()])
	await _wait(0.6)


func _play_linemap() -> void:
	var scene: Variant = get_tree().current_scene
	var button: ModeButton = scene.build_button
	await _tap(button.center())
	_check(int(scene.mode) == 1, "linemap build button -> build mode (mode %d)" % scene.mode)
	await _wait(0.3)
	var builder: LineBuilder = scene.builder
	var map: LineMap = scene.board_map
	var from := ""
	var to := ""
	for a: String in builder.stations:
		if not builder.can_start(a):
			continue
		for b: String in builder.stations:
			if b != a and builder.can_connect(a, b):
				from = a
				to = b
				break
		if from != "":
			break
	if not _check(from != "", "linemap has two stations to connect"):
		return
	await _swipe(map.at(from), map.at(to))
	var line := builder.current()
	_check(line.has(from) and line.has(to), "linemap drag %s -> %s connected (line %s)" % [from, to, line])
	await _wait(0.6)


## 两根手指同时按在左上角手势区，按住 3 秒多，应进入家长区。
func _parent_gesture() -> void:
	var a := Vector2(60.0, 70.0)
	var b := Vector2(150.0, 140.0)
	_nav_ms = Time.get_ticks_msec()
	_touch(0, a, true)
	_touch(1, b, true)
	await _wait(PARENT_HOLD_S)
	_touch(0, a, false)
	_touch(1, b, false)
	if not await _wait_scene("parent"):
		return
	await _measure("parent")
	await _shoot("parent")
	await _go_home("parent")


# ---------- 输入 ----------

## 画面坐标（1440×1080）换成窗口坐标。
func to_window(design: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * design


func _touch(finger: int, design: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = finger
	ev.position = to_window(design)
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _drag(finger: int, design: Vector2, step: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = finger
	ev.position = to_window(design)
	ev.relative = get_tree().root.get_final_transform().basis_xform(step)
	Input.parse_input_event(ev)


## 按下即松开，等 TapRouter 在物理帧里解析，再隔开去抖时间。
func _tap(design: Vector2) -> void:
	_touch(0, design, true)
	await _physics(2)
	_touch(0, design, false)
	await _physics(1)
	await _wait(TAP_GAP_S)


## 按下 → 分 DRAG_STEPS 步拖到 to → 在 to 松手。
func _swipe(from: Vector2, to: Vector2) -> void:
	_touch(0, from, true)
	await _physics(2)
	for i: int in DRAG_STEPS:
		_drag(0, from.lerp(to, float(i + 1) / DRAG_STEPS), (to - from) / DRAG_STEPS)
		await get_tree().process_frame
	_touch(0, to, false)
	await _physics(2)
	await _wait(TAP_GAP_S)


func _project(world: Vector3) -> Vector2:
	return get_tree().root.get_camera_3d().unproject_position(world)


# ---------- 等待、测量、截图 ----------

func _physics(frames: int) -> void:
	for i: int in frames:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _measure(id: String) -> void:
	await _wait(SETTLE_S)
	var start := Time.get_ticks_usec()
	var calls := 0
	var prims := 0
	for i: int in PERF_FRAMES:
		await get_tree().process_frame
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var row := _perf[-1] if not _perf.is_empty() and _perf[-1]["id"] == id else {"id": id, "load_ms": -1}
	row["frame_ms"] = float(Time.get_ticks_usec() - start) / 1000.0 / PERF_FRAMES
	row["draw_calls"] = calls / PERF_FRAMES
	row["primitives"] = prims / PERF_FRAMES


func _shoot(id: String) -> void:
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(SHOT_DIR).path_join(id + ".png")
	var err := get_tree().root.get_texture().get_image().save_png(path)
	_check(err == OK, "screenshot %s saved" % id)


func _print_table() -> void:
	print("")
	print("scene          load_ms  frame_ms  draw_calls  primitives")
	for row: Dictionary in _perf:
		if not row.has("frame_ms"):
			continue
		print("%-14s %7d  %8.2f  %10d  %10d" % [row["id"], row["load_ms"], row["frame_ms"], row["draw_calls"], row["primitives"]])
	print("window %s, viewport %s, vsync caps frame time" % [get_tree().root.size, get_tree().root.get_visible_rect().size])


# ---------- 断言 ----------

func _check(ok: bool, what: String) -> bool:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		failures.append(what)
	return ok


func _fail(what: String) -> void:
	_check(false, what)
