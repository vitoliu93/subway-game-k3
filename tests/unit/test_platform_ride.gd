extends GutTest
## 站台的坐地铁小任务：刷卡进站、站到黄线后、开车门、先下后上。

const PLATFORM_SCENE := "res://scenes/platform/platform.tscn"
const SAVE_PATH := "user://test_ride_save.cfg"
const DT := 1.0 / 60.0

var _scene: Node3D
var _clock := [900000]


func after_each() -> void:
	VoiceQueue.stop()


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	SaveStore.use_path(SaveStore.SAVE_PATH)


func _open() -> void:
	SaveStore.use_path(SAVE_PATH)
	_scene = (load(PLATFORM_SCENE) as PackedScene).instantiate()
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


func _ride_index() -> int:
	for i: int in _modes().tasks.size():
		if _modes().tasks[i].task_id == "ride":
			return i
	return -1


func _runner() -> TaskRunner:
	return _modes().tasks[_ride_index()]


func _passenger() -> Node3D:
	return _scene.get_node("Platform/Passenger") as Node3D


func _step(seconds: float) -> void:
	for i: int in int(ceil(seconds / DT)):
		_scene.advance(DT)
		_modes().advance(DT)


func _run_until(check: Callable, limit := 40.0) -> void:
	var t := 0.0
	while not check.call() and t < limit:
		_step(DT)
		t += DT


func _tap_hotspot(id: String) -> void:
	await wait_physics_frames(2)
	_clock[0] += 1000
	_router().press(get_viewport().get_camera_3d().unproject_position(_router().hotspot(id).center()))
	await wait_physics_frames(2)


func _voice_is(id: String) -> bool:
	var stream := VoiceQueue.current_stream()
	return stream != null and stream.resource_path == "res://assets/" + ContentDB.voice(id)


func _prompted(step: int) -> Callable:
	return func() -> bool: return _runner().step == step and _runner().state == TaskRunner.State.PROMPT


func test_ride_is_the_second_task_with_a_rider_button() -> void:
	await _open()
	assert_eq(_modes().tasks.size(), 2)
	assert_eq(_ride_index(), 1)
	assert_eq(_modes().task_buttons[1].icon, ModeButton.Icon.RIDE)
	assert_eq(_modes().buttons().size(), 3)
	var steps := ContentDB.task_steps("platform", "ride")
	assert_eq(steps.map(func(s: Dictionary) -> String: return str(s["action"])), ["pass_gate", "wait_line", "open_doors", "board"])


func test_three_modes_are_exclusive() -> void:
	await _open()
	_modes().toggle(QuizModes.Mode.TASK, _ride_index())
	assert_eq(_modes().active_task(), _runner())
	assert_true(_modes().task_buttons[1].active)
	assert_false(_modes().task_buttons[0].active)
	assert_true(_voice_is("mode_ride"))
	_modes().toggle(QuizModes.Mode.TASK, 0)
	assert_eq(_modes().active_task(), _modes().task)
	assert_eq(_runner().state, TaskRunner.State.IDLE)
	assert_true(_modes().task_buttons[0].active)
	assert_false(_modes().task_buttons[1].active)
	_modes().toggle(QuizModes.Mode.QUIZ)
	assert_eq(_modes().task.state, TaskRunner.State.IDLE)
	assert_false(_modes().task_buttons[0].active)
	_modes().toggle(QuizModes.Mode.TASK, _ride_index())
	_modes().toggle(QuizModes.Mode.TASK, _ride_index())
	assert_eq(_modes().mode, QuizModes.Mode.EXPLORE)


func test_ride_clears_the_station_and_walks_to_the_gate_first() -> void:
	await _open()
	_scene.skip_to_dwell()
	_scene.hold_dwell = false
	var first := str(_scene.vehicle["id"])
	_modes().set_mode(QuizModes.Mode.TASK, true, _ride_index())
	_run_until(_prompted(0))
	assert_eq(_runner().state, TaskRunner.State.PROMPT)
	assert_eq(_scene.phase, _scene.Phase.GAP, "train left, no next train")
	assert_eq(str(_scene.vehicle["id"]), first)
	assert_true(_scene.ride().at_gate())
	assert_eq(_modes().ring.loop_id, "gate")
	assert_true(_voice_is("ride_gate"))


func test_ride_runs_four_steps_and_the_passenger_stays_on_the_platform() -> void:
	await _open()
	watch_signals(_runner())
	_modes().set_mode(QuizModes.Mode.TASK, true, _ride_index())
	_run_until(_prompted(0), 60.0)
	var outside: Vector3 = _passenger().position

	await _tap_hotspot("gate")
	_run_until(_prompted(1))
	assert_lt(_passenger().position.z, outside.z - 1.0, "walked in through the gate")
	assert_eq(_modes().ring.loop_id, "safety_line")
	assert_true(_voice_is("ride_line"))

	var first := str(_scene.vehicle["id"])
	await _tap_hotspot("safety_line")
	_run_until(_prompted(2))
	assert_ne(str(_scene.vehicle["id"]), first, "next train came")
	assert_true(_scene.is_dwelling())
	assert_eq(_scene.station_doors, 0.0, "doors wait for the child")
	assert_almost_eq(_passenger().position.z, _scene.LINE_SPOT.z, 0.05, "behind the yellow line")
	assert_true(_voice_is("ride_door"))

	await _tap_hotspot("door")
	_run_until(_prompted(3))
	assert_eq(_scene.station_doors, 1.0)
	assert_eq(_modes().ring.loop_id, "passenger")
	assert_true(_voice_is("ride_board"))

	await _tap_hotspot("passenger")
	_step(0.3)
	assert_not_null(_scene.get_node_or_null("Platform/Alighter"), "someone gets off first")
	_run_until(func() -> bool: return _scene.ride().rider != null)
	var rider: Node3D = _scene.ride().rider
	assert_true(_scene.get_node("Train/Car2").is_ancestor_of(rider), "rider sits in the car")
	var alighter := _scene.get_node_or_null("Platform/Alighter") as Node3D
	assert_not_null(alighter, "the one who got off stays on the platform")
	var body := alighter.get_node("Body") as MeshInstance3D
	assert_eq((body.material_override as StandardMaterial3D).albedo_color, PlatformRide.ALIGHT_SHIRT, "wears another shirt")
	assert_false(_passenger().visible, "passenger is in the train")
	assert_almost_eq(_passenger().position.distance_to(alighter.position), 0.0, 0.01, "hotspot rides along with the one who got off")
	assert_gt(_passenger().position.z, _scene.PSD_Z, "hotspot stays on the platform")

	_run_until(func() -> bool: return _runner().state == TaskRunner.State.IDLE, 30.0)
	assert_signal_emitted(_runner(), "finished")
	assert_true(_voice_is("ride_done"))
	assert_gt(_modes().celebration.pieces.size(), 0)
	assert_eq(_modes().mode, QuizModes.Mode.EXPLORE)
	assert_false(_scene.task_holding)
	assert_true(_passenger().visible, "passenger comes back")
	assert_gt(_passenger().position.y, _scene.ride().home.y + 1.0, "down the escalator")
	_run_until(func() -> bool: return _scene.is_dwelling())
	assert_true(_scene.is_dwelling(), "trains come again")
	_run_until(func() -> bool: return not _scene.ride().busy())
	assert_almost_eq(_passenger().position.distance_to(_scene.ride().home), 0.0, 0.05, "walked back home")
	assert_null(_scene.get_node_or_null("Platform/Alighter"), "the other one left up the escalator")


func test_wrong_tap_says_its_name_and_keeps_the_step() -> void:
	await _open()
	_modes().set_mode(QuizModes.Mode.TASK, true, _ride_index())
	_run_until(_prompted(0), 60.0)
	await _tap_hotspot("staff")
	assert_eq(_runner().step, 0)
	assert_eq(_runner().state, TaskRunner.State.PROMPT)
	var name_voice := str((_router().row("staff")["layers"][0] as Dictionary)["voice"])
	assert_eq(VoiceQueue.current_stream().resource_path, "res://assets/" + name_voice)


func test_leaving_midway_puts_everything_back() -> void:
	await _open()
	_modes().set_mode(QuizModes.Mode.TASK, true, _ride_index())
	_run_until(_prompted(0), 60.0)
	await _tap_hotspot("gate")
	_run_until(_prompted(1))
	await _tap_hotspot("safety_line")
	_run_until(_prompted(2))
	_modes().toggle(QuizModes.Mode.TASK, _ride_index())
	assert_eq(_modes().mode, QuizModes.Mode.EXPLORE)
	assert_false(_scene.task_holding)
	_run_until(func() -> bool: return _scene.station_doors >= 1.0, 5.0)
	assert_eq(_scene.station_doors, 1.0, "doors open as usual")
	_run_until(func() -> bool: return not _scene.ride().busy())
	assert_almost_eq(_passenger().position.distance_to(_scene.ride().home), 0.0, 0.05)
	assert_null(_scene.get_node_or_null("Platform/Alighter"))


## 三个按钮底下都点不中任何热点：在按钮圆里每 6 像素取一点，用 TapRouter.pick 判定。
func test_three_buttons_keep_clear_for_every_train() -> void:
	await _open()
	var view := get_viewport().get_visible_rect().size
	var buttons := _modes().buttons()
	assert_eq(buttons.size(), 3)
	var r := ModeButton.HIT_RADIUS
	assert_gte(ModeButton.DIAMETER, 150.0)
	for a: int in buttons.size():
		var c := buttons[a].center()
		assert_true(Rect2(Vector2.ONE * (80.0 + r), view - Vector2.ONE * (80.0 + r) * 2.0).grow(0.5).has_point(c), "%s inside the margin" % buttons[a].name)
		for b: int in range(a + 1, buttons.size()):
			assert_gt(c.distance_to(buttons[b].center()), ModeButton.DIAMETER, "%s and %s overlap" % [buttons[a].name, buttons[b].name])
	for i: int in _scene.vehicle_count():
		_scene.load_vehicle(i)
		_scene.skip_to_dwell()
		await wait_physics_frames(2)
		for button: ModeButton in buttons:
			var covered: Dictionary = {}
			for x: int in range(-75, 76, 6):
				for y: int in range(-75, 76, 6):
					var d := Vector2(x, y)
					if d.length() > r:
						continue
					var hit := _router().pick(button.center() + d)
					if hit != null:
						covered[hit.hotspot_id] = true
			assert_eq(covered.keys(), [], "%s: %s covers hit areas" % [_scene.vehicle["id"], button.name])


func _board() -> void:
	_modes().set_mode(QuizModes.Mode.TASK, true, _ride_index())
	_run_until(_prompted(0), 60.0)
	for id: String in ["gate", "safety_line", "door"]:
		await _tap_hotspot(id)
		_run_until(func() -> bool: return _runner().state == TaskRunner.State.PROMPT and str(_runner().steps[_runner().step]["hotspot"]) != id)
	await _tap_hotspot("passenger")
	_run_until(func() -> bool: return _scene.ride().rider != null)


func _alighters() -> Array[Node]:
	return _scene.get_node("Platform").get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Alighter"))


## 庆祝刚完就再按小人：扶梯上那个人也删掉，乘客先下扶梯再走，不从半空斜着走。
func test_ride_again_right_after_finishing() -> void:
	await _open()
	await _board()
	_run_until(func() -> bool: return _runner().state == TaskRunner.State.IDLE, 30.0)
	assert_eq(_alighters().size(), 1, "one is going up the escalator")
	_modes().set_mode(QuizModes.Mode.TASK, true, _ride_index())
	assert_eq(_alighters().size(), 0, "the one on the escalator is gone")
	var foot_x: float = _scene.ride().stair_foot.x
	var floor_y: float = _scene.ride().floor_y
	var airborne := false
	var t := 0.0
	while not _prompted(0).call() and t < 60.0:
		_step(DT)
		t += DT
		if _passenger().position.x < foot_x - 0.05 and _passenger().position.y > floor_y + 0.15:
			airborne = true
	assert_true(_prompted(0).call())
	assert_false(airborne, "walks down the escalator before going anywhere")
	assert_true(_scene.ride().at_gate())
	assert_eq(_alighters().size(), 0)


## 乘客上了车、车还没开走就退出：下车的人坐扶梯离开，乘客回到原位。
func test_leaving_after_boarding() -> void:
	await _open()
	await _board()
	_modes().toggle(QuizModes.Mode.TASK, _ride_index())
	assert_eq(_modes().mode, QuizModes.Mode.EXPLORE)
	assert_true(_passenger().visible)
	_run_until(func() -> bool: return not _scene.ride().busy())
	assert_almost_eq(_passenger().position.distance_to(_scene.ride().home), 0.0, 0.05)
	assert_eq(_alighters().size(), 0)
