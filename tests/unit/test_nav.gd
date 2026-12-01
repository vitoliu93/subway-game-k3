extends GutTest

const HUB_SCENE := "res://scenes/hub/hub.tscn"
const PLATFORM_SCENE := "res://scenes/platform/platform.tscn"
const TEST_SAVE := "user://test_nav.cfg"
const EDGE_MARGIN := 80.0
## 首页三种内容范围：只看 V1（4 个，两列）、到 V2（7 个，4+3）、全部（8 个，4+4）。
const RANGES: Array[String] = ["v1", "v2", ""]

var _visited: PackedStringArray = []


func before_all() -> void:
	SaveStore.use_path(TEST_SAVE)


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	SaveStore.use_path(SaveStore.SAVE_PATH)


func before_each() -> void:
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "")
	_visited.clear()
	Nav.changer = func(path: String) -> void: _visited.append(path)


func after_each() -> void:
	Nav.changer = Nav._change_scene
	VoiceQueue.stop()


func _instance(path: String) -> Node3D:
	var scene := (load(path) as PackedScene).instantiate() as Node3D
	add_child_autofree(scene)
	await wait_physics_frames(2)
	return scene


func _touch(view_pos: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = true
	event.position = get_viewport().get_screen_transform() * view_pos
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventScreenTouch
	release.pressed = false
	Input.parse_input_event(release)


func _voice_stream() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(22050)
	stream.data = data
	return stream


func test_go_reaches_every_registered_scene() -> void:
	assert_gt(ContentDB.scenes.size(), 1)
	for id: String in ContentDB.scenes:
		var path := Nav.scene_path(id)
		assert_true(Nav.go(id), id)
		assert_eq(_visited[-1], path)
		var scene := await _instance(path)
		assert_gt(scene.get_child_count(), 0, id)
		assert_eq(scene.get_node_or_null("HomeButton") == null, id == Nav.HOME_ID, "%s HomeButton" % id)


func test_go_stops_voice() -> void:
	VoiceQueue.play_stream(_voice_stream())
	assert_true(VoiceQueue.is_playing())
	assert_true(Nav.home())
	assert_false(VoiceQueue.is_playing())
	assert_eq(_visited, PackedStringArray([Nav.scene_path(Nav.HOME_ID)]))


func test_home_button_press_goes_home_and_swallows_tap() -> void:
	var platform := await _instance(PLATFORM_SCENE)
	var button := platform.get_node("HomeButton") as HomeButton
	var router := platform.get_node("TapRouter") as TapRouter
	watch_signals(router)
	_touch(button.center())
	await wait_until(func() -> bool: return not _visited.is_empty(), 1.0)
	await wait_process_frames(2)
	await wait_physics_frames(2)
	assert_eq(_visited, PackedStringArray([Nav.scene_path(Nav.HOME_ID)]))
	assert_signal_not_emitted(router, "missed")
	assert_signal_not_emitted(router, "hotspot_tapped")
	assert_eq(PlayLog.last("home")["scene"], "platform")
	assert_eq(PlayLog.last("enter")["scene"], "hub")
	assert_eq(PlayLog.last("leave")["detail"]["to"], "hub")


func test_tap_outside_home_button_reaches_scene() -> void:
	var platform := await _instance(PLATFORM_SCENE)
	var button := platform.get_node("HomeButton") as HomeButton
	var router := platform.get_node("TapRouter") as TapRouter
	# GUT 的输出面板盖着窗口右半边，会吞掉那里的触摸，所以选左半边的热点。
	var target := get_viewport().get_camera_3d().unproject_position(router._hotspots["signal"].center())
	assert_lt(target.x, 780.0)
	assert_false(button.hits(target))
	watch_signals(router)
	_touch(target)
	await wait_for_signal(router.hotspot_tapped, 1.0)
	assert_signal_emitted(router, "hotspot_tapped")
	assert_eq(_visited.size(), 0)


func test_home_button_sits_in_top_right_margin() -> void:
	var platform := await _instance(PLATFORM_SCENE)
	var button := platform.get_node("HomeButton") as HomeButton
	var view := get_viewport().get_visible_rect().size
	assert_almost_eq(HomeButton.DIAMETER, 140.0, 0.1)
	assert_lte(button.center().x + HomeButton.HIT_RADIUS, view.x - EDGE_MARGIN)
	assert_gte(button.center().y - HomeButton.HIT_RADIUS, EDGE_MARGIN)


func test_home_button_does_not_cover_platform_hotspots() -> void:
	var platform := await _instance(PLATFORM_SCENE)
	var button := platform.get_node("HomeButton") as HomeButton
	var router := platform.get_node("TapRouter") as TapRouter
	var camera := get_viewport().get_camera_3d()
	for id: String in router._hotspots:
		var screen := camera.unproject_position(router._hotspots[id].center())
		assert_false(button.hits(screen), id)


func test_hub_shows_one_entry_per_hub_scene_in_range() -> void:
	for release: String in RANGES:
		var expected := 0
		for scene: Dictionary in ContentDB.scenes.values():
			if scene.has("hub_icon") and (release.is_empty() or str(scene["release"]) <= release):
				expected += 1
				assert_true(HubIcons.has_kind(str(scene["hub_icon"])), str(scene["id"]))
		assert_gt(expected, 0)
		SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
		var hub := await _instance(HUB_SCENE)
		assert_eq(hub.get_node("Entries").get_child_count(), expected, release)
		assert_eq(hub.router()._hotspots.size(), expected, release)
		assert_eq(hub.has_node("Entries/count"), release != "v1", "V2 entry from V2 on")
		assert_eq(hub.has_node("Entries/linemap"), release.is_empty(), "V3 entry only in full range")
		hub.queue_free()
		await wait_process_frames(1)


func test_hub_entries_stay_inside_edge_margin() -> void:
	for release: String in RANGES:
		SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
		var hub := await _instance(HUB_SCENE)
		var camera := get_viewport().get_camera_3d()
		var view := get_viewport().get_visible_rect().size
		var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
		var router: TapRouter = hub.router()
		for id: String in router._hotspots:
			var hotspot: Hotspot = router._hotspots[id]
			var shape := hotspot.get_child(0) as CollisionShape3D
			var half := hotspot.box_size() * 0.5
			for i: int in 8:
				var corner := Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
				var screen := camera.unproject_position(shape.global_transform * corner)
				assert_true(safe.has_point(screen), "%s %s corner %s" % [release, id, screen])
		hub.queue_free()
		await wait_process_frames(1)


func test_every_point_on_a_pedestal_picks_its_own_entry() -> void:
	const STEPS := 7
	for release: String in RANGES:
		SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
		var hub := await _instance(HUB_SCENE)
		var router: TapRouter = hub.router()
		var camera := get_viewport().get_camera_3d()
		for id: String in router._hotspots:
			var pedestal := hub.get_node("Entries/%s/Pedestal" % id) as MeshInstance3D
			var size: Vector3 = (pedestal.mesh as BoxMesh).size
			var wrong: PackedStringArray = []
			for i: int in STEPS:
				for k: int in STEPS:
					var t := Vector2(i, k) / float(STEPS - 1) - Vector2(0.5, 0.5)
					var world := pedestal.global_position + Vector3(t.x * size.x, size.y * 0.5, t.y * size.z)
					var picked := router.pick(camera.unproject_position(world))
					var got := picked.hotspot_id if picked != null else ""
					if got != id:
						wrong.append("%s@%.2f,%.2f" % [got, t.x, t.y])
			assert_eq(wrong.size(), 0, "%s %s: %s" % [release, id, ", ".join(wrong)])
		hub.queue_free()
		await wait_process_frames(1)


func test_hub_entry_press_speaks_then_enters() -> void:
	var hub := await _instance(HUB_SCENE)
	var router: TapRouter = hub.router()
	assert_eq((hub.get_node("TouchLog") as TouchLog).scene_id, "hub", "hub taps go into the touch log")
	var camera := get_viewport().get_camera_3d()
	for id: String in router._hotspots:
		var pedestal := hub.get_node("Entries/%s/Pedestal" % id) as Node3D
		var picked := router.pick(camera.unproject_position(pedestal.global_position + Vector3(0.0, 0.2, 0.0)))
		assert_eq(picked.hotspot_id if picked != null else "", id)
	var target: String = router._hotspots.keys()[-1]
	router.clock = func() -> int: return 500000
	var pedestal := hub.get_node("Entries/%s/Pedestal" % target) as Node3D
	router.press(camera.unproject_position(pedestal.global_position))
	await wait_physics_frames(2)
	assert_true(VoiceQueue.is_playing(), "entry voice should play")
	assert_eq(_visited.size(), 0, "waits for the voice")
	await wait_seconds(float(hub.MAX_ENTER_DELAY) + 0.3)
	assert_eq(_visited, PackedStringArray([Nav.scene_path(target)]))


func test_real_scene_change() -> void:
	if get_tree().current_scene != null:
		pending("runner is current_scene; a real change would unload it")
		return
	Nav.changer = Nav._change_scene
	assert_true(Nav.go("parent"))
	await wait_process_frames(3)
	var current := get_tree().current_scene
	assert_not_null(current)
	if current != null:
		assert_eq(current.scene_file_path, Nav.scene_path("parent"))
		get_tree().unload_current_scene()
		await wait_process_frames(2)


func test_layouts_cover_up_to_ten_entries() -> void:
	var hub_script: GDScript = load(HUB_SCENE.replace(".tscn", ".gd"))
	assert_eq(int(hub_script.layout_for(4).y), 2)
	assert_eq(int(hub_script.layout_for(9).y), 3)
	assert_eq(int(hub_script.layout_for(10).y), 5, "10 entries: 5 columns, 2 rows")
	assert_true(HubIcons.has_kind("wash"))
	var holder := Node3D.new()
	add_child_autofree(holder)
	var icon := HubIcons.build(holder, "wash")
	assert_not_null(icon.get_node_or_null("Car/Body"), "wash icon is a train, not the fallback blocks")
