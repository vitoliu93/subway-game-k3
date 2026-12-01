extends GutTest

const SCENE := "res://scenes/drive/drive.tscn"
const TEST_SAVE := "user://test_drive.cfg"
const EDGE_MARGIN := 80.0
const DT := 1.0 / 60.0
const STOP_TOLERANCE := 0.05
const DOOR_ALIGN := 0.05

var _scene: Node3D
var _clock := [1000000]


func before_all() -> void:
	SaveStore.use_path(TEST_SAVE)


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	SaveStore.use_path(SaveStore.SAVE_PATH)


func before_each() -> void:
	SaveStore.set_setting("drive_vehicle", "")
	_scene = await _instance()


func after_each() -> void:
	VoiceQueue.stop()


func _instance() -> Node3D:
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
	add_child_autofree(scene)
	scene.set_process(false)
	await wait_physics_frames(2)
	return scene


func _throttle() -> Throttle:
	return _scene.throttle()


func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = pressed
	get_viewport().push_input(event, true)


func _drag(index: int, pos: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	get_viewport().push_input(event, true)


func _run(seconds: float, until := Callable()) -> void:
	var t := 0.0
	while t < seconds:
		if until.is_valid() and until.call():
			return
		_scene.advance(DT)
		t += DT


func _phase() -> int:
	return _scene.phase


func _voice_is(id: String) -> bool:
	var stream := VoiceQueue.current_stream()
	return stream != null and stream.resource_path == "res://assets/" + ContentDB.voice(id)


func _leaf_x(door: Node) -> float:
	return (door.get_node("Right") as Node3D).position.x


## 推满往下一站开，离停车位不远时拉满刹车，直到停站开门。
func _drive_to_next_station(limit := 60.0) -> void:
	var target: int = _scene.target_station()
	var t := 0.0
	while _phase() != _scene.Phase.DWELL and t < limit:
		var v: float = _scene.follower().speed
		var d: float = _scene.signed_distance(target)
		var brake_at := v * v / (2.0 * DrivePhysics.BRAKE) + 3.0
		_throttle().notch = -1.0 if d <= brake_at else 1.0
		_scene.advance(DT)
		t += DT
	_throttle().notch = 0.0


func test_throttle_is_big_and_keeps_off_edges() -> void:
	var view := get_viewport().get_visible_rect().size
	var rect := _throttle().panel_rect()
	assert_almost_eq(rect.end.x, view.x - EDGE_MARGIN, 0.5)
	assert_almost_eq(rect.end.y, view.y - EDGE_MARGIN, 0.5)
	assert_gte(Throttle.SLOT_HEIGHT, 400.0)
	assert_gte(Throttle.HANDLE_RADIUS * 2.0, 150.0)
	for n: float in [-1.0, 1.0]:
		var c := _throttle().handle_center(n)
		assert_true(rect.grow(1.0).encloses(Rect2(c - Vector2.ONE * Throttle.HANDLE_RADIUS, Vector2.ONE * Throttle.HANDLE_RADIUS * 2.0)), "handle inside panel at %s" % n)
	var home := _scene.get_node("HomeButton") as HomeButton
	assert_false(rect.has_point(home.center()))


func test_drag_to_top_bottom_and_release_returns_to_middle() -> void:
	var t := _throttle()
	watch_signals(t)
	var start := t.handle_center(0.0)
	_touch(0, start, true)
	assert_signal_emitted(t, "grabbed", "click on press")
	assert_eq(t.click_sfx, ContentDB.scene_sfx("drive", "lever"))
	assert_almost_eq(t.notch, 0.0, 0.01)
	_drag(0, start - Vector2(0.0, 1000.0))
	assert_almost_eq(t.notch, 1.0, 0.001)
	_drag(0, start - Vector2(0.0, Throttle.TRAVEL * 0.5))
	assert_almost_eq(t.notch, 0.5, 0.01)
	_drag(0, start + Vector2(0.0, 1000.0))
	assert_almost_eq(t.notch, -1.0, 0.001)
	_touch(0, start + Vector2(0.0, 1000.0), false)
	assert_eq(t.notch, 0.0)
	assert_false(t.is_held())
	t._process(1.0)
	assert_almost_eq(t.shown_notch, 0.0, 0.001, "handle springs back to the middle")


func test_press_on_slot_moves_handle_to_finger() -> void:
	var t := _throttle()
	_touch(0, t.handle_center(1.0), true)
	assert_almost_eq(t.notch, 1.0, 0.01)
	_touch(0, t.handle_center(1.0), false)


func test_second_finger_is_ignored() -> void:
	var t := _throttle()
	var start := t.handle_center(0.0)
	_touch(0, start, true)
	_drag(0, start - Vector2(0.0, 1000.0))
	_touch(1, t.handle_center(-1.0), true)
	_drag(1, t.handle_center(-1.0) + Vector2(0.0, 50.0))
	assert_almost_eq(t.notch, 1.0, 0.001)
	_touch(1, t.handle_center(-1.0), false)
	assert_true(t.is_held())
	assert_almost_eq(t.notch, 1.0, 0.001)
	_touch(0, start, false)
	assert_eq(t.notch, 0.0)


func test_throttle_press_does_not_pick_hotspots() -> void:
	var router: TapRouter = _scene.router()
	router.clock = func() -> int: return _clock[0]
	var resolved := [0]
	router.tap_resolved.connect(func(_p: Vector2, _h: String, _n: String, _px: float, _f: int, _e: float) -> void: resolved[0] += 1)
	_touch(0, _throttle().handle_center(0.0), true)
	await wait_physics_frames(2)
	assert_eq(resolved[0], 0, "press on throttle stays with the throttle")
	_touch(0, _throttle().handle_center(0.0), false)
	_clock[0] += 1000
	_touch(1, Vector2(400.0, 900.0), true)
	await wait_physics_frames(2)
	assert_eq(resolved[0], 1, "press elsewhere still reaches the tap router")
	var touch_log := _scene.get_node("TouchLog") as TouchLog
	assert_eq(touch_log.scene_id, "drive")
	assert_eq(touch_log.entries.size(), 1, "throttle presses are not touch-log taps")
	assert_eq(touch_log.entries[0]["finger"], 1)


func test_notch_maps_to_speed() -> void:
	var v := 0.0
	for i: int in 60:
		v = DrivePhysics.next_speed(v, 1.0, DT)
	assert_almost_eq(v, DrivePhysics.ACCEL, 0.01, "full throttle for 1 s")
	var half := 0.0
	for i: int in 60:
		half = DrivePhysics.next_speed(half, 0.5, DT)
	assert_almost_eq(half, DrivePhysics.ACCEL * 0.5, 0.01)
	var coast := DrivePhysics.next_speed(5.0, 0.0, 1.0)
	assert_almost_eq(coast, 5.0 - DrivePhysics.COAST, 0.001, "coasting slows down a little")
	var brake := DrivePhysics.next_speed(5.0, -1.0, 1.0)
	assert_almost_eq(brake, 5.0 - DrivePhysics.BRAKE, 0.001)
	assert_eq(DrivePhysics.next_speed(0.5, -1.0, 1.0), 0.0, "never rolls backwards")
	var top := 0.0
	for i: int in 3000:
		top = DrivePhysics.next_speed(top, 1.0, DT)
	assert_eq(top, DrivePhysics.MAX_SPEED)


func test_full_throttle_moves_train_and_caps_speed() -> void:
	var s0: float = _scene.follower().s
	_throttle().notch = 1.0
	_run(1.0)
	assert_gt(_scene.follower().speed, 1.0)
	assert_ne(_scene.follower().s, s0)
	_throttle().notch = 1.0
	_run(10.0)
	assert_lte(_scene.follower().speed, DrivePhysics.MAX_SPEED + 0.001)


func test_one_round_drive_stop_open_close_and_go_again() -> void:
	var f: TrainFollower = _scene.follower()
	assert_eq(_scene.target_station(), 1)
	var marker: Node3D = _scene.marker()
	assert_false(marker.visible, "no marker far from the station")
	_throttle().notch = 1.0
	_run(30.0, func() -> bool: return _scene.signed_distance(1) <= DrivePhysics.MAX_SPEED + _scene.ANNOUNCE_DIST * 0.5)
	assert_true(_voice_is("drive_next_people_square"), "announces next station")
	assert_true(marker.visible, "stop marker shows")
	assert_almost_eq(marker.global_position.distance_to(_scene.get_node("Track").position_at(_scene.stop_s(1) + _scene.MARKER_AHEAD)), 0.0, 0.01)
	_drive_to_next_station()
	assert_eq(_phase(), _scene.Phase.DWELL)
	assert_almost_eq(f.s, _scene.stop_s(1), STOP_TOLERANCE)
	assert_true(_voice_is("drive_arrive_people_square"))
	assert_eq(PlayLog.last("dock_open")["detail"], {"station": "people_square"})
	assert_false(marker.visible)
	_run(1.5)
	var layout := TrainBuilder.layout(_scene.vehicle)
	var open := TrainBuilder.door_leaf_x(layout, 1.0)
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car2/Door1")), open, 0.001)
	assert_almost_eq(_leaf_x(_scene.screen_doors(1).get_node("Unit1")), open, 0.001)
	assert_almost_eq(_leaf_x(_scene.screen_doors(0).get_node("Unit1")), TrainBuilder.door_leaf_x(layout, 0.0), 0.001, "other stations stay shut")
	_run(20.0, func() -> bool: return _phase() == _scene.Phase.RUNNING)
	assert_eq(_phase(), _scene.Phase.RUNNING)
	assert_true(_voice_is("drive_go"))
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car2/Door1")), TrainBuilder.door_leaf_x(layout, 0.0), 0.001)
	_run(1.0)
	assert_eq(_phase(), _scene.Phase.RUNNING, "does not dock again at the same station")
	assert_eq(_scene.target_station(), 2)
	_throttle().notch = 1.0
	_run(2.0)
	assert_gt(f.speed, 1.0, "drives off again")
	assert_eq(_phase(), _scene.Phase.RUNNING)


func test_running_through_a_station_does_not_get_stuck() -> void:
	_throttle().notch = 1.0
	var docked := [false]
	_run(40.0, func() -> bool:
		docked[0] = docked[0] or _phase() != _scene.Phase.RUNNING
		return _scene.target_station() == 2 and _scene.signed_distance(1) < -10.0)
	assert_false(docked[0], "full speed passes the station")
	assert_eq(_scene.target_station(), 2)
	assert_eq(PlayLog.last("overshoot")["detail"], {"station": "people_square"})
	_drive_to_next_station()
	assert_eq(_phase(), _scene.Phase.DWELL)
	assert_almost_eq(_scene.follower().s, _scene.stop_s(2), STOP_TOLERANCE)


func test_small_overshoot_slides_back_to_stop() -> void:
	var f: TrainFollower = _scene.follower()
	f.s = _scene.stop_s(1) + 3.0
	f.speed = 0.5
	var start: float = f.s
	var far := [0.0]
	var t := [0.0]
	_run(6.0, func() -> bool:
		far[0] = maxf(far[0], absf(f.s - start))
		t[0] += DT
		return _phase() == _scene.Phase.DWELL)
	assert_eq(_phase(), _scene.Phase.DWELL)
	assert_lt(t[0], 4.5)
	assert_lt(far[0], 10.0, "never loops the whole track")
	assert_almost_eq(f.s, _scene.stop_s(1), STOP_TOLERANCE)


func test_stopping_short_inside_platform_snaps_forward() -> void:
	var f: TrainFollower = _scene.follower()
	f.s = _scene.stop_s(1) - 10.0
	f.speed = 0.0
	_run(6.0, func() -> bool: return _phase() == _scene.Phase.DWELL)
	assert_eq(_phase(), _scene.Phase.DWELL)
	assert_almost_eq(f.s, _scene.stop_s(1), STOP_TOLERANCE)


func test_stopping_far_from_station_keeps_doors_shut() -> void:
	var f: TrainFollower = _scene.follower()
	f.s = _scene.stop_s(1) - 35.0
	f.speed = 0.0
	_run(3.0)
	assert_eq(_phase(), _scene.Phase.RUNNING)
	assert_eq(_scene.doors_open_amount(), 0.0)


func test_screen_doors_line_up_with_train_doors() -> void:
	for i: int in _scene.station_count():
		_scene.skip_to_dwell(i)
		var station := _scene.get_node("Station%d" % (i + 1)) as Node3D
		for unit: Node in _scene.screen_doors(i).get_children():
			if not unit.has_node("Left"):
				continue
			var x := (unit as Node3D).position.x
			var nearest := INF
			for car: Node in _scene.get_node("Train").get_children():
				for door: Node in car.get_children():
					if door.name.begins_with("Door"):
						nearest = minf(nearest, absf(station.to_local((door as Node3D).global_position).x - x))
			assert_lt(nearest, DOOR_ALIGN, "station %d %s" % [i + 1, unit.name])


func test_station_signs_show_names_from_content() -> void:
	var stations := ContentDB.stations("drive")
	assert_eq(_scene.station_count(), stations.size())
	for i: int in stations.size():
		var label := _scene.get_node("Station%d/StationSign/Name" % (i + 1)) as Label3D
		assert_eq(label.text, str(stations[i]["name_zh"]))


func test_acceleration_tilts_body_and_speed_raises_engine_pitch() -> void:
	_throttle().notch = 1.0
	_run(1.5)
	var car := _scene.get_node("Train/Car1") as Node3D
	assert_gt(car.global_basis.x.normalized().y, 0.002, "nose lifts a little while speeding up")
	var sound := _scene.get_node("RunSound") as AudioStreamPlayer
	var slow := sound.pitch_scale
	_run(3.0)
	assert_gt(sound.pitch_scale, slow)
	var on_track := (_scene.get_node("Track") as TrackPath).position_at(_scene.follower().s)
	assert_almost_eq(car.global_position.distance_to(on_track), 0.0, 0.01, "still on the track")


func test_vehicle_comes_from_setting_or_falls_back_to_line_1() -> void:
	assert_eq(str(_scene.vehicle["id"]), "sh_01A05")
	SaveStore.set_setting("drive_vehicle", "sh_02A05")
	var other := await _instance()
	assert_eq(str(other.vehicle["id"]), "sh_02A05")
	SaveStore.set_setting("drive_vehicle", "no_such_train")
	var fallback := await _instance()
	assert_eq(str(fallback.vehicle["id"]), "sh_01A05")


## 孩子常见的开法：满速开到停车位才拉满刹车。冲过去不到刹车距离加反应余量，照样吸附开门。
func test_late_full_brake_at_stop_point_still_docks() -> void:
	var f: TrainFollower = _scene.follower()
	f.s = _scene.stop_s(1) - 40.0
	f.speed = DrivePhysics.MAX_SPEED
	_throttle().notch = 1.0
	_run(10.0, func() -> bool: return _scene.signed_distance(1) <= 0.0)
	assert_almost_eq(f.speed, DrivePhysics.MAX_SPEED, 0.01)
	_throttle().notch = -1.0
	_run(10.0, func() -> bool: return _phase() == _scene.Phase.DWELL)
	assert_eq(_phase(), _scene.Phase.DWELL)
	assert_almost_eq(f.s, _scene.stop_s(1), STOP_TOLERANCE)


func test_wheels_turn_while_docking() -> void:
	var f: TrainFollower = _scene.follower()
	f.s = _scene.stop_s(1) - 8.0
	f.speed = 0.5
	var wheel := _scene.get_node("Train/Car1/Wheels").get_child(0) as Node3D
	_scene.advance(DT)
	assert_eq(_phase(), _scene.Phase.DOCKING)
	var before := wheel.rotation.z
	_run(0.5)
	assert_ne(wheel.rotation.z, before)


## 辅助速度：满速进 30 米辅助区，马上开始匀减速，正好停在停车位附近；停着进辅助区，自己开到停车位，不停在半路。
func test_assist_speed_stops_at_the_stop_point_from_any_speed() -> void:
	for start: float in [DrivePhysics.MAX_SPEED, 3.0, 0.0]:
		var v := start
		var d := 30.0
		var t := 0.0
		while t < 60.0 and not (v <= 0.0 and t > 0.1):
			v = DrivePhysics.assist_speed(v, d, DT)
			assert_lte(v, sqrt(2.0 * DrivePhysics.BRAKE * maxf(d, 0.0)) + 0.01, "never faster than full brake can stop")
			if start >= DrivePhysics.ASSIST_CRUISE and v > 0.0:
				assert_lte(v, start, "slows down as soon as assist takes over")
			d -= v * DT
			t += DT
		assert_almost_eq(d, 0.0, 0.2, "from %.1f m/s" % start)


func _drive_with(mode: String, seconds: float) -> int:
	var opened := [0]
	var last := [_phase()]
	var t := 0.0
	while t < seconds:
		var target: int = _scene.target_station()
		var d: float = _scene.signed_distance(target) if target >= 0 else INF
		var near: bool = d > 0.0 and d <= float(_scene.ANNOUNCE_DIST)
		_throttle().notch = 1.0 if not near or mode == "full" else (0.0 if mode == "release" else -1.0)
		_scene.advance(DT)
		if _phase() == _scene.Phase.DWELL and last[0] != _scene.Phase.DWELL:
			opened[0] += 1
		last[0] = _phase()
		t += DT
	return opened[0]


func test_release_or_brake_on_announce_docks_with_assist() -> void:
	assert_true(_scene.assist_on, "assist defaults to on")
	assert_gt(_drive_with("release", 60.0), 0, "release on announce")
	_scene.start_at(0)
	assert_gt(_drive_with("brake", 60.0), 0, "full brake on announce")
	_scene.start_at(0)
	assert_eq(_drive_with("full", 60.0), 0, "full throttle still runs through")


func test_assist_off_in_save_keeps_the_old_behavior() -> void:
	SaveStore.set_setting(_scene.ASSIST_SETTING, false)
	_scene.queue_free()
	_scene = await _instance()
	SaveStore.set_setting(_scene.ASSIST_SETTING, true)
	assert_false(_scene.assist_on)
	assert_eq(_drive_with("release", 60.0), 0, "coasting from full speed runs past")


func test_idle_lever_blinks_and_says_push() -> void:
	VoiceQueue.stop()
	_run(1.0)
	assert_true(_throttle().hint, "arrow blinks while waiting")
	_run(float(_scene.assist["idle_hint"]) + 0.2)
	assert_true(_voice_is("drive_hint_push"))
	_throttle().notch = 1.0
	_run(1.0)
	assert_false(_throttle().hint, "no blink while moving")


func test_after_two_overshoots_the_announcement_adds_release_hint() -> void:
	_throttle().notch = 1.0
	_run(120.0, func() -> bool: return _scene._after_voice == "drive_hint_release")
	assert_gte(_scene._passes, int(_scene.assist["hint_after_pass"]))
	assert_true(_voice_is("drive_next_" + str(ContentDB.stations("drive")[_scene.target_station()]["id"])), "station first")
	_scene.advance(DT)
	assert_false(_voice_is("drive_hint_release"), "waits for the station name to finish")
	VoiceQueue.stop()
	_scene.advance(DT)
	assert_true(_voice_is("drive_hint_release"))
