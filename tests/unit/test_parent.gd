extends GutTest

const PARENT_SCENE := "res://scenes/parent/parent.tscn"
const PLATFORM_SCENE := "res://scenes/platform/platform.tscn"
const MUSEUM_SCENE := "res://scenes/museum/museum.tscn"
const DRIVE_SCENE := "res://scenes/drive/drive.tscn"
const HUB_SCENE := "res://scenes/hub/hub.tscn"
const TEST_SAVE := "user://test_parent.cfg"
const TEST_LOG := "user://test_parent_touch_log.csv"
const SAMPLE_LOG := "res://tests/fixtures/touch_log_sample.txt"
const CORNER_A := Vector2(60.0, 80.0)
const CORNER_B := Vector2(180.0, 150.0)

var _visited: PackedStringArray = []
var _now := [1000000]


func before_all() -> void:
	SaveStore.use_path(TEST_SAVE)


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	TouchLog.clear(TEST_LOG)
	SaveStore.use_path(SaveStore.SAVE_PATH)
	Volume.apply_saved()


func before_each() -> void:
	_visited.clear()
	_now[0] = 1000000
	Nav.changer = func(path: String) -> void: _visited.append(path)
	ParentGate.clock = func() -> int: return _now[0]
	ParentGate.reset()


func after_each() -> void:
	ParentGate.clock = Time.get_ticks_msec
	ParentGate.reset()
	Nav.changer = Nav._change_scene
	VoiceQueue.stop()


func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = pressed
	return event


func _drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	return event


func _key(pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = ParentGate.DEBUG_KEY
	event.pressed = pressed
	return event


func _wait_ms(ms: int) -> void:
	_now[0] += ms
	ParentGate.tick()


func _opened() -> bool:
	return _visited == PackedStringArray([Nav.scene_path("parent")])


func _instance(path: String) -> Node3D:
	var scene := (load(path) as PackedScene).instantiate() as Node3D
	if path == PARENT_SCENE:
		scene.set("touch_log_path", TEST_LOG)
	add_child_autofree(scene)
	await wait_physics_frames(2)
	return scene


# 家长手势

func test_two_fingers_held_three_seconds_open_parent() -> void:
	assert_true(ParentGate.handle(_touch(0, CORNER_A, true)))
	assert_true(ParentGate.handle(_touch(1, CORNER_B, true)))
	assert_true(ParentGate.is_holding())
	_wait_ms(1500)
	assert_almost_eq(ParentGate.progress(), 0.5, 0.01)
	_wait_ms(1499)
	assert_eq(_visited.size(), 0)
	_wait_ms(1)
	assert_true(_opened())
	assert_false(ParentGate.is_holding())
	assert_false(PlayLog.last("parent_open").is_empty())
	_wait_ms(5000)
	assert_eq(_visited.size(), 1, "fires once")


func test_one_finger_never_opens() -> void:
	ParentGate.handle(_touch(0, CORNER_A, true))
	assert_false(ParentGate.is_holding())
	_wait_ms(10000)
	assert_eq(_visited.size(), 0)


func test_lifting_one_finger_cancels() -> void:
	ParentGate.handle(_touch(0, CORNER_A, true))
	ParentGate.handle(_touch(1, CORNER_B, true))
	_wait_ms(2500)
	assert_true(ParentGate.handle(_touch(1, CORNER_B, false)))
	assert_false(ParentGate.is_holding())
	_wait_ms(2500)
	assert_eq(_visited.size(), 0)
	ParentGate.handle(_touch(1, CORNER_B, true))
	_wait_ms(2999)
	assert_eq(_visited.size(), 0, "timer restarts from zero")
	_wait_ms(1)
	assert_true(_opened())


func test_moving_out_or_too_far_cancels() -> void:
	ParentGate.handle(_touch(0, CORNER_A, true))
	ParentGate.handle(_touch(1, CORNER_B, true))
	assert_true(ParentGate.handle(_drag(1, CORNER_B + Vector2(20.0, 20.0))))
	assert_true(ParentGate.is_holding(), "small wobble is fine")
	assert_true(ParentGate.handle(_drag(1, Vector2(400.0, 150.0))), "still swallowed after leaving")
	assert_false(ParentGate.is_holding())
	_wait_ms(4000)
	assert_eq(_visited.size(), 0)
	ParentGate.reset()
	ParentGate.handle(_touch(0, CORNER_A, true))
	ParentGate.handle(_touch(1, CORNER_B, true))
	ParentGate.handle(_drag(0, CORNER_A + Vector2(0.0, ParentGate.MOVE_TOLERANCE + 5.0)))
	assert_false(ParentGate.is_holding())
	_wait_ms(4000)
	assert_eq(_visited.size(), 0)


func test_touches_outside_corner_do_not_count() -> void:
	assert_false(ParentGate.handle(_touch(0, Vector2(300.0, 300.0), true)))
	assert_false(ParentGate.handle(_touch(1, Vector2(700.0, 100.0), true)))
	assert_true(ParentGate.handle(_touch(2, CORNER_A, true)))
	assert_false(ParentGate.is_holding())
	assert_false(ParentGate.handle(_drag(1, CORNER_B)), "sliding in from outside does not count")
	assert_false(ParentGate.is_holding())
	_wait_ms(4000)
	assert_eq(_visited.size(), 0)


func test_letterbox_coordinates_past_the_corner_count() -> void:
	assert_true(ParentGate.handle(_touch(0, Vector2(-40.0, 100.0), true)))
	assert_true(ParentGate.handle(_touch(1, Vector2(120.0, -30.0), true)))
	assert_true(ParentGate.handle(_drag(0, Vector2(-60.0, 110.0))))
	assert_true(ParentGate.is_holding())
	_wait_ms(ParentGate.HOLD_MS)
	assert_true(_opened())


func test_three_fingers_in_corner_do_not_open() -> void:
	ParentGate.handle(_touch(0, CORNER_A, true))
	ParentGate.handle(_touch(1, CORNER_B, true))
	ParentGate.handle(_touch(2, Vector2(120.0, 200.0), true))
	_wait_ms(4000)
	assert_eq(_visited.size(), 0)


func test_debug_key_held_three_seconds_opens_parent() -> void:
	var was: bool = ParentGate.debug_key_enabled
	ParentGate.debug_key_enabled = true
	ParentGate.handle(_key(true))
	_wait_ms(2000)
	ParentGate.handle(_key(false))
	_wait_ms(2000)
	assert_eq(_visited.size(), 0, "released early")
	ParentGate.handle(_key(true))
	_wait_ms(3000)
	assert_true(_opened())
	ParentGate.debug_key_enabled = false
	assert_false(ParentGate.handle(_key(true)), "off in release builds and on iPad")
	ParentGate.debug_key_enabled = was


func test_gesture_touches_never_reach_scene_hotspots() -> void:
	var platform := await _instance(PLATFORM_SCENE)
	var router := platform.get_node("TapRouter") as TapRouter
	router.clock = func() -> int: return _now[0]
	watch_signals(router)
	var vp := get_viewport()
	vp.push_input(_touch(0, CORNER_A, true), true)
	_now[0] += 500
	vp.push_input(_touch(1, CORNER_B, true), true)
	vp.push_input(_drag(1, CORNER_B + Vector2(10.0, 5.0)), true)
	await wait_physics_frames(3)
	assert_true(ParentGate.is_holding())
	_wait_ms(3000)
	assert_true(_opened())
	vp.push_input(_touch(1, CORNER_B, false), true)
	vp.push_input(_touch(0, CORNER_A, false), true)
	await wait_physics_frames(3)
	assert_signal_not_emitted(router, "tap_resolved")
	assert_signal_not_emitted(router, "missed")
	assert_signal_not_emitted(router, "hotspot_tapped")
	_now[0] += 500
	vp.push_input(_touch(0, Vector2(400.0, 700.0), true), true)
	vp.push_input(_touch(0, Vector2(400.0, 700.0), false), true)
	await wait_physics_frames(3)
	assert_signal_emitted(router, "tap_resolved", "taps outside the corner still reach the scene")


func test_ring_progress_only_while_holding() -> void:
	assert_eq(ParentGate.progress(), 0.0)
	ParentGate.handle(_touch(0, CORNER_A, true))
	ParentGate.handle(_touch(1, CORNER_B, true))
	_wait_ms(750)
	assert_almost_eq(ParentGate.progress(), 0.25, 0.01)
	ParentGate.handle(_touch(0, CORNER_A, false))
	assert_eq(ParentGate.progress(), 0.0)


# 家长场景的设置

func test_show_touches_switch_drives_touch_log() -> void:
	var parent := await _instance(PARENT_SCENE)
	parent.button(TouchLog.SETTING_KEY, "off").pressed.emit()
	assert_eq(SaveStore.get_setting(TouchLog.SETTING_KEY), false)
	var hidden := TouchLog.new()
	add_child_autofree(hidden)
	assert_false(hidden.visible)
	parent.button(TouchLog.SETTING_KEY, "on").pressed.emit()
	assert_eq(SaveStore.get_setting(TouchLog.SETTING_KEY), true)
	var shown := TouchLog.new()
	add_child_autofree(shown)
	assert_true(shown.visible)
	assert_true(parent.button(TouchLog.SETTING_KEY, "on").button_pressed)
	assert_false(parent.button(TouchLog.SETTING_KEY, "off").button_pressed)


func test_content_range_switch_drives_museum_and_hub() -> void:
	var key := SaveStore.CONTENT_RELEASE_KEY
	var parent := await _instance(PARENT_SCENE)
	parent.button(key, "v1").pressed.emit()
	assert_eq(SaveStore.get_setting(key), "v1")
	var v1 := await _instance(MUSEUM_SCENE)
	assert_eq(v1.vehicle_ids().size(), ContentDB.vehicles_in_release("v1").size())
	var hub_v1 := await _instance(HUB_SCENE)
	assert_false(hub_v1.has_node("Entries/count"), "V2 entry hidden")
	assert_eq(hub_v1.get_node("Entries").get_child_count(), ContentDB.hub_entries("v1").size())
	parent.button(key, "v2").pressed.emit()
	assert_eq(SaveStore.get_setting(key), "v2")
	assert_true(parent.button(key, "v2").button_pressed)
	assert_false(parent.button(key, "v1").button_pressed)
	var hub_v2 := await _instance(HUB_SCENE)
	assert_true(hub_v2.has_node("Entries/count"), "V2 entry shown")
	assert_false(hub_v2.has_node("Entries/linemap"), "V3 entry hidden")
	assert_eq(hub_v2.get_node("Entries").get_child_count(), ContentDB.hub_entries("v2").size())
	var parent_v2 := await _instance(PARENT_SCENE)
	assert_true(parent_v2.button(key, "v2").button_pressed, "saved range shows on reopen")
	parent.button(key, "all").pressed.emit()
	assert_eq(SaveStore.get_setting(key), "")
	var all := await _instance(MUSEUM_SCENE)
	assert_eq(all.vehicle_ids().size(), ContentDB.vehicles.size())
	var hub_all := await _instance(HUB_SCENE)
	assert_true(hub_all.has_node("Entries/count"), "V2 entry shown")
	assert_true(hub_all.has_node("Entries/linemap"), "V3 entry shown")
	assert_eq(hub_all.get_node("Entries").get_child_count(), ContentDB.hub_entries("").size())


func test_drive_vehicle_choices_match_drive_scene() -> void:
	SaveStore.set_setting("drive_vehicle", "")
	var parent := await _instance(PARENT_SCENE)
	var choices := ContentDB.swappable_vehicles("drive")
	assert_eq(choices.size(), ContentDB.vehicles_in_release("v1").size())
	for vehicle: Dictionary in choices:
		var b: Button = parent.button("drive_vehicle", str(vehicle["id"]))
		assert_not_null(b, str(vehicle["id"]))
		if b != null:
			assert_not_null(b.icon, "line swatch")
			assert_eq(b.text, str(vehicle["name_zh"]))
	assert_true(parent.button("drive_vehicle", "sh_01A05").button_pressed, "default is the drive row vehicle")
	parent.button("drive_vehicle", "sh_02A05").pressed.emit()
	assert_eq(SaveStore.get_setting("drive_vehicle"), "sh_02A05")
	var drive := await _instance(DRIVE_SCENE)
	drive.set_process(false)
	assert_eq(str(drive.vehicle["id"]), "sh_02A05")
	assert_eq((drive.get_node("RunSound") as AudioStreamPlayer).bus, Volume.SFX_BUS)
	SaveStore.set_setting("drive_vehicle", "")


func test_volume_buttons_set_buses_and_survive_restart() -> void:
	var parent := await _instance(PARENT_SCENE)
	var voice := AudioServer.get_bus_index(Volume.VOICE_BUS)
	var sfx := AudioServer.get_bus_index(Volume.SFX_BUS)
	assert_gt(voice, 0)
	assert_gt(sfx, 0)
	assert_eq(VoiceQueue._player.bus, Volume.VOICE_BUS)
	SfxPool.preload_paths(PackedStringArray(["sfx/pop.ogg"]))
	assert_eq(SfxPool._players["sfx/pop.ogg"].bus, Volume.SFX_BUS)
	parent.button(Volume.VOICE_KEY, "0").pressed.emit()
	assert_eq(SaveStore.get_setting(Volume.VOICE_KEY), 0)
	assert_true(AudioServer.is_bus_mute(voice))
	parent.button(Volume.SFX_KEY, "2").pressed.emit()
	assert_eq(SaveStore.get_setting(Volume.SFX_KEY), 2)
	assert_false(AudioServer.is_bus_mute(sfx))
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx), linear_to_db(0.5), 0.01)
	AudioServer.set_bus_mute(voice, false)
	AudioServer.set_bus_volume_db(sfx, 0.0)
	Volume.apply_saved()
	assert_true(AudioServer.is_bus_mute(voice), "restored from SaveStore")
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx), linear_to_db(0.5), 0.01)
	var reopened := await _instance(PARENT_SCENE)
	assert_true(reopened.button(Volume.VOICE_KEY, "0").button_pressed)
	assert_true(reopened.button(Volume.SFX_KEY, "2").button_pressed)
	Volume.set_step(Volume.VOICE_BUS, Volume.DEFAULT_STEP)
	Volume.set_step(Volume.SFX_BUS, Volume.DEFAULT_STEP)
	assert_false(AudioServer.is_bus_mute(voice))
	assert_almost_eq(AudioServer.get_bus_volume_db(voice), 0.0, 0.01)


# 二次确认

func test_confirm_button_needs_second_press_within_window() -> void:
	var b := ConfirmButton.new("清除", "已清除")
	b.clock = func() -> int: return _now[0]
	add_child_autofree(b)
	watch_signals(b)
	b.press()
	assert_true(b.is_armed())
	assert_eq(b.text, ConfirmButton.CONFIRM_TEXT)
	_now[0] += ConfirmButton.WINDOW_MS + 1
	b.tick()
	assert_false(b.is_armed())
	assert_eq(b.text, "清除")
	b.press()
	assert_true(b.is_armed())
	assert_signal_not_emitted(b, "confirmed")
	_now[0] += ConfirmButton.WINDOW_MS + 1
	b.press()
	assert_signal_not_emitted(b, "confirmed", "late second press only re-arms")
	_now[0] += 1000
	b.press()
	assert_signal_emit_count(b, "confirmed", 1)
	assert_eq(b.text, "已清除")
	_now[0] += ConfirmButton.WINDOW_MS + 1
	b.tick()
	assert_eq(b.text, "清除")


func test_clear_seen_needs_confirmation() -> void:
	var parent := await _instance(PARENT_SCENE)
	SaveStore.mark_seen("sh_01A05")
	var b: ConfirmButton = parent.clear_seen_button()
	b.pressed.emit()
	assert_true(SaveStore.is_seen("sh_01A05"), "first press only asks")
	b.pressed.emit()
	assert_false(SaveStore.is_seen("sh_01A05"))


# 触点日志统计

func test_touch_stats_from_sample_file() -> void:
	var all := TouchLog.stats(SAMPLE_LOG, 200)
	assert_eq(all["count"], 9, "the old-format row is skipped")
	assert_eq(all["hits"], 3)
	assert_eq(all["misses"], 6)
	assert_almost_eq(float(all["hit_rate"]), 3.0 / 9.0, 0.0001)
	# 未命中的边缘距离 90、10、30、70、50，inf 不计：中位 50；不超过 40 的近失 2 次。
	assert_eq(all["near_misses"], 2)
	assert_almost_eq(float(all["miss_median_edge_px"]), 50.0, 0.001)
	var platform := TouchLog.stats(SAMPLE_LOG, 200, "platform")
	assert_eq(platform["count"], 6)
	assert_eq(platform["hits"], 2)
	assert_eq(platform["near_misses"], 2)
	assert_almost_eq(float(platform["miss_median_edge_px"]), 30.0, 0.001)
	var museum := TouchLog.stats(SAMPLE_LOG, 200, "museum")
	assert_eq(museum["count"], 3)
	assert_eq(museum["near_misses"], 0)
	assert_almost_eq(float(museum["miss_median_edge_px"]), 60.0, 0.001)
	var recent := TouchLog.stats(SAMPLE_LOG, 2, "platform")
	assert_eq(recent["count"], 2)
	assert_eq(recent["near_misses"], 1)
	assert_eq(TouchLog.scenes_in(SAMPLE_LOG), PackedStringArray(["platform", "museum"]))
	var empty := TouchLog.stats("user://no_such_log.csv", 200)
	assert_eq(empty["count"], 0)
	assert_eq(empty["hit_rate"], -1.0)


func test_parent_shows_stats_by_scene_and_clears_log_with_confirmation() -> void:
	DirAccess.copy_absolute(ProjectSettings.globalize_path(SAMPLE_LOG), ProjectSettings.globalize_path(TEST_LOG))
	var parent := await _instance(PARENT_SCENE)
	assert_string_contains(parent.stats_text(), "站台：6 次，命中 33%，近失 2 次")
	assert_string_contains(parent.stats_text(), "图鉴：3 次，命中 33%，近失 0 次")
	var b: ConfirmButton = parent.clear_log_button()
	b.pressed.emit()
	assert_true(FileAccess.file_exists(TEST_LOG), "first press only asks")
	b.pressed.emit()
	assert_false(FileAccess.file_exists(TEST_LOG))
	assert_eq(parent.stats_text(), "还没有点击记录。")
	assert_eq(parent.touch_log_path, TEST_LOG, "real log untouched")


func test_stats_scroll_by_dragging() -> void:
	var file := FileAccess.open(TEST_LOG, FileAccess.WRITE)
	file.store_line(TouchLog.CSV_HEADER)
	for id: String in ["hub", "platform", "train_explode", "museum", "drive", "count", "match", "puzzle", "linemap", "sandbox"]:
		file.store_line("1.000,10.0,10.0,a,a,0.0,%s,0,0.0" % id)
	file.close()
	var parent := await _instance(PARENT_SCENE)
	await wait_process_frames(3)
	var scroll := parent.get_node("UI/Page/Right/StatsScroll") as ScrollContainer
	assert_lte(scroll.get_global_rect().end.y, get_viewport().get_visible_rect().size.y - 80.0, "stats end above the bottom margin")
	var label := scroll.get_node("Stats") as Label
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(100.0, 120.0)
	label.gui_input.emit(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(100.0, 60.0)
	label.gui_input.emit(drag)
	assert_gt(scroll.scroll_vertical, 0, "dragging up scrolls the stats")


func test_parent_buttons_are_big_and_inside_margins() -> void:
	var parent := await _instance(PARENT_SCENE)
	await wait_process_frames(2)
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * 80.0, view - Vector2.ONE * 160.0)
	var buttons: Array[Node] = parent.find_children("*", "Button", true, false)
	assert_gt(buttons.size(), 20)
	for node: Node in buttons:
		var b := node as Button
		var r := b.get_global_rect()
		assert_gte(r.size.y, 72.0, b.name)
		assert_gte(r.size.x, 80.0, b.name)
		assert_true(safe.encloses(r), "%s %s" % [b.name, r])
		assert_false(ParentGate.ZONE.intersects(r), "%s in gesture corner" % b.name)


func test_no_scene_has_hotspots_in_gesture_corner() -> void:
	const STEP := 10.0
	var coords: Array[float] = []
	var c := 0.0
	while c < ParentGate.ZONE.end.x:
		coords.append(c)
		c += STEP
	coords.append(ParentGate.ZONE.end.x - 0.5)
	for id: String in ["hub", "platform", "train_explode", "museum", "drive", "count", "match", "wash"]:
		var scene := await _instance(Nav.scene_path(id))
		var router: TapRouter = scene.router()
		var hits: PackedStringArray = []
		for y: float in coords:
			for x: float in coords:
				var picked := router.pick(Vector2(x, y))
				if picked != null:
					hits.append("%s@%d,%d" % [picked.hotspot_id, x, y])
		assert_eq(hits.size(), 0, "%s: %s" % [id, ", ".join(hits)])
		scene.queue_free()
		await wait_process_frames(1)


func test_real_mouse_press_reaches_parent_buttons() -> void:
	var parent := await _instance(PARENT_SCENE)
	await wait_process_frames(2)
	parent.button(TouchLog.SETTING_KEY, "on").pressed.emit()
	var target: Button = parent.button(TouchLog.SETTING_KEY, "off")
	var center := target.get_global_rect().get_center()
	assert_lt(center.x, 780.0, "left half, away from the GUT panel")
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = center
	down.global_position = center
	get_viewport().push_input(down, true)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	get_viewport().push_input(up, true)
	await wait_process_frames(2)
	assert_eq(SaveStore.get_setting(TouchLog.SETTING_KEY), false)
	assert_true(target.button_pressed)


func test_drive_assist_toggle_is_saved_and_read_by_drive() -> void:
	SaveStore.set_setting("drive_assist", true)
	var parent := await _instance(PARENT_SCENE)
	await wait_process_frames(2)
	assert_true(parent.button("drive_assist", "on").button_pressed, "defaults to on")
	parent.button("drive_assist", "off").pressed.emit()
	assert_false(bool(SaveStore.get_setting("drive_assist", true)))
	var drive := await _instance(Nav.scene_path("drive"))
	assert_false(drive.assist_on)
	parent.button("drive_assist", "on").pressed.emit()
	assert_true(bool(SaveStore.get_setting("drive_assist", false)))
	var bottom := 0.0
	for node: Node in parent.get_node("UI/Page/Left").get_children():
		bottom = maxf(bottom, (node as Control).get_global_rect().end.y)
	assert_lte(bottom, get_viewport().get_visible_rect().size.y - 80.0, "left column ends above the bottom margin")
