extends GutTest

const SCENE := "res://scenes/wash/wash.tscn"
const TEST_SAVE := "user://test_wash.cfg"
const EDGE_MARGIN := 80.0
const DT := 1.0 / 60.0
const MAX_TRIANGLES := 3000

var _scene: Node3D


func before_all() -> void:
	SaveStore.use_path(TEST_SAVE)


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	SaveStore.use_path(SaveStore.SAVE_PATH)


func before_each() -> void:
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "")
	_scene = await _instance()
	_scene.set_process(false)
	_scene.fx().set_process(false)


func after_each() -> void:
	VoiceQueue.stop()


func _instance() -> Node3D:
	var scene := (load(SCENE) as PackedScene).instantiate() as Node3D
	add_child_autofree(scene)
	await wait_physics_frames(2)
	return scene


func _setup() -> Dictionary:
	return ContentDB.scenes["wash"]["wash"]


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		_scene.advance(DT)
		t += DT


func _run_until(phase: int, limit := 20.0) -> void:
	var t := 0.0
	while _scene.phase != phase and t < limit:
		_scene.advance(DT)
		t += DT


func _voice_is(id: String) -> bool:
	var stream := VoiceQueue.current_stream()
	return stream != null and stream.resource_path == "res://assets".path_join(ContentDB.voice(id))


func _total_spots() -> int:
	var n := 0
	for part: Dictionary in _setup()["parts"]:
		n += int(part["spots"])
	return n


## 擦掉第 i 块：在它上面按一下再松开。
func _wipe(i: int) -> void:
	var pos: Vector2 = _scene.spot_screen(i)
	assert_true(_scene.touch_down(0, pos))
	_scene.touch_up(0, pos)


func _wipe_all() -> void:
	for i: int in _scene.spots.size():
		if not _scene.spots[i].clean:
			_wipe(i)


func test_every_vehicle_has_every_part_and_stays_under_the_triangle_budget() -> void:
	for i: int in (_setup()["vehicles"] as Array).size():
		_scene.start_round(i)
		var id := str(_scene.vehicle["id"])
		var train := _scene.get_node("Car/Train") as Node3D
		for part: Dictionary in _setup()["parts"]:
			assert_gt(HotspotBinder.match_nodes(train, str(part["node"])).size(), 0, "%s %s" % [id, part["node"]])
		assert_eq(_scene.spots.size(), _total_spots(), id)
		assert_lt(Geo.triangle_count(_scene.get_node("Car")), MAX_TRIANGLES, id)
		for spot: Variant in _scene.spots:
			assert_lte(Geo.triangle_count(spot.node), 20, "%s mud spot" % id)


func test_mud_spots_stay_inside_margins_and_out_of_the_gesture_corner() -> void:
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	for i: int in (_setup()["vehicles"] as Array).size():
		for seed: int in 3:
			_scene.rng.seed = seed
			_scene.start_round(i)
			_scene.skip_to_washing()
			for k: int in _scene.spots.size():
				var p: Vector2 = _scene.spot_screen(k)
				assert_true(safe.has_point(p), "%s spot %d at %s" % [_scene.vehicle["id"], k, p])
				assert_false(ParentGate.ZONE.has_point(p), "spot %d in gesture corner" % k)
				assert_true(_scene.car_rect().has_point(p), "spot %d on the car" % k)


func test_car_drives_in_and_asks_to_wash() -> void:
	assert_eq(_scene.phase, _scene.Phase.ARRIVING)
	_run_until(_scene.Phase.WASHING)
	assert_eq(_scene.phase, _scene.Phase.WASHING)
	assert_true(_voice_is("wash_start"))
	var rect: Rect2 = _scene.car_rect()
	var view := get_viewport().get_visible_rect().size
	assert_almost_eq(rect.size.x / view.x, 0.6, 0.08, "car takes about 60% of the width")


func test_press_on_a_spot_cleans_it_at_once() -> void:
	_scene.skip_to_washing()
	var before: int = _scene.spots_left()
	assert_true(_scene.touch_down(0, _scene.spot_screen(0)))
	assert_true(_scene.spots[0].clean)
	assert_lt(_scene.spots_left(), before)
	assert_true(_scene.fx().sponge_visible, "sponge under the finger")
	_scene.touch_up(0, Vector2.ZERO)
	assert_false(_scene.fx().sponge_visible)


func test_dragging_wipes_spots_along_the_way() -> void:
	_scene.skip_to_washing()
	var a: Vector2 = _scene.spot_screen(0)
	var target := -1
	for i: int in range(1, _scene.spots.size()):
		if (_scene.spot_screen(i) as Vector2).distance_to(a) > _scene.brush_px * 3.0:
			target = i
			break
	assert_gt(target, 0)
	var b: Vector2 = _scene.spot_screen(target)
	_scene.touch_down(0, a)
	_scene.touch_move(0, b)
	assert_true(_scene.spots[target].clean, "a fast swipe still wipes the spot it ends on")
	_scene.touch_up(0, b)


func test_press_off_the_car_is_a_blank_tap() -> void:
	_scene.skip_to_washing()
	var rect: Rect2 = _scene.car_rect()
	var blank := Vector2(rect.get_center().x, minf(rect.end.y + 150.0, get_viewport().get_visible_rect().size.y - 100.0))
	assert_false(_scene.touch_down(0, blank))
	watch_signals(_scene.router())
	_scene.router().press(blank)
	await wait_physics_frames(2)
	assert_signal_emitted(_scene.router(), "missed")
	assert_eq(_scene.spots_left(), _total_spots())


func test_part_clean_says_its_name() -> void:
	_scene.skip_to_washing()
	var part: int = _scene.spots[0].part
	for i: int in _scene.spots.size():
		if _scene.spots[i].part == part:
			_wipe(i)
	assert_true(_voice_is("wash_clean_%s" % _setup()["parts"][part]["hotspot"]))
	assert_eq(PlayLog.last("wash_part")["detail"], {"part": str(_setup()["parts"][part]["hotspot"])})


func test_all_clean_splashes_cheers_and_next_car_comes() -> void:
	_scene.skip_to_washing()
	var first := str(_scene.vehicle["id"])
	_wipe_all()
	assert_eq(_scene.spots_left(), 0)
	_run_until(_scene.Phase.SPLASH, 3.0)
	assert_eq(_scene.phase, _scene.Phase.SPLASH)
	assert_gt(_scene.fx().spray.size.x, 0.0, "spray is on")
	_run_until(_scene.Phase.CHEER, 3.0)
	assert_true(_voice_is("wash_done"))
	_run_until(_scene.Phase.ARRIVING, 10.0)
	assert_eq(_scene.round_index, 1)
	assert_ne(str(_scene.vehicle["id"]), first, "next car is another line")
	assert_eq(_scene.spots_left(), _total_spots(), "the new car is dirty")


func test_presses_while_driving_are_not_scrubs() -> void:
	assert_eq(_scene.phase, _scene.Phase.ARRIVING)
	assert_false(_scene.touch_down(0, _scene.car_rect().get_center()))


func test_idle_hops_a_spot_and_repeats_the_prompt() -> void:
	_scene.skip_to_washing()
	VoiceQueue.stop()
	_run(_scene.IDLE_REPEAT + 0.1)
	assert_true(_voice_is("wash_start"))
	assert_true(_scene.spots.any(func(s: Variant) -> bool: return s.hop > 0.0), "one spot hops")
