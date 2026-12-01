extends GutTest

const SCENE := "res://scenes/train_explode/train_explode.tscn"
const PARTS: Array[String] = ["train_head", "cab", "headlight", "pantograph", "aircon", "door", "window", "belt", "wheel", "bogie", "coupler"]
const EDGE_MARGIN := 80.0
const MIN_HIT_PX := 110.0
const MAX_AIM_SHIFT_PX := 60.0
const MIN_SHARE := 0.3

var _scene: Node3D


func before_each() -> void:
	_scene = (load(SCENE) as PackedScene).instantiate()
	add_child_autofree(_scene)
	_scene.set_process(false)
	await wait_physics_frames(2)


func after_each() -> void:
	VoiceQueue.stop()


func _router() -> TapRouter:
	return _scene.router()


func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()


func _exploded(index: int) -> void:
	_scene.load_vehicle(index)
	_scene.skip_explode()
	await wait_physics_frames(2)


func _projected_rect(hotspot: Hotspot) -> Rect2:
	var shape := hotspot.get_child(0) as CollisionShape3D
	var half := hotspot.box_size() * 0.5
	var rect := Rect2(_camera().unproject_position(shape.global_transform * -half), Vector2.ZERO)
	for i: int in 8:
		var corner := Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
		rect = rect.expand(_camera().unproject_position(shape.global_transform * corner))
	return rect


func _touch(view_pos: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = true
	event.position = get_viewport().get_screen_transform() * view_pos
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventScreenTouch
	release.pressed = false
	Input.parse_input_event(release)


func _sorted(ids: Array) -> Array:
	var copy := ids.duplicate()
	copy.sort()
	return copy


func test_scene_uses_eleven_parts_and_platform_keeps_its_six() -> void:
	var rows := ContentDB.hotspots_for("train_explode", "metro")
	assert_eq(_sorted(rows.map(func(r: Dictionary) -> String: return str(r["id"]))), _sorted(PARTS))
	assert_between(rows.size(), 10, 15)
	for row: Dictionary in rows:
		assert_eq((row["layers"] as Array).size(), 3, str(row["id"]))
	var platform_ids := ContentDB.hotspots_for("platform", "metro").map(func(r: Dictionary) -> String: return str(r["id"]))
	for id: String in ["cab", "window", "belt", "aircon", "coupler", "bogie"]:
		assert_false(platform_ids.has(id), id)
	assert_true(platform_ids.has("driver"))


func test_every_v1_train_binds_all_parts_with_animations() -> void:
	for i: int in _scene.vehicle_count():
		_scene.load_vehicle(i)
		var vid := str(_scene.vehicle["id"])
		assert_eq(_sorted(Array(_router().bound_ids())), _sorted(PARTS), vid)
		await wait_process_frames(1)
		var rows := ContentDB.hotspots_for("train_explode", str(_scene.vehicle["hotspot_set"]))
		assert_eq(HotspotBinder.missing_anims(_scene, rows), PackedStringArray(), vid)


func test_explode_moves_parts_apart() -> void:
	var car1 := _scene.get_node("Train/Car1")
	var roof := (car1.get_node("Roof") as Node3D).position
	var head := (car1.get_node("Head") as Node3D).position
	var wheels := (car1.get_node("Wheels") as Node3D).position
	var coupler := (car1.get_node("Coupler") as Node3D).position
	var cab := (car1.get_node("Cab") as Node3D).position
	_scene.skip_explode()
	assert_gt((car1.get_node("Roof") as Node3D).position.y, roof.y + 0.5)
	assert_gt((car1.get_node("Pantograph") as Node3D).position.y, roof.y + 0.5)
	assert_gt((car1.get_node("Head") as Node3D).position.x, head.x + 0.4)
	assert_lt((car1.get_node("Wheels") as Node3D).position.y, wheels.y - 0.5)
	assert_lt((car1.get_node("Coupler") as Node3D).position.x, coupler.x - 0.4)
	assert_gt((car1.get_node("Cab") as Node3D).position.y, cab.y + 1.0)


func test_parts_bob_gently_after_explode() -> void:
	_scene.advance(3.0)
	var roof := _scene.get_node("Train/Car1/Roof") as Node3D
	var lowest := INF
	var highest := -INF
	for i: int in 200:
		_scene.advance(1.0 / 60.0)
		lowest = minf(lowest, roof.position.y)
		highest = maxf(highest, roof.position.y)
	assert_gt(highest - lowest, 0.02, "moves")
	assert_lt(highest - lowest, 0.1, "not too much")


## 斜看车厢时，车窗的投影中心可能落在前面的车门上；瞄准点（TapRouter.aim）要点得中自己，且离中心不远。
func test_each_hotspot_can_be_aimed_at() -> void:
	for i: int in _scene.vehicle_count():
		await _exploded(i)
		var vid := str(_scene.vehicle["id"])
		for id: String in _router().bound_ids():
			var at := _router().aim(id)
			assert_ne(at, Vector2.INF, "%s %s" % [vid, id])
			if at == Vector2.INF:
				continue
			var picked := _router().pick(at)
			assert_eq(picked.hotspot_id if picked != null else "", id, "%s %s" % [vid, id])
			assert_lt(at.distance_to(_camera().unproject_position(_router().hotspot(id).center())), MAX_AIM_SHIFT_PX, "%s %s" % [vid, id])


## 每扇车门都点得中「车门」：门板上避开腰带的一点（门的上半段）。
func test_every_door_is_the_door_hotspot() -> void:
	for i: int in _scene.vehicle_count():
		await _exploded(i)
		var vid := str(_scene.vehicle["id"])
		var doors := HotspotBinder.match_nodes(_scene, "Train/Car*/Door*")
		assert_gt(doors.size(), 1, vid)
		for door: Node3D in doors:
			var upper := door.global_transform * Vector3(0.0, TrainBuilder.DOOR_HEIGHT * 0.3, 0.02)
			var picked := _router().pick(_camera().unproject_position(upper))
			assert_eq(picked.hotspot_id if picked != null else "", "door", "%s %s" % [vid, door.name])


## 拆开后腰带飘在车门前面：在第 2 扇以后的车门前点腰带，点中的是腰带，不是后面的车门。
## 第 1 扇门是车门热点的主点击区（最小边长 1 米），比腰带靠前，那里仍是车门。
func test_belt_floats_in_front_of_doors() -> void:
	for i: int in _scene.vehicle_count():
		await _exploded(i)
		var vid := str(_scene.vehicle["id"])
		var stripe := _scene.get_node("Train/Car1/Stripe") as MeshInstance3D
		var front_z := stripe.get_aabb().end.z
		var doors := HotspotBinder.match_nodes(_scene, "Train/Car1/Door*")
		assert_gt(doors.size(), 2, vid)
		for door: Node3D in doors:
			if door.name == "Door1":
				continue
			var local := stripe.global_transform.affine_inverse() * door.global_position
			var point := stripe.global_transform * Vector3(local.x, 0.0, front_z)
			var picked := _router().pick(_camera().unproject_position(point))
			assert_eq(picked.hotspot_id if picked != null else "", "belt", "%s %s" % [vid, door.name])


## 点击区投影离屏幕边缘 ≥80 像素，不压到下方线路按钮排，中心不落在回首页按钮里。
func test_hotspots_keep_off_edges_buttons_and_home_button() -> void:
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var home := _scene.get_node("HomeButton") as HomeButton
	var row: Rect2 = _scene.buttons().row_rect()
	for i: int in _scene.vehicle_count():
		await _exploded(i)
		var vid := str(_scene.vehicle["id"])
		for id: String in _router().bound_ids():
			var rect := _projected_rect(_router().hotspot(id))
			assert_true(safe.encloses(rect), "%s %s %s" % [vid, id, rect])
			assert_false(rect.intersects(row), "%s %s over line buttons" % [vid, id])
			assert_false(home.hits(_camera().unproject_position(_router().hotspot(id).center())), "%s %s under home button" % [vid, id])


func test_hit_areas_are_big_enough_for_small_fingers() -> void:
	for i: int in _scene.vehicle_count():
		await _exploded(i)
		var vid := str(_scene.vehicle["id"])
		for id: String in _router().bound_ids():
			var size := _projected_rect(_router().hotspot(id)).size
			assert_gte(minf(size.x, size.y), MIN_HIT_PX, "%s %s %s" % [vid, id, size])


func test_each_hotspot_owns_enough_of_its_area() -> void:
	const STEPS := 5
	for i: int in [0, 5, 9]:
		await _exploded(i)
		var vid := str(_scene.vehicle["id"])
		for id: String in _router().bound_ids():
			var hotspot := _router().hotspot(id)
			var shape := hotspot.get_child(0) as CollisionShape3D
			var half := hotspot.box_size() * 0.3
			var hits := 0
			var total := 0
			for a: int in STEPS:
				for b: int in STEPS:
					for c: int in STEPS:
						var t := Vector3(a, b, c) / float(STEPS - 1) * 2.0 - Vector3.ONE
						var picked := _router().pick(_camera().unproject_position(shape.global_transform * (t * half)))
						total += 1
						if picked != null and picked.hotspot_id == id:
							hits += 1
			var share := float(hits) / float(total)
			assert_gt(share, MIN_SHARE, "%s %s owns %.0f%%" % [vid, id, share * 100.0])


func test_line_buttons_sit_above_bottom_edge_and_are_big() -> void:
	var buttons: LineButtons = _scene.buttons()
	var view := get_viewport().get_visible_rect().size
	assert_eq(buttons.colors.size(), _scene.vehicle_count())
	var row := buttons.row_rect()
	assert_lte(row.end.y, view.y - EDGE_MARGIN)
	assert_gte(row.position.x, EDGE_MARGIN)
	assert_lte(row.end.x, view.x - EDGE_MARGIN)
	assert_gte(LineButtons.HIT_SIZE, 120.0)
	assert_gte(buttons.pitch(), 120.0, "each dot owns a cell at least 120 px wide")
	assert_gte(buttons.pitch() - LineButtons.DIAMETER, LineButtons.MIN_GAP)
	assert_gte(LineButtons.MIN_GAP, 24.0)
	for i: int in _scene.vehicle_count():
		var vehicle: Dictionary = ContentDB.vehicles_in_release("v1")[i]
		var line: Dictionary = ContentDB.lines[str(vehicle["line_id"])]
		assert_eq(buttons.colors[i], Color.html(str(line["color"])))
		assert_eq(buttons.numbers[i], str(int(line["number"])))


func test_pressing_line_button_swaps_train_and_says_line() -> void:
	var router := _router()
	var resolved := [0]
	router.tap_resolved.connect(func(_p: Vector2, _h: String, _n: String, _d: float, _f: int, _e: float) -> void: resolved[0] += 1)
	var players_before := _scene.find_children("Anim_*", "AnimationPlayer", false, false).size()
	var target := 5
	_touch(_scene.buttons().center(target))
	await wait_physics_frames(2)
	assert_eq(_scene.vehicle_index(), target)
	var vehicle: Dictionary = ContentDB.vehicles_in_release("v1")[target]
	assert_eq(str(_scene.vehicle["id"]), str(vehicle["id"]))
	assert_eq(_scene.buttons().selected, target)
	var line: Dictionary = ContentDB.lines[str(vehicle["line_id"])]
	var stripe := _scene.get_node("Train/Car1/Stripe") as MeshInstance3D
	assert_eq((stripe.material_override as StandardMaterial3D).albedo_color, Color.html(str(line["color"])))
	assert_eq(VoiceQueue.current_stream().resource_path, "res://assets/" + ContentDB.voice("sign_" + str(line["id"])))
	assert_eq(resolved[0], 0, "button press does not reach hotspots")
	assert_eq(_scene.find_children("Anim_*", "AnimationPlayer", false, false).size(), players_before, "old players dropped")
	assert_lt(_scene.explode_time, 0.5, "explodes again")


func test_hotspots_hit_after_button_swap() -> void:
	_touch(_scene.buttons().center(9))
	await wait_physics_frames(2)
	assert_eq(_scene.vehicle_index(), 9)
	_scene.skip_explode()
	await wait_physics_frames(2)
	assert_eq(_sorted(Array(_router().bound_ids())), _sorted(PARTS))
	for id: String in _router().bound_ids():
		var picked := _router().pick(_camera().unproject_position(_router().hotspot(id).center()))
		assert_eq(picked.hotspot_id if picked != null else "", id, id)


func test_tap_part_plays_its_layers() -> void:
	await _exploded(0)
	var router := _router()
	var clock := [500000]
	router.clock = func() -> int: return clock[0]
	var screen := _camera().unproject_position(router.hotspot("coupler").center())
	router.press(screen)
	await wait_physics_frames(2)
	assert_eq(VoiceQueue.current_stream().resource_path, "res://assets/voice/coupler_1.ogg")
	clock[0] += 1000
	router.press(screen)
	await wait_physics_frames(2)
	await wait_seconds(0.3)
	var knuckle := _scene.get_node("Train/Car1/Coupler/Knuckle") as Node3D
	assert_lt(knuckle.position.x, -TrainBuilder.COUPLER_LENGTH - 0.05, "coupler pushes out")


func test_miss_spawns_ripple() -> void:
	await _exploded(0)
	var router := _router()
	router.clock = func() -> int: return 300000
	router.press(Vector2(1320.0, 800.0))
	await wait_physics_frames(2)
	assert_eq((_scene.get_node("TapRipple") as TapRipple).ripples.size(), 1)
