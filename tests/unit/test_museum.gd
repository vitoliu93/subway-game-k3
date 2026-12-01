extends GutTest

const SCENE := "res://scenes/museum/museum.tscn"
const TEST_SAVE := "user://test_museum.cfg"
const EDGE_MARGIN := 80.0
const MIN_HIT_PX := 110.0
## 找一找按钮夹在上下两排车之间，离两排车的点击区至少隔这么远。
const MIN_CLEAR_PX := 24.0

var _scene: Node3D


func before_all() -> void:
	SaveStore.use_path(TEST_SAVE)


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	SaveStore.use_path(SaveStore.SAVE_PATH)


func before_each() -> void:
	SaveStore.clear_seen()
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "")
	_scene = await _instance()


func after_each() -> void:
	VoiceQueue.stop()


func _instance() -> Node3D:
	var scene := (load(SCENE) as PackedScene).instantiate() as Node3D
	add_child_autofree(scene)
	await wait_physics_frames(2)
	return scene


func _router() -> TapRouter:
	return _scene.router()


func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()


func _show(page: int) -> void:
	_scene.go_to_page(page, false)
	await wait_physics_frames(2)


func _projected_rect(hotspot: Hotspot) -> Rect2:
	var shape := hotspot.get_child(0) as CollisionShape3D
	var half := hotspot.box_size() * 0.5
	var rect := Rect2(_camera().unproject_position(shape.global_transform * -half), Vector2.ZERO)
	for i: int in 8:
		var corner := Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
		rect = rect.expand(_camera().unproject_position(shape.global_transform * corner))
	return rect


func _screen(id: String) -> Vector2:
	return _camera().unproject_position(_router().hotspot(id).center())


func _voice_path() -> String:
	return VoiceQueue.current_stream().resource_path


func _send(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		(event as InputEventScreenTouch).position = get_viewport().get_screen_transform() * (event as InputEventScreenTouch).position
	elif event is InputEventScreenDrag:
		(event as InputEventScreenDrag).position = get_viewport().get_screen_transform() * (event as InputEventScreenDrag).position
	Input.parse_input_event(event)


func _swipe(from: Vector2, dx: float) -> void:
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = from
	_send(down)
	for k: int in 4:
		var drag := InputEventScreenDrag.new()
		drag.position = from + Vector2(dx * float(k + 1) / 4.0, 0.0)
		_send(drag)
	var up := InputEventScreenTouch.new()
	up.pressed = false
	up.position = from + Vector2(dx, 0.0)
	_send(up)


func test_shows_every_vehicle_by_default_and_filters_by_release() -> void:
	assert_eq(_scene.vehicle_ids().size(), ContentDB.vehicles.size())
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "v1")
	var v1 := await _instance()
	var expected := ContentDB.vehicles.values().filter(func(v: Dictionary) -> bool: return v["release"] == "v1").size()
	assert_eq(v1.vehicle_ids().size(), expected)
	assert_between(expected, 8, 10)


func test_pages_hold_four_cars_and_last_page_has_the_rest() -> void:
	var ids: PackedStringArray = _scene.vehicle_ids()
	var per_page: int = _scene.PER_PAGE
	assert_between(per_page, 3, 4)
	assert_eq(_scene.page_count(), ceili(float(ids.size()) / per_page))
	var seen: PackedStringArray = []
	for p: int in _scene.page_count():
		var on_page: PackedStringArray = _scene.ids_on_page(p)
		if p < _scene.page_count() - 1:
			assert_eq(on_page.size(), per_page, "page %d" % p)
		else:
			assert_between(on_page.size(), 1, per_page)
		seen.append_array(on_page)
	assert_eq(seen, ids)
	var last: PackedStringArray = _scene.ids_on_page(_scene.page_count() - 1)
	assert_true(last.has(ids[-1]), "last vehicle is on the last page")
	assert_true(last.has("sh_PJ01"), "浦江线 on last page")


func test_turning_stops_at_both_ends() -> void:
	var arrows: PageArrows = _scene.arrows()
	assert_eq(_scene.page(), 0)
	assert_false(arrows.left_shown)
	assert_true(arrows.right_shown)
	assert_false(_scene.turn(-1))
	assert_eq(_scene.page(), 0)
	for p: int in range(1, _scene.page_count()):
		assert_true(_scene.turn(1))
		assert_eq(_scene.page(), p)
	assert_false(_scene.turn(1))
	assert_eq(_scene.page(), _scene.page_count() - 1)
	assert_true(arrows.left_shown)
	assert_false(arrows.right_shown)


func test_turn_glides_to_the_page() -> void:
	_scene.turn(1)
	await wait_process_frames(2)
	var target: float = _scene.PAGE_SPAN
	assert_between(_scene.view_x(), 0.01, target - 0.01, "moving")
	await wait_seconds(_scene.TURN_TIME + 0.1)
	assert_almost_eq(_scene.view_x(), target, 0.001)


func test_arrow_press_turns_page_and_is_swallowed() -> void:
	var arrows: PageArrows = _scene.arrows()
	var view := get_viewport().get_visible_rect().size
	assert_gte(PageArrows.DIAMETER, 140.0)
	for step: int in [-1, 1]:
		var r := arrows.rect(step)
		assert_gte(r.position.x, EDGE_MARGIN)
		assert_lte(r.end.x, view.x - EDGE_MARGIN)
	watch_signals(_router())
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = arrows.center(1)
	_send(down)
	var up := down.duplicate() as InputEventScreenTouch
	up.pressed = false
	_send(up)
	await wait_physics_frames(2)
	assert_eq(_scene.page(), 1)
	assert_eq(PlayLog.last("page")["detail"], {"page": "1"})
	assert_signal_not_emitted(_router(), "missed")
	assert_signal_not_emitted(_router(), "hotspot_tapped")


func test_drag_turns_page_right_after_a_tap() -> void:
	var router := _router()
	var id: String = _scene.ids_on_page(0)[0]
	var start := _screen(id)
	router.clock = func() -> int: return 900000
	router.press(start)
	await wait_physics_frames(2)
	_swipe(start, -300.0)
	await wait_physics_frames(2)
	assert_eq(_scene.page(), 1, "swipe left goes to next page")
	_swipe(Vector2(720.0, 600.0), 300.0)
	await wait_physics_frames(2)
	assert_eq(_scene.page(), 0, "swipe right goes back")


func test_sliding_off_an_arrow_turns_only_one_page() -> void:
	_swipe(_scene.arrows().center(1), -150.0)
	await wait_physics_frames(2)
	assert_eq(_scene.page(), 1)


func test_drag_during_turn_continues_from_current_view() -> void:
	_scene.turn(1)
	await wait_process_frames(3)
	var before: float = _scene.view_x()
	assert_lt(before, _scene.PAGE_SPAN - 0.5, "still gliding")
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = Vector2(720.0, 610.0)
	_send(down)
	var drag := InputEventScreenDrag.new()
	drag.position = Vector2(720.0 - PageSwiper.START_PX, 610.0)
	_send(drag)
	await wait_process_frames(1)
	assert_between(_scene.view_x(), before, _scene.PAGE_SPAN - 0.5, "no jump to the target page")
	var up := InputEventScreenTouch.new()
	up.position = drag.position
	_send(up)
	await wait_physics_frames(1)


func test_short_drag_snaps_back_and_drag_past_end_stays() -> void:
	_swipe(Vector2(720.0, 600.0), -60.0)
	await wait_physics_frames(2)
	assert_eq(_scene.page(), 0)
	_swipe(Vector2(720.0, 600.0), 400.0)
	await wait_physics_frames(2)
	assert_eq(_scene.page(), 0)
	await wait_seconds(_scene.TURN_TIME + 0.1)
	assert_almost_eq(_scene.view_x(), 0.0, 0.001)


func test_tap_car_cycles_three_layers() -> void:
	var router := _router()
	var clock := [500000]
	router.clock = func() -> int: return clock[0]
	var vehicle: Dictionary = ContentDB.vehicles[_scene.ids_on_page(0)[1]]
	var id := str(vehicle["id"])
	var line_id := str(vehicle["line_id"])
	var expected := [
		ContentDB.voice("museum_name_" + id),
		ContentDB.voice("museum_line_" + line_id),
		ContentDB.voice("museum_color_" + line_id),
		ContentDB.voice("museum_name_" + id),
	]
	var blink := _scene.get_node("Anim_blink_" + id) as AnimationPlayer
	var belt := _scene.get_node("Anim_belt_" + id) as AnimationPlayer
	for i: int in expected.size():
		router.press(_screen(id))
		await wait_physics_frames(2)
		assert_eq(_voice_path(), "res://assets/" + str(expected[i]), "layer %d" % i)
		if i == 0:
			assert_false(blink.is_playing(), "no blink on layer 1")
		elif i == 1:
			assert_eq(String(blink.current_animation), "blink_" + id)
		elif i == 2:
			assert_eq(String(belt.current_animation), "belt_" + id)
		clock[0] += 1000


func test_tap_marks_seen_and_hides_sparkle() -> void:
	var ids: PackedStringArray = _scene.ids_on_page(0)
	for id: String in ids:
		assert_false(SaveStore.is_seen(id))
		assert_true(_scene.sparkle(id).visible, id)
	var router := _router()
	router.clock = func() -> int: return 700000
	router.press(_screen(ids[0]))
	await wait_physics_frames(2)
	assert_true(SaveStore.is_seen(ids[0]))
	assert_false(SaveStore.is_seen(ids[1]))
	await wait_seconds(0.6)
	assert_false(_scene.sparkle(ids[0]).visible)
	assert_true(_scene.sparkle(ids[1]).visible)
	var again := await _instance()
	assert_false(again.sparkle(ids[0]).visible, "stays seen")
	assert_true(again.sparkle(ids[1]).visible)


func test_test_save_does_not_touch_real_save() -> void:
	assert_eq(SaveStore.save_path, TEST_SAVE)


## 每页每辆车：点击区投影 ≥110 像素，离边缘 ≥80 像素，不压回首页按钮和箭头，车与车不重叠。
func test_hit_areas_are_big_and_clear_of_edges_and_buttons() -> void:
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var home := _scene.get_node("HomeButton") as HomeButton
	var home_rect := Rect2(home.center() - Vector2.ONE * HomeButton.HIT_RADIUS, Vector2.ONE * HomeButton.DIAMETER)
	var arrows: PageArrows = _scene.arrows()
	for p: int in _scene.page_count():
		await _show(p)
		var rects: Array[Rect2] = []
		for id: String in _scene.ids_on_page(p):
			var rect := _projected_rect(_router().hotspot(id))
			assert_gte(minf(rect.size.x, rect.size.y), MIN_HIT_PX, "%s %s" % [id, rect])
			assert_true(safe.encloses(rect), "%s %s" % [id, rect])
			assert_false(rect.intersects(home_rect), "%s under home button" % id)
			assert_false(rect.intersects(arrows.rect(-1)) or rect.intersects(arrows.rect(1)), "%s under arrows" % id)
			var mode := _scene.mode_button_center() as Vector2
			var gap := mode.clamp(rect.position, rect.end).distance_to(mode) - ModeButton.HIT_RADIUS
			assert_gte(gap, MIN_CLEAR_PX, "%s too close to the quiz button (%.0f px)" % [id, gap])
			for other: Rect2 in rects:
				assert_false(rect.intersects(other), "%s overlaps a neighbour" % id)
			rects.append(rect)
			var picked := _router().pick(rect.get_center())
			assert_eq(picked.hotspot_id if picked != null else "", id)


## 停在某一页时，别的页的车一点都不露出来（相机放宽后不能看到邻页车的半截）。
func test_neighbour_pages_stay_off_screen() -> void:
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for p: int in _scene.page_count():
		await _show(p)
		for id: String in _scene.vehicle_ids():
			if (_scene.ids_on_page(p) as PackedStringArray).has(id):
				continue
			var exhibit := _scene.get_node("Shelf/" + id) as Node3D
			var corner := _camera().unproject_position(exhibit.global_position)
			var rect := _router().hotspot(id).screen_rect(_camera()).merge(Rect2(corner, Vector2.ZERO)).grow(60.0)
			assert_false(rect.intersects(view), "page %d shows %s" % [p, id])


func test_every_vehicle_has_three_voice_lines() -> void:
	for vehicle: Dictionary in ContentDB.vehicles.values():
		var id := str(vehicle["id"])
		var line_id := str(vehicle["line_id"])
		for voice_id: String in ["museum_name_" + id, "museum_line_" + line_id, "museum_color_" + line_id]:
			var path := ContentDB.voice(voice_id)
			assert_false(path.is_empty(), voice_id)
			assert_true(ResourceLoader.exists("res://assets/" + path), voice_id)


func test_miss_spawns_ripple() -> void:
	var router := _router()
	router.clock = func() -> int: return 300000
	router.press(Vector2(720.0, 610.0))
	await wait_physics_frames(2)
	assert_eq((_scene.get_node("TapRipple") as TapRipple).ripples.size(), 1)
