extends GutTest

const VoiceQueueScript := preload("res://autoload/VoiceQueue.gd")
const ROWS: Array[Dictionary] = [
	{"id": "car1", "node": "Train/Car1", "layers": [{"anim": "car_a"}, {"anim": "car_b"}]},
	{"id": "pantograph", "node": "Train/Car1/Pantograph",
		"layers": [{"anim": "panto_a"}, {"anim": "panto_b"}, {"anim": "panto_c"}]},
]

var _now := 0


func _box(node_name: String, size: Vector3, pos: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = pos
	return node


func _build_lab() -> Node3D:
	var lab := Node3D.new()
	var train := Node3D.new()
	train.name = "Train"
	lab.add_child(train)
	var car := _box("Car1", Vector3(2.0, 1.0, 4.0), Vector3.ZERO)
	train.add_child(car)
	car.add_child(_box("Pantograph", Vector3(0.4, 0.2, 0.4), Vector3(0.0, 0.6, 0.0)))
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.0
	camera.position = Vector3(0.0, 10.0, 10.0)
	lab.add_child(camera)
	add_child_autofree(lab)
	camera.look_at(Vector3.ZERO)
	camera.make_current()
	return lab


func _router(lab: Node3D) -> TapRouter:
	var router := TapRouter.new()
	router.clock = func() -> int: return _now
	lab.add_child(router)
	router.setup(lab, ROWS, PackedStringArray())
	return router


func _screen_pos(lab: Node3D, path: String) -> Vector2:
	var target := lab.get_node(path) as Node3D
	return get_viewport().get_camera_3d().unproject_position(target.global_position)


func _world_to_screen(world: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(world)


func _voice_stream() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(22050)
	stream.data = data
	return stream


func _touch(pos: Vector2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = true
	event.position = pos
	return event


func test_cursor_cycles_and_resets() -> void:
	var cursor := HotspotCursor.new()
	assert_eq(cursor.advance("a", 3), 0)
	assert_eq(cursor.advance("a", 3), 1)
	assert_eq(cursor.advance("a", 3), 2)
	assert_eq(cursor.advance("a", 3), 0)
	assert_eq(cursor.advance("b", 2), 0)
	cursor.reset()
	assert_eq(cursor.advance("b", 2), 0)


func test_bind_attaches_grown_boxes() -> void:
	var lab := _build_lab()
	var bound := HotspotBinder.bind(lab, ROWS)
	assert_eq(bound.keys().size(), 2)
	var pantograph := bound["pantograph"]
	assert_eq(pantograph.get_parent(), lab.get_node("Train/Car1/Pantograph"))
	var size := pantograph.box_size()
	assert_almost_eq(size.x, 0.4 + 2.0 * Hotspot.HIT_MARGIN, 0.001)
	assert_almost_eq(size.y, 0.2 + 2.0 * Hotspot.HIT_MARGIN, 0.001)
	assert_lt(pantograph.hit_volume(), bound["car1"].hit_volume())


func test_missing_nodes_reports_bad_paths() -> void:
	var lab := _build_lab()
	var rows: Array[Dictionary] = [{"id": "ghost", "node": "Train/Car9"}]
	assert_eq(HotspotBinder.missing_nodes(lab, rows), PackedStringArray(["ghost -> Train/Car9"]))
	assert_eq(HotspotBinder.missing_nodes(lab, ROWS).size(), 0)


func test_touch_on_pantograph_triggers_first_layer() -> void:
	var lab := _build_lab()
	var router := _router(lab)
	await wait_physics_frames(2)
	watch_signals(router)
	var window_pos := get_viewport().get_screen_transform() * _screen_pos(lab, "Train/Car1/Pantograph")
	Input.parse_input_event(_touch(window_pos))
	await wait_for_signal(router.hotspot_tapped, 1.0)
	assert_signal_emitted_with_parameters(router, "hotspot_tapped", ["pantograph", 0])


func test_touch_on_blank_reports_miss() -> void:
	var lab := _build_lab()
	var router := _router(lab)
	await wait_physics_frames(2)
	watch_signals(router)
	router.press(Vector2(5.0, 5.0))
	await wait_physics_frames(2)
	assert_signal_emitted(router, "missed")
	assert_signal_not_emitted(router, "hotspot_tapped")


func test_debounce_and_layer_advance() -> void:
	var lab := _build_lab()
	var router := _router(lab)
	await wait_physics_frames(2)
	watch_signals(router)
	var pos := _screen_pos(lab, "Train/Car1/Pantograph")
	_now = 1000
	router.press(pos)
	_now = 1100
	router.press(pos)
	await wait_physics_frames(2)
	assert_signal_emit_count(router, "hotspot_tapped", 1)
	_now = 1300
	router.press(pos)
	await wait_physics_frames(2)
	assert_signal_emit_count(router, "hotspot_tapped", 2)
	assert_signal_emitted_with_parameters(router, "hotspot_tapped", ["pantograph", 1])


func test_new_voice_interrupts_old() -> void:
	var queue: Node = add_child_autofree(VoiceQueueScript.new())
	var first := AudioStreamWAV.new()
	var second := AudioStreamWAV.new()
	queue.play_stream(first)
	queue.play_stream(second)
	assert_eq(queue.current_stream(), second)


func test_near_hotspot_blocks_farther_one() -> void:
	var lab := _build_lab()
	lab.add_child(_box("Door", Vector3(1.5, 1.5, 1.5), Vector3(0.0, 4.0, 4.0)))
	var rows: Array[Dictionary] = ROWS.duplicate()
	rows.append({"id": "door", "node": "Door", "layers": [{"anim": "door_a"}, {"anim": "door_b"}]})
	var router := TapRouter.new()
	lab.add_child(router)
	router.setup(lab, rows, PackedStringArray())
	await wait_physics_frames(2)
	assert_eq(router.pick(_screen_pos(lab, "Train/Car1/Pantograph")).hotspot_id, "door")


func test_tap_plays_voice_and_new_tap_interrupts() -> void:
	var stream_a := _voice_stream()
	var stream_b := _voice_stream()
	VoiceQueue._cache["test/a.wav"] = stream_a
	VoiceQueue._cache["test/b.wav"] = stream_b
	var rows: Array[Dictionary] = [
		{"id": "car1", "node": "Train/Car1", "layers": [{"voice": "test/a.wav"}, {"anim": "x"}]},
		{"id": "pantograph", "node": "Train/Car1/Pantograph", "layers": [{"voice": "test/b.wav"}, {"anim": "y"}]},
	]
	var lab := _build_lab()
	var router := TapRouter.new()
	router.clock = func() -> int: return _now
	lab.add_child(router)
	router.setup(lab, rows, PackedStringArray())
	await wait_physics_frames(2)
	_now = 5000
	router.press(_world_to_screen(Vector3(0.0, 0.5, 1.5)))
	await wait_physics_frames(2)
	assert_eq(VoiceQueue.current_stream(), stream_a)
	_now = 5300
	router.press(_screen_pos(lab, "Train/Car1/Pantograph"))
	await wait_physics_frames(2)
	assert_eq(VoiceQueue.current_stream(), stream_b)
	assert_true(VoiceQueue.is_playing(), "voice should be playing")
	VoiceQueue.stop()
	VoiceQueue._cache.erase("test/a.wav")
	VoiceQueue._cache.erase("test/b.wav")


func test_feedback_highlights_then_restores() -> void:
	var lab := _build_lab()
	var router := _router(lab)
	await wait_physics_frames(2)
	var part := lab.get_node("Train/Car1/Pantograph") as MeshInstance3D
	var base_scale := part.scale
	_now = 9000
	router.press(_screen_pos(lab, "Train/Car1/Pantograph"))
	await wait_physics_frames(2)
	assert_not_null(part.material_overlay)
	await wait_seconds(0.7)
	assert_null(part.material_overlay)
	assert_eq(part.scale, base_scale)


func test_rebind_follows_replaced_nodes_and_skips_missing() -> void:
	var lab := _build_lab()
	var router := _router(lab)
	var old: Hotspot = router.hotspot("pantograph")
	var car := lab.get_node("Train/Car1")
	var panto := car.get_node("Pantograph")
	car.remove_child(panto)
	panto.free()
	car.add_child(_box("Pantograph", Vector3(0.4, 0.2, 0.4), Vector3(0.0, 0.6, 0.0)))
	var rows: Array[Dictionary] = ROWS.duplicate()
	rows.append({"id": "ghost", "node": "Train/Car9", "layers": [{"anim": "a"}, {"anim": "b"}]})
	router.rebind(rows)
	assert_eq(router.bound_ids().size(), 2)
	assert_false(router.bound_ids().has("ghost"))
	assert_ne(router.hotspot("pantograph"), old)
	assert_eq(router.hotspot("pantograph").get_parent(), car.get_node("Pantograph"))
	await wait_physics_frames(2)
	assert_eq(router.pick(_screen_pos(lab, "Train/Car1/Pantograph")).hotspot_id, "pantograph")


func test_rebind_keeps_layer_of_untouched_hotspot() -> void:
	var lab := _build_lab()
	var router := _router(lab)
	await wait_physics_frames(2)
	_now = 700000
	router.press(_screen_pos(lab, "Train/Car1/Pantograph"))
	await wait_physics_frames(2)
	router.rebind(ROWS)
	watch_signals(router)
	_now = 701000
	router.press(_screen_pos(lab, "Train/Car1/Pantograph"))
	await wait_physics_frames(2)
	assert_signal_emitted_with_parameters(router, "hotspot_tapped", ["pantograph", 1])


## 行的 also 匹配到的节点各挂一个附加点击区：点到哪个都算这个热点，主热点仍是 node 那个，换绑时附加区跟着换。
func test_also_nodes_hit_the_same_hotspot() -> void:
	var lab := _build_lab()
	var car := lab.get_node("Train/Car1")
	for i: int in 3:
		car.add_child(_box("Door%d" % (i + 1), Vector3(0.3, 0.6, 0.1), Vector3(-0.7 + 0.7 * i, 0.0, 2.05)))
	var rows: Array[Dictionary] = [
		{"id": "door", "node": "Train/Car1/Door1", "also": "Train/Car*/Door*", "layers": [{"anim": "a"}, {"anim": "b"}]},
	]
	var router := TapRouter.new()
	router.clock = func() -> int: return _now
	lab.add_child(router)
	router.setup(lab, rows, PackedStringArray())
	assert_eq(router.extras().size(), 2, "Door1 is the main hotspot, not an extra")
	assert_eq(router.hotspot("door").get_parent(), car.get_node("Door1"))
	await wait_physics_frames(2)
	for i: int in 3:
		var picked := router.pick(_screen_pos(lab, "Train/Car1/Door%d" % (i + 1)))
		assert_eq(picked.hotspot_id if picked != null else "", "door", "Door%d" % (i + 1))
	var tapped: Array[String] = []
	router.hotspot_tapped.connect(func(id: String, _layer: int) -> void: tapped.append(id))
	_now = 800000
	router.press(_screen_pos(lab, "Train/Car1/Door3"))
	await wait_physics_frames(2)
	assert_eq(tapped, ["door"])
	var old := router.extras()[0]
	router.rebind(rows)
	assert_eq(router.extras().size(), 2)
	assert_false(is_instance_valid(old) and old.is_inside_tree(), "old extras are removed")


func test_match_nodes_supports_wildcards() -> void:
	var lab := _build_lab()
	var car := lab.get_node("Train/Car1")
	car.add_child(_box("Door1", Vector3.ONE, Vector3.ZERO))
	car.add_child(_box("Door2", Vector3.ONE, Vector3.ZERO))
	var names: Array[String] = []
	for node: Node3D in HotspotBinder.match_nodes(lab, "Train/Car*/Door*"):
		names.append(str(node.name))
	assert_eq(names, ["Door1", "Door2"])
	assert_true(HotspotBinder.match_nodes(lab, "Train/Car9/*").is_empty())
