extends GutTest

const PLATFORM_SCENE := "res://scenes/platform/platform.tscn"
const SCENE_HOTSPOTS := 8
const SET_HOTSPOTS := 5
const EDGE_MARGIN := 80.0
const MIN_HIT_PX := 110.0
const DRIVER_MIN_HIT_PX := 100.0
const STOP_TOLERANCE := 0.05
const DT := 1.0 / 60.0

var _scene: Node3D


func before_each() -> void:
	_scene = (load(PLATFORM_SCENE) as PackedScene).instantiate()
	add_child_autofree(_scene)
	_scene.set_process(false)
	await wait_physics_frames(2)


func after_each() -> void:
	VoiceQueue.stop()


func _router() -> TapRouter:
	return _scene.router()


func _run_until_dwell(limit := 40.0) -> void:
	var t := 0.0
	while not _scene.is_dwelling() and t < limit:
		_scene.advance(DT)
		t += DT


func _dwell(index: int) -> void:
	_scene.load_vehicle(index)
	_scene.skip_to_dwell()
	await wait_physics_frames(2)


func _projected_rect(hotspot: Hotspot) -> Rect2:
	var camera := get_viewport().get_camera_3d()
	var shape := hotspot.get_child(0) as CollisionShape3D
	var half := hotspot.box_size() * 0.5
	var rect := Rect2(camera.unproject_position(shape.global_transform * -half), Vector2.ZERO)
	for i: int in 8:
		var corner := Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
		rect = rect.expand(camera.unproject_position(shape.global_transform * corner))
	return rect


func _leaf_x(door: Node) -> float:
	return (door.get_node("Right") as Node3D).position.x


func test_platform_has_twelve_to_fifteen_hotspots() -> void:
	assert_eq(ContentDB.hotspots_in_scene("platform").size(), SCENE_HOTSPOTS)
	var rows := ContentDB.hotspots_for("platform", "metro")
	assert_eq(rows.size(), SCENE_HOTSPOTS + SET_HOTSPOTS)
	assert_between(rows.size(), 12, 15)
	for row: Dictionary in rows:
		assert_eq((row["layers"] as Array).size(), 3, str(row["id"]))


func test_train_arrives_and_stops_at_platform() -> void:
	var car1 := _scene.get_node("Train/Car1") as Node3D
	var stop_point: Vector3 = _scene.STOP_POINT
	assert_gt(car1.global_position.x, stop_point.x + 20.0, "starts off screen")
	_run_until_dwell()
	assert_true(_scene.is_dwelling())
	assert_almost_eq(car1.global_position.x, stop_point.x, STOP_TOLERANCE)
	assert_almost_eq(_scene.follower().s, _scene.stop_s(), STOP_TOLERANCE)


func test_doors_and_screen_doors_open_together_at_stop() -> void:
	_run_until_dwell()
	var layout := TrainBuilder.layout(_scene.vehicle)
	var closed := TrainBuilder.door_leaf_x(layout, 0.0)
	var open := TrainBuilder.door_leaf_x(layout, 1.0)
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car2/Door1")), closed, 0.001)
	for i: int in 90:
		_scene.advance(DT)
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car2/Door1")), open, 0.001)
	assert_almost_eq(_leaf_x(_scene.get_node("Platform/ScreenDoors/Unit1")), open, 0.001)


func test_screen_doors_line_up_with_train_doors() -> void:
	await _dwell(0)
	var unit := _scene.get_node("Platform/ScreenDoors/Unit1") as Node3D
	var nearest := INF
	for car: Node in _scene.get_node("Train").get_children():
		for door: Node in car.get_children():
			if door.name.begins_with("Door"):
				nearest = minf(nearest, absf((door as Node3D).global_position.x - unit.global_position.x))
	assert_lt(nearest, 0.01)


func test_train_leaves_and_next_line_arrives() -> void:
	var first := str(_scene.vehicle["id"])
	var sign_color := ((_scene.get_node("Platform/StationSign/Disc") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color
	_run_until_dwell()
	var t := 0.0
	while str(_scene.vehicle["id"]) == first and t < 60.0:
		_scene.advance(DT)
		t += DT
	assert_ne(str(_scene.vehicle["id"]), first)
	assert_false(_scene.is_dwelling(), "arrives again from off screen")
	var line: Dictionary = ContentDB.lines[str(_scene.vehicle["line_id"])]
	var disc := (_scene.get_node("Platform/StationSign/Disc") as MeshInstance3D).material_override as StandardMaterial3D
	assert_eq(disc.albedo_color, Color.html(str(line["color"])))
	assert_ne(disc.albedo_color, sign_color)
	assert_eq((_scene.get_node("Platform/StationSign/Number") as Label3D).text, str(int(line["number"])))


func test_every_v1_train_binds_its_hotspots() -> void:
	for i: int in _scene.vehicle_count():
		_scene.load_vehicle(i)
		var vehicle: Dictionary = _scene.vehicle
		var ids := _router().bound_ids()
		var expected := SCENE_HOTSPOTS + SET_HOTSPOTS - (1 if bool(vehicle["driverless"]) else 0)
		assert_eq(ids.size(), expected, str(vehicle["id"]))
		assert_eq(ids.has("driver"), not bool(vehicle["driverless"]), str(vehicle["id"]))


func test_each_hotspot_center_hits_itself_at_stop() -> void:
	var camera := get_viewport().get_camera_3d()
	for i: int in _scene.vehicle_count():
		await _dwell(i)
		var vid := str(_scene.vehicle["id"])
		for id: String in _router().bound_ids():
			var picked := _router().pick(camera.unproject_position(_router().hotspot(id).center()))
			assert_eq(picked.hotspot_id if picked != null else "", id, "%s %s" % [vid, id])


func test_hotspots_keep_off_edges_and_home_button() -> void:
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var button := _scene.get_node("HomeButton") as HomeButton
	var camera := get_viewport().get_camera_3d()
	for i: int in _scene.vehicle_count():
		await _dwell(i)
		var vid := str(_scene.vehicle["id"])
		for id: String in _router().bound_ids():
			var rect := _projected_rect(_router().hotspot(id))
			assert_true(safe.encloses(rect), "%s %s %s" % [vid, id, rect])
			assert_false(button.hits(camera.unproject_position(_router().hotspot(id).center())), "%s %s center under home button" % [vid, id])


## 停站时每个热点点击区在屏幕上的投影包围盒，宽高都不小于 MIN_HIT_PX。
## 司机头像长在车头侧面，点击区再大就会盖住车头中心，下限单独放宽到 DRIVER_MIN_HIT_PX。
func test_hit_areas_are_big_enough_for_small_fingers() -> void:
	for i: int in _scene.vehicle_count():
		await _dwell(i)
		var vid := str(_scene.vehicle["id"])
		for id: String in _router().bound_ids():
			var size := _projected_rect(_router().hotspot(id)).size
			var floor_px := DRIVER_MIN_HIT_PX if id == "driver" else MIN_HIT_PX
			assert_gte(minf(size.x, size.y), floor_px, "%s %s %s" % [vid, id, size])


func test_train_hotspots_unreachable_while_away() -> void:
	_scene.load_vehicle(0)
	await wait_physics_frames(2)
	var camera := get_viewport().get_camera_3d()
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for id: String in ["train_head", "door", "wheel"]:
		assert_false(screen.has_point(camera.unproject_position(_router().hotspot(id).center())), id)


func test_each_hotspot_owns_enough_of_its_area() -> void:
	const STEPS := 5
	const MIN_SHARE := 0.3
	await _dwell(0)
	var camera := get_viewport().get_camera_3d()
	for id: String in _router().bound_ids():
		var hotspot := _router().hotspot(id)
		var shape := hotspot.get_child(0) as CollisionShape3D
		var half := hotspot.box_size() * 0.3
		var hits := 0
		var total := 0
		for i: int in STEPS:
			for j: int in STEPS:
				for k: int in STEPS:
					var t := Vector3(i, j, k) / float(STEPS - 1) * 2.0 - Vector3.ONE
					var picked := _router().pick(camera.unproject_position(shape.global_transform * (t * half)))
					total += 1
					if picked != null and picked.hotspot_id == id:
						hits += 1
		var share := float(hits) / float(total)
		assert_gt(share, MIN_SHARE, "%s owns %.0f%% of its area" % [id, share * 100.0])


func test_tapping_station_sign_twice_says_current_line() -> void:
	await _dwell(3)
	var router := _router()
	var clock := [200000]
	router.clock = func() -> int: return clock[0]
	var screen := get_viewport().get_camera_3d().unproject_position(router.hotspot("station_sign").center())
	router.press(screen)
	await wait_physics_frames(2)
	clock[0] += 1000
	router.press(screen)
	await wait_physics_frames(2)
	var expected := ContentDB.voice("sign_" + str(_scene.vehicle["line_id"]))
	assert_eq(VoiceQueue.current_stream().resource_path, "res://assets/" + expected)


func test_tapping_door_during_stop_keeps_doors_open() -> void:
	_run_until_dwell()
	for i: int in 90:
		_scene.advance(DT)
	LayerPlayer.play(_scene, {"anim": "doors_open"})
	await wait_seconds(2.9)
	var open := TrainBuilder.door_leaf_x(TrainBuilder.layout(_scene.vehicle), 1.0)
	_scene.advance(DT)
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car2/Door1")), open, 0.001)


func test_miss_spawns_ripple() -> void:
	var router := _router()
	router.clock = func() -> int: return 300000
	router.press(Vector2(120.0, 1000.0))
	await wait_physics_frames(2)
	assert_eq((_scene.get_node("TapRipple") as TapRipple).ripples.size(), 1)


func test_tap_writes_touch_log() -> void:
	await _dwell(0)
	var touch_log := _scene.get_node("TouchLog") as TouchLog
	touch_log.log_path = "user://test_touch_log.csv"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(touch_log.log_path))
	var router := _router()
	router.clock = func() -> int: return 100000
	var screen := get_viewport().get_camera_3d().unproject_position(router.hotspot("passenger").center())
	router.press(screen + Vector2(3.0, 0.0), 1)
	await wait_physics_frames(2)
	assert_eq(touch_log.entries.size(), 1)
	var entry: Dictionary = touch_log.entries[0]
	assert_eq(entry["hit_id"], "passenger")
	assert_eq(entry["nearest_id"], "passenger")
	assert_almost_eq(float(entry["nearest_px"]), 3.0, 0.5)
	assert_eq(entry["scene"], "platform")
	assert_eq(entry["finger"], 1)
	assert_eq(entry["edge_px"], 0.0)
	# 找一个热点，它的点击区投影框外 25 像素处不在别的框里：点那里没点中，最近的是它，边缘距离约 25。
	var camera := get_viewport().get_camera_3d()
	var target := ""
	var outside := Vector2.INF
	for id: String in router.bound_ids():
		var rect := router.hotspot(id).screen_rect(camera)
		var c := rect.get_center()
		for p: Vector2 in [Vector2(rect.position.x - 25.0, c.y), Vector2(c.x, rect.end.y + 25.0), Vector2(rect.end.x + 25.0, c.y), Vector2(c.x, rect.position.y - 25.0)]:
			var near := router.nearest(p)
			if outside == Vector2.INF and near[0] == id and absf(float(near[2]) - 25.0) < 0.5:
				target = id
				outside = p
	assert_ne(outside, Vector2.INF, "some hotspot has a side clear of other hit areas")
	router.clock = func() -> int: return 200000
	router.press(outside)
	await wait_physics_frames(2)
	var miss: Dictionary = touch_log.entries[1]
	assert_eq(miss["hit_id"], "")
	assert_eq(miss["nearest_id"], target)
	assert_almost_eq(float(miss["edge_px"]), 25.0, 0.5)
	assert_gt(float(miss["nearest_px"]), float(miss["edge_px"]))
	var lines := FileAccess.get_file_as_string(touch_log.log_path).strip_edges().split("\n")
	assert_eq(lines.size(), 3)
	assert_eq(lines[0], TouchLog.CSV_HEADER)
	assert_eq(lines[1].split(",").size(), TouchLog.COLUMNS)


func test_tap_animation_opens_doors_when_closed() -> void:
	await _dwell(0)
	_scene.station_doors = 0.0
	_scene.advance(DT)
	var layout := TrainBuilder.layout(_scene.vehicle)
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car1/Door1")), TrainBuilder.door_leaf_x(layout, 0.0), 0.001)
	LayerPlayer.play(_scene, {"anim": "doors_open"})
	LayerPlayer.play(_scene, {"anim": "psd_open"})
	await wait_seconds(0.8)
	_scene.advance(DT)
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car1/Door1")), TrainBuilder.door_leaf_x(layout, 1.0), 0.001)
	assert_almost_eq(_leaf_x(_scene.get_node("Platform/ScreenDoors/Unit1")), TrainBuilder.door_leaf_x(layout, 1.0), 0.001)


func test_tap_cannot_open_doors_without_stopped_train() -> void:
	var layout := TrainBuilder.layout(_scene.vehicle)
	var closed := TrainBuilder.door_leaf_x(layout, 0.0)
	_scene.psd_tap = 1.0
	_scene.train_door_tap = 1.0
	_scene.advance(DT)
	assert_almost_eq(_leaf_x(_scene.get_node("Platform/ScreenDoors/Unit1")), closed, 0.001, "no train yet")
	assert_almost_eq(_leaf_x(_scene.get_node("Train/Car1/Door1")), closed, 0.001, "train is moving")


func test_train_waits_for_tapped_doors_to_close() -> void:
	_run_until_dwell()
	_scene.train_door_tap = 0.5
	for i: int in int((_scene.DWELL_TIME + 1.0) / DT):
		_scene.advance(DT)
	assert_true(_scene.is_dwelling(), "still open from a tap")
	_scene.train_door_tap = 0.0
	_scene.advance(DT)
	assert_false(_scene.is_dwelling())
	_scene.psd_tap = 1.0
	_scene.train_door_tap = 1.0
	_scene.advance(DT)
	var layout := TrainBuilder.layout(_scene.vehicle)
	assert_lt(_leaf_x(_scene.get_node("Train/Car1/Door1")), TrainBuilder.door_leaf_x(layout, 1.0), "closing ignores taps")
