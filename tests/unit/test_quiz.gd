extends GutTest

const PLATFORM_SCENE := "res://scenes/platform/platform.tscn"
const EXPLODE_SCENE := "res://scenes/train_explode/train_explode.tscn"
const MUSEUM_SCENE := "res://scenes/museum/museum.tscn"
const SAVE_PATH := "user://test_quiz_save.cfg"
const EDGE_MARGIN := 80.0
## 模式按钮离热点点击区至少隔这么远。
const MIN_CLEAR_PX := 24.0
const MIN_QUESTIONS := 6
const DT := 1.0 / 60.0

var _scene: Node3D
var _clock := [500000]


func after_each() -> void:
	VoiceQueue.stop()


func _open(path: String) -> void:
	SaveStore.use_path(SAVE_PATH)
	SaveStore.clear_seen()
	_scene = (load(path) as PackedScene).instantiate()
	add_child_autofree(_scene)
	_scene.set_process(false)
	_modes().set_process(false)
	_modes().celebration.set_process(false)
	_modes().ring.set_process(false)
	_router().clock = func() -> int: return _clock[0]
	await wait_physics_frames(2)


func _modes() -> QuizModes:
	return _scene.modes()


func _router() -> TapRouter:
	return _scene.router()


func _quiz() -> QuizRunner:
	return _modes().quiz


func _step(seconds: float) -> void:
	for i: int in int(ceil(seconds / DT)):
		if _scene.has_method("advance"):
			_scene.advance(DT)
		_modes().advance(DT)


## 先等物理帧，让刚移动过的点击区进到物理空间里。
func _tap_hotspot(id: String) -> void:
	await wait_physics_frames(2)
	await _tap(get_viewport().get_camera_3d().unproject_position(_router().hotspot(id).center()))


func _tap(screen_pos: Vector2) -> void:
	_clock[0] += 1000
	_router().press(screen_pos)
	await wait_physics_frames(2)


func _touch(view_pos: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = true
	event.position = get_viewport().get_screen_transform() * view_pos
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventScreenTouch
	release.pressed = false
	Input.parse_input_event(release)


func _voice_is(path: String) -> bool:
	var stream := VoiceQueue.current_stream()
	return stream != null and stream.resource_path == "res://assets/" + path


func _layer0_voice(id: String) -> String:
	return str((_router().row(id)["layers"] as Array)[0]["voice"])


## 进入找一找，下一题固定问 id。
func _ask(id: String) -> void:
	_quiz().chooser = func(ids: PackedStringArray) -> String: return id if ids.has(id) else ids[0]
	_modes().set_mode(QuizModes.Mode.QUIZ)
	_step(QuizRunner.FIRST_DELAY + DT)


func _run_until(check: Callable, limit := 40.0) -> void:
	var t := 0.0
	while not check.call() and t < limit:
		_step(DT)
		t += DT


func test_every_quiz_scene_has_six_questions() -> void:
	for scene_id: String in ["platform", "train_explode", "museum"]:
		assert_true(ContentDB.scene_modes(scene_id).has("quiz"), scene_id)
	var platform := ContentDB.hotspots_for("platform", ContentDB.scene_hotspot_set("platform"))
	var explode := ContentDB.hotspots_for("train_explode", ContentDB.scene_hotspot_set("train_explode"))
	for rows: Array[Dictionary] in [platform, explode, ContentDB.hotspots_in_scene("platform")]:
		assert_gte(rows.filter(func(r: Dictionary) -> bool: return r.has("quiz")).size(), MIN_QUESTIONS)
	for row: Dictionary in platform + explode:
		assert_lte(str(row["quiz"]["text_zh"]).length(), 10, str(row["id"]))
		assert_true(ResourceLoader.exists("res://assets/" + str(row["quiz"]["voice"])), str(row["id"]))


func test_platform_asks_only_station_parts_while_train_is_away() -> void:
	await _open(PLATFORM_SCENE)
	_modes().set_mode(QuizModes.Mode.QUIZ)
	var ids := _quiz().candidates()
	assert_gte(ids.size(), MIN_QUESTIONS)
	for id: String in ids:
		assert_false((ContentDB.hotspots[id] as Dictionary).has("set"), "%s is on the train" % id)
	_scene.skip_to_dwell()
	await wait_physics_frames(2)
	ids = _quiz().candidates()
	for id: String in ["door", "train_head", "wheel", "pantograph"]:
		assert_true(ids.has(id), id)


func test_train_question_stays_while_train_waits() -> void:
	await _open(PLATFORM_SCENE)
	_run_until(func() -> bool: return _scene.is_dwelling())
	await wait_physics_frames(2)
	_ask("door")
	assert_eq(_quiz().target_id, "door")
	_step(5.0)
	assert_true(_scene.is_dwelling())
	assert_eq(_quiz().target_id, "door", "kept while the train waits")
	await _tap_hotspot("wheel")
	_step(1.0)
	assert_eq(_quiz().target_id, "door", "kept after a wrong tap on the train")


func test_question_about_train_is_dropped_when_it_leaves() -> void:
	await _open(PLATFORM_SCENE)
	_scene.skip_to_dwell()
	await wait_physics_frames(2)
	_ask("door")
	assert_eq(_quiz().target_id, "door")
	_scene.hold_dwell = false
	var t := 0.0
	while _quiz().target_id == "door" and t < 30.0:
		_step(0.25)
		t += 0.25
		await wait_physics_frames(1)
	assert_ne(_quiz().target_id, "door")
	assert_false(_scene.is_dwelling())


func test_correct_tap_celebrates_and_asks_next() -> void:
	await _open(PLATFORM_SCENE)
	_ask("signal")
	assert_eq(_quiz().target_id, "signal")
	assert_true(_voice_is(str(_router().row("signal")["quiz"]["voice"])))
	watch_signals(_quiz())
	await _tap_hotspot("signal")
	assert_signal_emitted_with_parameters(_quiz(), "found", ["signal"])
	var logged := PlayLog.last("quiz_found")
	assert_eq(logged["scene"], "platform")
	assert_eq(logged["detail"], {"target": "signal", "taps": "1"})
	assert_gt(_modes().celebration.pieces.size(), 0)
	var found_paths: Array = QuizModes.FOUND_VOICES.map(func(v: String) -> String: return "res://assets/" + ContentDB.voice(v))
	assert_has(found_paths, VoiceQueue.current_stream().resource_path)
	assert_eq(_quiz().state, QuizRunner.State.CELEBRATING)
	_step(QuizRunner.NEXT_DELAY + DT)
	assert_eq(_quiz().state, QuizRunner.State.ASKING)
	assert_signal_emit_count(_quiz(), "asked", 1)


func test_wrong_tap_says_name_keeps_question_and_hints_after_three() -> void:
	await _open(PLATFORM_SCENE)
	_ask("signal")
	watch_signals(_quiz())
	watch_signals(_router())
	await _tap_hotspot("passenger")
	assert_true(_voice_is(_layer0_voice("passenger")), "says what was tapped")
	assert_eq(_quiz().target_id, "signal")
	assert_eq(_quiz().misses, 1)
	_step(QuizRunner.REPEAT_DELAY - 0.2)
	assert_true(_voice_is(_layer0_voice("passenger")), "no repeat before 2 s")
	_step(0.3)
	assert_true(_voice_is(str(_router().row("signal")["quiz"]["voice"])), "repeats question")
	await _tap_hotspot("passenger")
	assert_true(_voice_is(_layer0_voice("passenger")), "same layer again, no rotation")
	assert_signal_emitted_with_parameters(_router(), "hotspot_tapped", ["passenger", 0])
	assert_eq(_modes().ring.flash_id, "")
	await _tap_hotspot("gate")
	assert_signal_emitted_with_parameters(_quiz(), "hinted", ["signal"])
	assert_eq(_modes().ring.flash_id, "signal")
	assert_eq(_quiz().target_id, "signal")
	assert_signal_not_emitted(_quiz(), "found")


func test_blank_tap_is_not_wrong() -> void:
	await _open(PLATFORM_SCENE)
	_ask("signal")
	await _tap(Vector2(700.0, 1000.0))
	assert_eq(_quiz().misses, 0)
	assert_eq((_scene.get_node("TapRipple") as TapRipple).ripples.size(), 1)


func test_leaving_quiz_restores_layer_rotation() -> void:
	await _open(PLATFORM_SCENE)
	_ask("signal")
	_modes().set_mode(QuizModes.Mode.EXPLORE)
	assert_false(_router().quiet)
	assert_eq(_quiz().state, QuizRunner.State.IDLE)
	watch_signals(_router())
	await _tap_hotspot("passenger")
	await _tap_hotspot("passenger")
	assert_signal_emitted_with_parameters(_router(), "hotspot_tapped", ["passenger", 1])


func test_mode_button_press_does_not_reach_hotspots() -> void:
	await _open(PLATFORM_SCENE)
	_modes().set_process(true)
	watch_signals(_router())
	_touch(_modes().quiz_button.center())
	await wait_process_frames(2)
	await wait_physics_frames(2)
	assert_eq(_modes().mode, QuizModes.Mode.QUIZ)
	assert_true(_modes().quiz_button.active)
	assert_true(_voice_is(ContentDB.voice("mode_quiz")))
	assert_signal_not_emitted(_router(), "missed")
	assert_signal_not_emitted(_router(), "hotspot_tapped")
	_clock[0] += 1000
	_touch(_modes().quiz_button.center())
	await wait_process_frames(2)
	assert_eq(_modes().mode, QuizModes.Mode.EXPLORE)
	assert_true(_voice_is(ContentDB.voice("mode_explore")))


func test_mode_buttons_keep_clear_of_hotspots_edges_and_other_buttons() -> void:
	for path: String in [PLATFORM_SCENE, EXPLODE_SCENE, MUSEUM_SCENE]:
		await _open(path)
		if _scene.has_method("skip_to_dwell"):
			_scene.skip_to_dwell()
		if _scene.has_method("skip_explode"):
			_scene.skip_explode()
		await wait_physics_frames(2)
		var view := get_viewport().get_visible_rect().size
		var camera := get_viewport().get_camera_3d()
		var home := _scene.get_node("HomeButton") as HomeButton
		for button: ModeButton in _modes().buttons():
			var c := button.center()
			var r := ModeButton.HIT_RADIUS
			assert_gte(ModeButton.DIAMETER, 140.0)
			assert_true(Rect2(Vector2.ONE * (EDGE_MARGIN + r), view - Vector2.ONE * (EDGE_MARGIN + r) * 2.0).grow(0.5).has_point(c), "%s %s" % [path, c])
			assert_gt(c.y, view.y * 0.5, "%s lower half, away from parent corner" % path)
			assert_gt(c.distance_to(home.center()), r + HomeButton.HIT_RADIUS)
			for id: String in _router().bound_ids():
				var p := camera.unproject_position(_router().hotspot(id).center())
				assert_false(button.hits(p), "%s %s under %s" % [path, id, button.name])
				if path == MUSEUM_SCENE and _quiz().reachable(id):
					var rect: Rect2 = _modes().ring.circle_of(id)[2]
					var nearest := c.clamp(rect.position, rect.end)
					assert_gte(nearest.distance_to(c), r + MIN_CLEAR_PX, "%s %s hit area too close to %s" % [path, id, button.name])
			var line_buttons := _scene.get_node_or_null("LineButtons") as LineButtons
			if line_buttons != null:
				assert_false(line_buttons.row_rect().grow(r).has_point(c), "%s over line buttons" % path)
			var arrows := _scene.get_node_or_null("PageArrows") as PageArrows
			if arrows != null:
				for step: int in [-1, 1]:
					assert_gt(c.distance_to(arrows.center(step)), r + PageArrows.HIT_RADIUS)
		var buttons := _modes().buttons()
		for i: int in buttons.size():
			for j: int in range(i + 1, buttons.size()):
				assert_gt(buttons[i].center().distance_to(buttons[j].center()), ModeButton.DIAMETER, "%s buttons %d %d overlap" % [path, i, j])
		_scene.queue_free()
		await wait_process_frames(2)


func test_celebration_ends_within_two_seconds_and_ignores_input() -> void:
	await _open(PLATFORM_SCENE)
	var celebration := _modes().celebration
	celebration.play(Vector2(700.0, 500.0))
	assert_gt(celebration.pieces.size(), 0)
	celebration.advance(2.0)
	assert_eq(celebration.pieces.size(), 0)
	for node: Node in celebration.get_children():
		assert_eq((node as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE)
	for node: Node in _modes().ring.get_children():
		assert_eq((node as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_explode_quiz_finds_a_part() -> void:
	await _open(EXPLODE_SCENE)
	_scene.skip_explode()
	await wait_physics_frames(2)
	assert_gte(_quiz().candidates().size(), MIN_QUESTIONS)
	_ask("bogie")
	watch_signals(_quiz())
	await _tap_hotspot("bogie")
	assert_signal_emitted_with_parameters(_quiz(), "found", ["bogie"])


func test_museum_asks_about_cars_on_this_page() -> void:
	await _open(MUSEUM_SCENE)
	_modes().set_mode(QuizModes.Mode.QUIZ)
	var page0: PackedStringArray = _scene.ids_on_page(0)
	var ids := _quiz().candidates()
	ids.sort()
	page0.sort()
	assert_eq(ids, page0)
	var second := str((_scene.ids_on_page(0) as PackedStringArray)[1])
	_ask(second)
	var voice := ContentDB.voice("museum_quiz_" + str(ContentDB.vehicles[second]["line_id"]))
	assert_true(_voice_is(voice))
	watch_signals(_quiz())
	await _tap_hotspot(str(_scene.ids_on_page(0)[0]))
	assert_eq(_quiz().misses, 1)
	await _tap_hotspot(second)
	assert_signal_emitted_with_parameters(_quiz(), "found", [second])
	_step(QuizRunner.NEXT_DELAY + DT)
	_scene.turn(1)
	_scene.settle()
	_step(QuizRunner.RETRY_DELAY + DT * 2.0)
	assert_has(_scene.ids_on_page(1), _quiz().target_id)


func test_task_entered_while_train_leaves_waits_for_next_train() -> void:
	await _open(PLATFORM_SCENE)
	_run_until(func() -> bool: return _scene.is_dwelling())
	_run_until(func() -> bool: return not _scene.is_dwelling())
	var first := str(_scene.vehicle["id"])
	_modes().set_mode(QuizModes.Mode.TASK)
	_run_until(func() -> bool: return _modes().task.state == TaskRunner.State.PROMPT, 60.0)
	assert_eq(_modes().task.state, TaskRunner.State.PROMPT)
	assert_eq(_modes().task.step, 0)
	assert_ne(str(_scene.vehicle["id"]), first)
	assert_true(_scene.is_dwelling())


func test_task_runs_four_steps_in_order() -> void:
	await _open(PLATFORM_SCENE)
	var task := _modes().task
	var steps := ContentDB.task_steps("platform")
	assert_eq(steps.map(func(s: Dictionary) -> String: return str(s["action"])), ["close_doors", "depart", "arrive", "open_doors"])
	watch_signals(task)
	_modes().set_mode(QuizModes.Mode.TASK)
	_run_until(func() -> bool: return task.state == TaskRunner.State.PROMPT)
	assert_true(_scene.is_dwelling())
	assert_eq(task.step, 0)
	assert_eq(_modes().ring.loop_id, "door")
	assert_true(_voice_is(ContentDB.voice("task_close_doors")))
	_step(_scene.DWELL_TIME + 2.0)
	assert_true(_scene.is_dwelling(), "waits for the child, no auto close")
	assert_eq(_scene.station_doors, 1.0)

	await _tap_hotspot("passenger")
	assert_eq(task.step, 0, "wrong tap keeps step")
	assert_true(_voice_is(ContentDB.voice("task_close_doors")), "replays prompt")
	await _tap_hotspot("door")
	_run_until(func() -> bool: return task.step == 1 and task.state == TaskRunner.State.PROMPT)
	assert_eq(_scene.station_doors, 0.0)
	assert_true(_scene.is_dwelling(), "doors shut, still waiting to depart")
	assert_eq(_modes().ring.loop_id, "train_head")
	_step(5.0)
	assert_true(_scene.is_dwelling(), "no auto depart")

	await _tap_hotspot("train_head")
	_run_until(func() -> bool: return task.step == 2 and task.state == TaskRunner.State.PROMPT)
	var first := str(_scene.vehicle["id"])
	_step(_scene.NEXT_DELAY * 3.0)
	assert_eq(str(_scene.vehicle["id"]), first, "no next train until the child calls it")
	assert_eq(_modes().ring.loop_id, "station_sign")

	await _tap_hotspot("station_sign")
	_run_until(func() -> bool: return task.step == 3 and task.state == TaskRunner.State.PROMPT)
	assert_ne(str(_scene.vehicle["id"]), first)
	assert_true(_scene.is_dwelling())
	assert_eq(_scene.station_doors, 0.0, "doors wait for the last step")
	assert_eq(_modes().ring.loop_id, "door")

	await _tap_hotspot("door")
	_run_until(func() -> bool: return task.state == TaskRunner.State.IDLE)
	assert_signal_emitted(task, "finished")
	assert_eq(_scene.station_doors, 1.0)
	assert_eq(_modes().mode, QuizModes.Mode.EXPLORE)
	assert_false(_router().quiet)
	assert_false(_modes().task_button.active)
	assert_false(_scene.task_holding)
	assert_gt(_modes().celebration.pieces.size(), 0)
	assert_true(_voice_is(ContentDB.voice("task_done")))
	_run_until(func() -> bool: return not _scene.is_dwelling())
	assert_false(_scene.is_dwelling(), "auto cycle resumes")


func test_leaving_task_resumes_platform_cycle() -> void:
	await _open(PLATFORM_SCENE)
	_modes().set_mode(QuizModes.Mode.TASK)
	_run_until(func() -> bool: return _modes().task.state == TaskRunner.State.PROMPT)
	await _tap_hotspot("door")
	_run_until(func() -> bool: return _modes().task.step == 1 and _modes().task.state == TaskRunner.State.PROMPT)
	await _tap_hotspot("train_head")
	_run_until(func() -> bool: return _modes().task.step == 2)
	var first := str(_scene.vehicle["id"])
	_modes().toggle(QuizModes.Mode.TASK)
	assert_eq(_modes().mode, QuizModes.Mode.EXPLORE)
	assert_false(_scene.task_holding)
	_run_until(func() -> bool: return _scene.is_dwelling())
	assert_ne(str(_scene.vehicle["id"]), first)
	assert_eq(_modes().ring.loop_id, "")


func test_quiz_and_task_are_exclusive() -> void:
	await _open(PLATFORM_SCENE)
	_modes().set_mode(QuizModes.Mode.QUIZ)
	_modes().toggle(QuizModes.Mode.TASK)
	assert_eq(_modes().mode, QuizModes.Mode.TASK)
	assert_eq(_quiz().state, QuizRunner.State.IDLE)
	assert_false(_modes().quiz_button.active)
	assert_true(_modes().task_button.active)
	assert_true(_scene.task_holding)
	_modes().toggle(QuizModes.Mode.QUIZ)
	assert_false(_scene.task_holding)
	assert_eq(_quiz().state, QuizRunner.State.WAITING)
