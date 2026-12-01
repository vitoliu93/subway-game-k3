extends Node
## 模拟孩子的执行体，由 tools/sim_child.gd 在自动加载就绪后加进根节点。设计见 docs/plans/simchild.md。

signal finished(problems: PackedStringArray)

const SIM_SAVE := "user://sim_save.cfg"
const SIM_TOUCH_LOG := "user://sim_touch_log.csv"
const SIM_PLAY_LOG := "user://sim_play_log.csv"
const RESULT_PATH := "res://tmp/sim/sim_result.json"
const PERSONAS: PackedStringArray = ["random", "offset", "drive", "wrong", "scrub", "ride"]
const SEED := 20261201
const DT := 1.0 / 60.0
const NAV_TIMEOUT_MS := 5000
const RANDOM_TAPS := 200
const DRAG_SHARE := 0.25
const SECOND_FINGER_SHARE := 0.1
## 有模式按钮的场景，乱点里这么多次瞄准一个随机的模式按钮。
const MODE_SHARE := 0.1
const RIDE_STEP_SECONDS := 60.0
const HANG_MS := 1000
const OFFSET_SAMPLES := 200
const OFFSET_SIGMAS: Array[int] = [30, 50]
const LOW_HIT := 0.7
const DRIVE_SECONDS := 180.0
const DRIVE_MODES: PackedStringArray = ["full", "pulse", "release_on_announce", "brake_on_announce"]
const COUNT_WRONG_TIMES := 5
## 来回抹：在车的投影框里按「之」字形一行行横扫，行距是刷子半径，最多扫这么多遍。
const SCRUB_PASSES := 4
const SCRUB_STEP_PX := 40.0
const QUIZ_QUESTIONS := 3
const QUIZ_WRONG_TAPS := 3

## tools/sim_child.gd 的错误钩子，设置 where 标出错误发生时在跑什么。
var catcher: Object
var result := {"errors": [], "random": {}, "offset": {}, "drive": {}, "wrong": {}, "scrub": {}, "ride": {}}
var problems: PackedStringArray = []
var rng := RandomNumberGenerator.new()
var _now := 10000000
var _opened: Node


func run(args: PackedStringArray) -> void:
	var personas := args if not args.is_empty() else PERSONAS
	rng.seed = SEED
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SIM_SAVE))
	SaveStore.use_path(SIM_SAVE)
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "")
	TouchLog.default_log_path = SIM_TOUCH_LOG
	TouchLog.clear(SIM_TOUCH_LOG)
	PlayLog.path = SIM_PLAY_LOG
	PlayLog.clear(SIM_PLAY_LOG)
	if personas.has("random"):
		await _random()
	if get_tree().current_scene != null:
		get_tree().unload_current_scene()
		await get_tree().process_frame
	if personas.has("offset"):
		await _offset()
	if personas.has("drive"):
		await _drive()
	if personas.has("wrong"):
		await _wrong()
	if personas.has("scrub"):
		await _scrub()
	if personas.has("ride"):
		await _ride()
	await _close()
	_where("")
	for e: Dictionary in catcher.get("lines"):
		if e["type"] == "warning":
			continue
		result["errors"].append(e)
		problems.append("%s error at %s: %s" % [e["type"], e["where"], e["line"]])
	_save()
	_summary()
	SaveStore.use_path(SaveStore.SAVE_PATH)
	finished.emit(problems)


# ---------- 乱点 ----------

func _random() -> void:
	get_tree().change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await _until_scene("hub")
	for entry: Dictionary in ContentDB.hub_entries(""):
		var id := str(entry["id"])
		_where("random/" + id)
		var stats := {"taps": 0, "drags": 0, "second_finger": 0, "home_hits": 0, "parent_opened": false, "stuck": false, "left_to": []}
		result["random"][id] = stats
		if not await _go(id):
			stats["stuck"] = true
			problems.append("random/%s: could not enter" % id)
			continue
		var last := Time.get_ticks_msec()
		for i: int in RANDOM_TAPS:
			var current := _current_id()
			if current != id:
				if current == "hub":
					stats["home_hits"] += 1
				elif current == "parent":
					stats["parent_opened"] = true
					problems.append("random/%s: child got into the parent area" % id)
				else:
					stats["left_to"].append(current)
				if not await _go(id):
					stats["stuck"] = true
					problems.append("random/%s: could not come back from %s" % [id, current])
					break
				last = Time.get_ticks_msec()
			await _random_action(stats)
			var now := Time.get_ticks_msec()
			if now - last > HANG_MS:
				stats["stuck"] = true
				problems.append("random/%s: one action took %d ms" % [id, now - last])
			last = now
		if get_tree().current_scene == null:
			stats["stuck"] = true
			problems.append("random/%s: no scene after random taps" % id)
		var mode_taps: Dictionary = stats.get("mode_taps", {})
		for button: String in mode_taps:
			if int(mode_taps[button]) == 0:
				problems.append("random/%s: never pressed %s" % [id, button])


func _random_action(stats: Dictionary) -> void:
	var view := get_viewport().get_visible_rect().size
	var p := Vector2(rng.randf_range(0.0, view.x), rng.randf_range(0.0, view.y))
	stats["taps"] += 1
	var buttons := _mode_buttons()
	if not buttons.is_empty():
		var mode_taps: Dictionary = stats.get_or_add("mode_taps", {})
		for b: ModeButton in buttons:
			mode_taps.get_or_add(str(b.name), 0)
		if rng.randf() < MODE_SHARE:
			var b := buttons[rng.randi_range(0, buttons.size() - 1)]
			p = b.center() + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, ModeButton.HIT_RADIUS * 0.8)
			mode_taps[str(b.name)] += 1
	if rng.randf() < DRAG_SHARE:
		stats["drags"] += 1
		var move := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(20.0, 80.0)
		_touch(0, p, true)
		await _physics(1)
		for k: int in 4:
			_drag(0, p + move * float(k + 1) / 4.0, move / 4.0)
			await get_tree().process_frame
		_touch(0, p + move, false)
	else:
		var second := rng.randf() < SECOND_FINGER_SHARE
		var q := Vector2(rng.randf_range(0.0, view.x), rng.randf_range(0.0, view.y))
		_touch(0, p, true)
		if second:
			stats["second_finger"] += 1
			_touch(1, q, true)
		await _physics(1)
		_touch(0, p, false)
		if second:
			_touch(1, q, false)
	await _physics(rng.randi_range(2, 6))


func _mode_buttons() -> Array[ModeButton]:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("modes"):
		return []
	var modes: QuizModes = scene.modes()
	return modes.buttons() if modes != null else []


# ---------- 点偏 ----------

func _offset() -> void:
	for id: String in ["hub", "platform", "train_explode", "museum", "drive", "count"]:
		_where("offset/" + id)
		var scene := await _open(id)
		var out := {}
		match id:
			"platform":
				scene.skip_to_dwell()
			"drive":
				scene.skip_to_dwell(0)
			"train_explode":
				scene.skip_explode()
			"count":
				scene.skip_to_boarding()
		if id == "museum":
			for page: int in scene.page_count():
				scene.go_to_page(page, false)
				await _physics(2)
				_measure(scene, out)
		else:
			await _physics(2)
			_measure(scene, out)
		result["offset"][id] = out


func _measure(scene: Node, out: Dictionary) -> void:
	var router: TapRouter = scene.router()
	var view := get_viewport().get_visible_rect()
	for id: String in router.bound_ids():
		if out.has(id):
			continue
		var aim := router.aim(id)
		if not view.has_point(aim):
			continue
		var row := {}
		for sigma: int in OFFSET_SIGMAS:
			var hits := 0
			## 没点中的落点去了哪里：blank 空白，control 画面外、手势区或会吞事件的控件，其余是接走它的热点 id。
			var misses := {}
			for k: int in OFFSET_SAMPLES:
				var p := aim + Vector2(rng.randfn(0.0, sigma), rng.randfn(0.0, sigma))
				var where := ""
				if not view.has_point(p) or ParentGate.in_zone(p) or _swallowed(scene, p):
					where = "control"
				else:
					var picked := router.pick(p)
					if picked != null and picked.hotspot_id == id:
						hits += 1
						continue
					where = "blank" if picked == null else picked.hotspot_id
				misses[where] = int(misses.get(where, 0)) + 1
			row["hit_%d" % sigma] = float(hits) / OFFSET_SAMPLES
			row["miss_%d" % sigma] = misses
		row["low"] = float(row["hit_30"]) < LOW_HIT
		out[id] = row


## 落点被会吞掉事件的控件盖住：回首页按钮、模式按钮、推杆、线路圆点、翻页箭头、数字按钮。
func _swallowed(scene: Node, p: Vector2) -> bool:
	for node: Node in scene.find_children("*", "CanvasLayer", true, false):
		var layer := node as CanvasLayer
		if not layer.visible:
			continue
		if (layer is HomeButton or layer is ModeButton or layer is Throttle) and layer.call("hits", p):
			return true
		if layer is LineButtons and (layer as LineButtons).index_at(p) >= 0:
			return true
		if layer is PageArrows and (layer as PageArrows).step_at(p) != 0:
			return true
		if layer is CountHud and (layer as CountHud).button_at(p) >= 0:
			return true
	return false


# ---------- 驾驶四种推法 ----------

func _drive() -> void:
	for mode: String in DRIVE_MODES:
		_where("drive/" + mode)
		var scene := await _open("drive")
		result["drive"][mode] = _drive_run(scene, mode)


func _drive_run(scene: Node, mode: String) -> Dictionary:
	var throttle: Throttle = scene.throttle()
	var running: int = scene.Phase.RUNNING
	var dwell: int = scene.Phase.DWELL
	var announce: float = scene.ANNOUNCE_DIST
	var docks := 0
	var overshoots := 0
	var holding := -1
	var served := -1
	var last_phase: int = scene.phase
	var t := 0.0
	while t < DRIVE_SECONDS:
		var target: int = scene.target_station()
		var heard: bool = scene.phase == running and target >= 0 and scene.signed_distance(target) > 0.0 and scene.signed_distance(target) <= announce
		if holding >= 0 and (scene.phase != running or target != holding):
			holding = -1
		if mode == "brake_on_announce" and holding >= 0 and (scene.follower() as TrainFollower).speed <= 0.01:
			holding = -2
		if heard and holding == -1 and mode in ["release_on_announce", "brake_on_announce"]:
			holding = target
		if holding == -2 and not heard:
			holding = -1
		var notch := 1.0
		match mode:
			"pulse":
				notch = 1.0 if fmod(t, 5.0) < 3.0 else 0.0
			"release_on_announce":
				notch = 0.0 if holding >= 0 else 1.0
			"brake_on_announce":
				notch = -1.0 if holding >= 0 else 1.0
		throttle.notch = notch
		scene.advance(DT)
		var phase: int = scene.phase
		if phase == dwell and last_phase != dwell:
			docks += 1
			served = target
		## 目标站换了、又不是刚停过的那站，才算冲过站（停站后出站目标也会换）。
		if phase == running and last_phase == running and target >= 0 and scene.target_station() != target and target != served:
			overshoots += 1
		last_phase = phase
		t += DT
	return {"seconds": DRIVE_SECONDS, "dock_open": docks, "overshoot": overshoots}


# ---------- 总答错 ----------

func _wrong() -> void:
	_where("wrong/count")
	result["wrong"]["count"] = await _wrong_count()
	_where("wrong/match")
	result["wrong"]["match"] = await _wrong_match()
	_where("wrong/quiz")
	result["wrong"]["quiz"] = await _wrong_quiz()
	for key: String in result["wrong"]:
		if not result["wrong"][key]["ok"]:
			problems.append("wrong/%s: %s" % [key, result["wrong"][key]["note"]])


func _wrong_count() -> Dictionary:
	var scene := await _open("count")
	var router: TapRouter = scene.router()
	router.clock = _tick
	scene.board_target = 3
	scene.skip_to_boarding()
	await _physics(2)
	for i: int in 3:
		var queue: Array = scene.queue()
		if queue.is_empty():
			break
		router.press(_project(((queue[0] as Node3D).get_node("Hotspot") as Hotspot).center()))
		await _physics(2)
		_advance(scene, 0.5)
	var asking: int = scene.Phase.ASKING
	if not _advance_until(scene, func() -> bool: return scene.phase == asking, 30.0):
		return {"ok": false, "note": "never asked after boarding (phase %d, boarded %d)" % [scene.phase, scene.boarded]}
	var hud: CountHud = scene.hud
	var answer: int = scene.boarded
	for k: int in COUNT_WRONG_TIMES:
		var choices: Array = scene.choices()
		var wrong: int = choices[0] if choices[0] != answer else choices[1]
		hud.press(hud.button_center(choices.find(wrong)))
		if not _advance_until(scene, func() -> bool: return scene.phase == asking, 30.0):
			return {"ok": false, "note": "stuck after wrong answer %d (phase %d)" % [k + 1, scene.phase]}
	var start: int = scene.round_index
	var arriving: int = scene.Phase.ARRIVING
	hud.press(hud.button_center((scene.choices() as Array).find(answer)))
	## 开了 first_try_advance 时没第一次答对就不升轮，所以看下一班车进站，不看轮次。
	if not _advance_until(scene, func() -> bool: return scene.phase == arriving, 60.0):
		return {"ok": false, "note": "no next train after the right answer (phase %d)" % scene.phase}
	var expected: int = scene.rounds.next_round(start, false)
	if scene.round_index != expected:
		return {"ok": false, "note": "round %d after a late right answer, expected %d" % [scene.round_index, expected]}
	return {"ok": true, "note": "%d wrong answers, then right; next train came at round %d" % [COUNT_WRONG_TIMES, scene.round_index]}


func _wrong_match() -> Dictionary:
	var scene := await _open("match")
	_advance(scene, 1.0)
	var start: int = scene.round_index
	var skipped := 0
	for i: int in 3:
		var train: Variant = scene.train_piece(i)
		var wrong := -1
		for j: int in 3:
			if j != i and not scene.sign_piece(j).matched:
				wrong = j
				break
		if wrong < 0:
			skipped += 1
		else:
			_match_drag(scene, train, scene.sign_piece(wrong))
			_advance(scene, 1.0)
			if train.matched:
				return {"ok": false, "note": "train %d matched a wrong sign" % i}
		_match_drag(scene, train, scene.sign_piece(i))
		_advance(scene, 1.0)
		if not train.matched:
			return {"ok": false, "note": "train %d did not match its sign after a wrong try" % i}
	if not _advance_until(scene, func() -> bool: return scene.round_index != start, 30.0):
		return {"ok": false, "note": "no next round after three pairs (phase %d)" % scene.phase}
	return {"ok": true, "note": "every train tried a wrong sign first (last one had none left: %d)" % skipped}


func _match_drag(scene: Node, train: Variant, sign: Variant) -> void:
	var from: Vector2 = (scene.train_hit_rect(train) as Rect2).get_center()
	var to: Vector2 = scene.sign_center(sign)
	scene.touch_down(0, from)
	scene.touch_move(0, from.lerp(to, 0.5))
	scene.touch_move(0, to)
	scene.touch_up(0, to)


func _wrong_quiz() -> Dictionary:
	var scene := await _open("platform")
	scene.skip_to_dwell()
	var modes: QuizModes = scene.modes()
	modes.set_process(false)
	modes.celebration.set_process(false)
	modes.ring.set_process(false)
	var router: TapRouter = scene.router()
	router.clock = _tick
	var quiz := modes.quiz
	modes.set_mode(QuizModes.Mode.QUIZ)
	_quiz_step(scene, modes, QuizRunner.FIRST_DELAY + DT)
	var view := get_viewport().get_visible_rect()
	var answered := 0
	var spent := 0.0
	while answered < QUIZ_QUESTIONS and spent < 180.0:
		await _physics(2)
		if quiz.state != QuizRunner.State.ASKING:
			_quiz_step(scene, modes, 0.5)
			spent += 0.5
			continue
		var target := quiz.target_id
		var wrongs: Array[String] = []
		for id: String in router.bound_ids():
			if not quiz.is_answer(id) and view.has_point(router.aim(id)):
				wrongs.append(id)
		wrongs.shuffle()
		for id: String in wrongs.slice(0, QUIZ_WRONG_TAPS):
			router.press(router.aim(id))
			await _physics(2)
		var aim := router.aim(target)
		if quiz.state != QuizRunner.State.ASKING or quiz.target_id != target or not view.has_point(aim):
			_quiz_step(scene, modes, 0.5)
			spent += 0.5
			continue
		router.press(aim)
		await _physics(2)
		if quiz.state == QuizRunner.State.CELEBRATING:
			answered += 1
			_quiz_step(scene, modes, QuizRunner.NEXT_DELAY + DT)
			spent += QuizRunner.NEXT_DELAY
		else:
			return {"ok": false, "note": "tapping the answer %s did not count (state %d)" % [target, quiz.state]}
	if answered < QUIZ_QUESTIONS:
		return {"ok": false, "note": "only %d questions answered in 180 s" % answered}
	return {"ok": true, "note": "%d questions, %d wrong taps before each answer" % [answered, QUIZ_WRONG_TAPS]}


func _quiz_step(scene: Node, modes: QuizModes, seconds: float) -> void:
	for i: int in int(ceil(seconds / DT)):
		scene.advance(DT)
		modes.advance(DT)


# ---------- 场景 ----------

func _open(id: String) -> Node:
	await _close()
	var scene := (load(Nav.scene_path(id)) as PackedScene).instantiate()
	get_tree().root.add_child(scene)
	scene.set_process(false)
	_opened = scene
	await _physics(2)
	return scene


func _close() -> void:
	if _opened != null:
		_opened.queue_free()
		_opened = null
		VoiceQueue.stop()
		await get_tree().process_frame


func _go(id: String) -> bool:
	Nav.go(id)
	return await _until_scene(id)


func _until_scene(id: String) -> bool:
	var deadline := Time.get_ticks_msec() + NAV_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		if _current_id() == id:
			await _physics(2)
			return true
		await get_tree().process_frame
	return false


func _current_id() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path.get_file().get_basename() if scene != null else ""


func _advance(scene: Node, seconds: float) -> void:
	for i: int in int(ceil(seconds / DT)):
		scene.advance(DT)


func _advance_until(scene: Node, check: Callable, limit: float) -> bool:
	var t := 0.0
	while not check.call():
		if t >= limit:
			return false
		scene.advance(DT)
		t += DT
	return true


func _tick() -> int:
	_now += 1000
	return _now


func _where(label: String) -> void:
	catcher.set("where", label)


# ---------- 输入 ----------

func _touch(finger: int, design: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = finger
	ev.position = get_tree().root.get_final_transform() * design
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _drag(finger: int, design: Vector2, step: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = finger
	ev.position = get_tree().root.get_final_transform() * design
	ev.relative = get_tree().root.get_final_transform().basis_xform(step)
	Input.parse_input_event(ev)


func _project(world: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(world)


func _physics(frames: int) -> void:
	for i: int in frames:
		await get_tree().physics_frame


# ---------- 来回抹（洗车） ----------

## 手指按在车上不松，左右来回拖着往下扫，一遍扫完整辆车；泥点擦完后流程要走到下一辆车。
func _scrub() -> void:
	_where("scrub/wash")
	var scene := await _open("wash")
	var washing: int = scene.Phase.WASHING
	if not _advance_until(scene, func() -> bool: return scene.phase == washing, 20.0):
		result["scrub"] = {"ok": false, "note": "car never stopped to be washed (phase %d)" % scene.phase}
		problems.append("scrub/wash: %s" % result["scrub"]["note"])
		return
	var total: int = scene.spots.size()
	var first: int = scene.round_index
	var passes := 0
	var moves := 0
	while scene.spots_left() > 0 and passes < SCRUB_PASSES:
		passes += 1
		var rect: Rect2 = scene.car_rect()
		var row := float(scene.brush_px)
		var y := rect.position.y + row * 0.5
		var pos := Vector2(rect.position.x, y)
		_touch(0, pos, true)
		await _physics(1)
		var right := true
		while y <= rect.end.y:
			var to_x := rect.end.x if right else rect.position.x
			while absf(pos.x - to_x) > 0.5:
				var next := Vector2(move_toward(pos.x, to_x, SCRUB_STEP_PX), y)
				_drag(0, next, next - pos)
				pos = next
				moves += 1
				await get_tree().process_frame
			y += row
			var down := Vector2(pos.x, minf(y, rect.end.y + 1.0))
			_drag(0, down, down - pos)
			pos = down
			right = not right
		_touch(0, pos, false)
		await _physics(1)
		_advance(scene, 0.2)
	var left: int = scene.spots_left()
	var next_car := _advance_until(scene, func() -> bool: return scene.round_index != first, 20.0)
	result["scrub"] = {"ok": left == 0 and next_car, "spots": total, "left": left, "passes": passes, "moves": moves, "next_car": next_car}
	if left > 0:
		problems.append("scrub/wash: %d of %d mud spots left after %d passes" % [left, total, passes])
	elif not next_car:
		problems.append("scrub/wash: all clean but the next car never came (phase %d)" % scene.phase)


# ---------- 坐地铁 ----------

## 站台：真触摸按小人按钮，每步等提示出来，点提示的热点，走到庆祝、回到探索。
func _ride() -> void:
	_where("ride/platform")
	var scene := await _open("platform")
	var modes: QuizModes = scene.modes()
	modes.set_process(false)
	modes.celebration.set_process(false)
	modes.ring.set_process(false)
	var router: TapRouter = scene.router()
	router.clock = _tick
	var index := -1
	for i: int in modes.tasks.size():
		if modes.tasks[i].task_id == "ride":
			index = i
	if index < 0:
		result["ride"] = {"ok": false, "note": "platform has no ride task"}
		problems.append("ride/platform: no ride task")
		return
	var runner := modes.tasks[index]
	var center := modes.task_buttons[index].center()
	_touch(0, center, true)
	await _physics(1)
	_touch(0, center, false)
	for k: int in 3:
		await get_tree().process_frame
	var done: Array[String] = []
	var note := ""
	if modes.active_task() != runner:
		note = "pressing the ride button did not start the ride"
	for step: int in runner.steps.size():
		if note != "":
			break
		var prompted := func() -> bool: return runner.step == step and runner.state == TaskRunner.State.PROMPT
		if not _quiz_until(scene, modes, prompted, RIDE_STEP_SECONDS):
			note = "step %d never prompted (state %d, step %d)" % [step, runner.state, runner.step]
			break
		await _physics(2)
		var target := runner.target_id()
		router.press(router.aim(target))
		await _physics(2)
		if runner.state != TaskRunner.State.BUSY and runner.step == step:
			note = "tapping %s did not do step %d" % [target, step]
			break
		done.append(target)
	if note == "" and not _quiz_until(scene, modes, func() -> bool: return runner.state == TaskRunner.State.IDLE, RIDE_STEP_SECONDS):
		note = "ride never finished after the last tap"
	if note == "" and modes.mode != QuizModes.Mode.EXPLORE:
		note = "ride finished but the mode is still %d" % modes.mode
	var passenger := scene.get_node("Platform/Passenger") as Node3D
	if note == "" and (not passenger.visible or passenger.position.z <= scene.PSD_Z):
		note = "passenger hotspot left the platform"
	var trains := note == "" and _quiz_until(scene, modes, func() -> bool: return scene.is_dwelling(), RIDE_STEP_SECONDS)
	if note == "" and not trains:
		note = "no train came after the ride"
	result["ride"] = {"ok": note == "", "steps": done, "note": note}
	if note != "":
		problems.append("ride/platform: " + note)


func _quiz_until(scene: Node, modes: QuizModes, check: Callable, limit: float) -> bool:
	var t := 0.0
	while not check.call():
		if t >= limit:
			return false
		_quiz_step(scene, modes, DT)
		t += DT
	return true


# ---------- 输出 ----------

func _save() -> void:
	var path := ProjectSettings.globalize_path(RESULT_PATH)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "  "))


func _summary() -> void:
	print("random: ", JSON.stringify(result["random"]))
	for scene_id: String in result["offset"]:
		for id: String in result["offset"][scene_id]:
			var row: Dictionary = result["offset"][scene_id][id]
			print("offset %-14s %-16s 30px %3d%%  50px %3d%%%s" % [scene_id, id, roundi(row["hit_30"] * 100.0), roundi(row["hit_50"] * 100.0), "  LOW" if row["low"] else ""])
	print("drive: ", JSON.stringify(result["drive"]))
	print("wrong: ", JSON.stringify(result["wrong"]))
	print("scrub: ", JSON.stringify(result["scrub"]))
	print("ride: ", JSON.stringify(result["ride"]))
	print("errors: %d" % result["errors"].size())
	print("result: ", ProjectSettings.globalize_path(RESULT_PATH))
