extends GutTest

const SCENE := "res://scenes/count/count.tscn"
const EDGE_MARGIN := 80.0
const MIN_HIT_PX := 110.0
const MIN_BUTTON_PX := 140.0
const DT := 1.0 / 60.0

var _scene: Node3D
var _now := [1000000]


func before_each() -> void:
	_scene = (load(SCENE) as PackedScene).instantiate()
	add_child_autofree(_scene)
	_scene.set_process(false)
	await wait_physics_frames(2)
	_now[0] = 1000000
	_router().clock = func() -> int: return _now[0]


func after_each() -> void:
	VoiceQueue.stop()


func _router() -> TapRouter:
	return _scene.router()


func _boarding(count: int) -> void:
	_scene.board_target = count
	_scene.skip_to_boarding()
	await wait_physics_frames(2)


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		_scene.advance(DT)
		t += DT


func _run_until(phase: int, limit := 30.0) -> void:
	var t := 0.0
	while _scene.phase != phase and t < limit:
		_scene.advance(DT)
		t += DT


func _screen(node: Node3D) -> Vector2:
	var hotspot := node.get_node("Hotspot") as Hotspot
	return get_viewport().get_camera_3d().unproject_position(hotspot.center())


## 走 TapRouter 的真实拾取：按下、等物理帧解析。
func _tap(pos: Vector2) -> void:
	_now[0] += 1000
	_router().press(pos)
	await wait_physics_frames(2)


func _tap_passenger(node: Node3D) -> void:
	await _tap(_screen(node))


func _projected_rect(hotspot: Hotspot) -> Rect2:
	var camera := get_viewport().get_camera_3d()
	var shape := hotspot.get_child(0) as CollisionShape3D
	var half := hotspot.box_size() * 0.5
	var rect := Rect2(camera.unproject_position(shape.global_transform * -half), Vector2.ZERO)
	for i: int in 8:
		var corner := Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
		rect = rect.expand(camera.unproject_position(shape.global_transform * corner))
	return rect


func _home_rect() -> Rect2:
	var button := _scene.get_node("HomeButton") as HomeButton
	return Rect2(button.center() - Vector2.ONE * HomeButton.HIT_RADIUS, Vector2.ONE * HomeButton.DIAMETER)


func _safe_rect() -> Rect2:
	var view := get_viewport().get_visible_rect().size
	return Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)


func test_rounds_table_comes_from_content() -> void:
	var table: Array = ContentDB.scenes["count"]["rounds"]
	assert_gt(table.size(), 2)
	var rounds := CountRounds.from_scene("count")
	assert_eq(rounds.rows.size(), table.size())
	rounds.rng.seed = 7
	for i: int in table.size() + 3:
		var row: Dictionary = table[mini(i, table.size() - 1)]
		for k: int in 20:
			assert_between(rounds.board_count(i), int(row["board"][0]), int(row["board"][1]), "round %d board" % i)
			assert_between(rounds.alight_count(i), int(row["alight"][0]), int(row["alight"][1]), "round %d alight" % i)
	var custom := CountRounds.new()
	custom.rows.append({"board": [7, 7], "alight": [2, 2]})
	assert_eq(custom.board_count(0), 7)
	assert_eq(custom.alight_count(5), 2)


func test_scene_uses_the_rounds_table() -> void:
	var table: Array = ContentDB.scenes["count"]["rounds"]
	var first: Dictionary = table[0]
	assert_between(_scene.board_target, int(first["board"][0]), int(first["board"][1]))
	assert_eq(_scene.alight_target, 0, "no one gets off in the first round")
	_scene.rounds.rows.clear()
	_scene.rounds.rows.append({"board": [5, 5], "alight": [3, 3]})
	_scene.start_round(4)
	assert_eq(_scene.board_target, 5)
	assert_eq(_scene.alight_target, 3)
	assert_eq(_scene.riders.size(), 3, "arriving train carries the people who get off")


func test_choices_contain_answer_and_two_neighbours() -> void:
	var rounds := CountRounds.new()
	rounds.rng.seed = 3
	for n: int in range(1, 11):
		var c := rounds.choices(n)
		assert_eq(c.size(), 3)
		assert_has(c, n)
		var unique := {}
		for v: int in c:
			assert_between(v, 1, 10)
			unique[v] = true
		assert_eq(unique.size(), 3, str(c))
		assert_lte(c.max() - c.min(), 2, "neighbours of %d: %s" % [n, c])


func test_tap_passenger_boards_and_counts() -> void:
	await _boarding(4)
	assert_eq(_scene.queue().size(), 4)
	var first: Node3D = _scene.queue()[0]
	await _tap_passenger(first)
	assert_eq(_scene.boarded, 1)
	assert_eq(_scene.hud.number, 1)
	assert_eq(_scene.queue().size(), 3)
	assert_eq(_router().bound_ids().size(), 3, "boarded passenger is no longer tappable")
	await _tap_passenger(_scene.queue()[0])
	assert_eq(_scene.boarded, 2)
	assert_eq(_scene.hud.number, 2)
	_run(3.0)
	assert_eq(_scene.walking(), 0)
	assert_eq(_scene.riders.size(), 2, "both sit in the train")


func test_tap_empty_platform_does_not_count() -> void:
	await _boarding(3)
	watch_signals(_router())
	var view := get_viewport().get_visible_rect().size
	await _tap(Vector2(view.x * 0.5, view.y - 120.0))
	assert_signal_emitted(_router(), "missed")
	assert_eq(_scene.boarded, 0)


func test_drag_passenger_into_door_counts_once() -> void:
	await _boarding(3)
	var p: Node3D = _scene.queue()[2]
	var start := _screen(p)
	_scene.touch_down(0, start)
	await _tap(start)
	assert_eq(_scene.boarded, 1)
	var door: Vector2 = _scene.door_screen()
	_scene.touch_move(0, start.lerp(door, 0.5))
	assert_true(_scene.is_holding())
	_scene.touch_move(0, door)
	_scene.touch_up(0, door)
	assert_false(_scene.is_holding())
	assert_eq(_scene.boarded, 1, "drag does not count again")
	assert_almost_eq(p.position.x, _scene.door_point().x, 0.01, "snapped to the door")
	_run(2.0)
	assert_eq(_scene.riders.size(), 1)
	assert_eq(_scene.queue().size(), 2)


func test_second_finger_does_not_strand_the_dragged_passenger() -> void:
	await _boarding(3)
	var a: Node3D = _scene.queue()[0]
	var b: Node3D = _scene.queue()[1]
	var start := _screen(a)
	_scene.touch_down(0, start)
	await _tap(start)
	_scene.touch_move(0, start + Vector2(0.0, 120.0))
	assert_true(_scene.is_holding())
	var b_pos := _screen(b)
	_scene.touch_down(1, b_pos)
	await _tap(b_pos)
	_scene.touch_up(1, b_pos)
	assert_eq(_scene.boarded, 2)
	_scene.touch_up(0, start + Vector2(0.0, 120.0))
	await _tap_passenger(_scene.queue()[0])
	_run_until(_scene.Phase.ASKING)
	assert_eq(_scene.phase, _scene.Phase.ASKING)
	assert_eq(_scene.riders.size(), _scene.boarded, "everyone counted sits in the train")
	assert_eq(_scene.get_node("Queue").get_child_count(), 0, "no one left on the platform")


func test_drag_released_away_from_door_still_boards() -> void:
	await _boarding(2)
	var p: Node3D = _scene.queue()[0]
	var start := _screen(p)
	_scene.touch_down(0, start)
	await _tap(start)
	var far := start + Vector2(0.0, 150.0)
	_scene.touch_move(0, far)
	_scene.touch_up(0, far)
	_run(4.0)
	assert_eq(_scene.boarded, 1)
	assert_eq(_scene.riders.size(), 1)


func test_all_boarded_asks_with_answer_among_three_buttons() -> void:
	await _boarding(5)
	for i: int in 5:
		await _tap_passenger(_scene.queue()[0])
	assert_eq(_scene.boarded, 5)
	_run_until(_scene.Phase.ASKING)
	assert_eq(_scene.phase, _scene.Phase.ASKING)
	assert_eq(_scene.riders.size(), 5)
	var c: Array[int] = _scene.choices()
	assert_eq(c.size(), 3)
	assert_has(c, 5)
	assert_eq(_scene.hud.choices, c)


func test_wrong_answer_recounts_without_penalty_and_keeps_question() -> void:
	await _boarding(3)
	for i: int in 3:
		await _tap_passenger(_scene.queue()[0])
	_run_until(_scene.Phase.ASKING)
	var hud: CountHud = _scene.hud
	var c: Array[int] = _scene.choices().duplicate()
	var wrong := c[0] if c[0] != 3 else c[1]
	assert_true(hud.press(hud.button_center(c.find(wrong))))
	assert_eq(_scene.phase, _scene.Phase.RECOUNT)
	assert_eq(PlayLog.last("count_answer")["detail"], {"value": str(wrong), "answer": "3", "right": "0", "first": "1"})
	assert_true(hud.locked)
	assert_true(hud.press(hud.button_center(c.find(3))), "locked buttons still swallow the tap")
	assert_eq(_scene.phase, _scene.Phase.RECOUNT, "answers wait for the recount")
	var seen := 0
	var t := 0.0
	while _scene.phase == _scene.Phase.RECOUNT and t < 20.0:
		_scene.advance(DT)
		seen = maxi(seen, hud.number)
		t += DT
	assert_eq(seen, 3, "counted every rider again")
	assert_eq(_scene.phase, _scene.Phase.ASKING, "question stays")
	assert_false(hud.locked)
	assert_eq(_scene.choices(), c, "same buttons")
	assert_eq(_scene.boarded, 3, "count unchanged")
	var celebration := _scene.get_node("Celebration") as Celebration
	assert_eq(celebration.pieces.size(), 0, "no celebration for a wrong answer")
	hud.press(hud.button_center(c.find(3)))
	assert_eq(_scene.phase, _scene.Phase.CHEER)
	assert_gt(celebration.pieces.size(), 0)


func test_right_answer_closes_doors_and_next_train_comes() -> void:
	await _boarding(2)
	for i: int in 2:
		await _tap_passenger(_scene.queue()[0])
	_run_until(_scene.Phase.ASKING)
	var hud: CountHud = _scene.hud
	hud.press(hud.button_center(_scene.choices().find(2)))
	var first_vehicle: String = _scene.vehicle["id"]
	_run_until(_scene.Phase.ARRIVING, 40.0)
	assert_eq(_scene.round_index, 1)
	assert_ne(str(_scene.vehicle["id"]), first_vehicle, "next train is another line")
	assert_eq(hud.choices.size(), 0)
	_run_until(_scene.Phase.BOARDING, 40.0)
	assert_eq(_scene.phase, _scene.Phase.BOARDING)


func test_alighting_counts_each_rider() -> void:
	_scene.alight_target = 3
	for i: int in 3:
		_scene._add_rider()
	_scene.skip_to_alighting()
	var seen := 0
	var t := 0.0
	while _scene.phase == _scene.Phase.ALIGHTING and t < 20.0:
		_scene.advance(DT)
		if _scene.hud.alighting:
			seen = maxi(seen, _scene.hud.number)
		t += DT
	assert_eq(_scene.alighted, 3)
	assert_eq(seen, 3, "counted 1, 2, 3 on the way out")
	assert_eq(_scene.riders.size(), 0)
	assert_eq(_scene.phase, _scene.Phase.BOARDING, "then people get on")


func test_passengers_are_big_and_clear_of_edges_corner_and_home() -> void:
	await _boarding(10)
	var camera := get_viewport().get_camera_3d()
	var safe := _safe_rect()
	var home := _home_rect()
	var centers: Array[float] = []
	for p: Node3D in _scene.queue():
		var hotspot := p.get_node("Hotspot") as Hotspot
		var rect := _projected_rect(hotspot)
		assert_gte(rect.size.x, MIN_HIT_PX, "%s width" % p.name)
		assert_gte(rect.size.y, MIN_HIT_PX, "%s height" % p.name)
		assert_true(safe.encloses(rect), "%s %s" % [p.name, rect])
		assert_false(rect.intersects(ParentGate.ZONE), "%s in gesture corner" % p.name)
		assert_false(rect.intersects(home), "%s under home button" % p.name)
		var center := camera.unproject_position(hotspot.center())
		assert_eq(_router().pick(center), hotspot, "%s center picks itself" % p.name)
		centers.append(center.x)
	centers.sort()
	for i: int in range(1, centers.size()):
		assert_gte(centers[i] - centers[i - 1], MIN_HIT_PX, "neighbours %d" % i)


func test_number_buttons_are_big_and_clear_of_edges_corner_and_home() -> void:
	var hud: CountHud = _scene.hud
	var values: Array[int] = [9, 10, 8]
	hud.show_choices(values)
	var safe := _safe_rect()
	for i: int in values.size():
		var rect := hud.button_rect(i)
		assert_gte(rect.size.x, MIN_BUTTON_PX)
		assert_true(safe.encloses(rect), str(rect))
		assert_false(rect.intersects(ParentGate.ZONE))
		assert_false(rect.intersects(_home_rect()))
		for k: int in range(i + 1, values.size()):
			assert_false(rect.intersects(hud.button_rect(k)), "buttons %d and %d overlap" % [i, k])
	assert_false(hud.press(Vector2(720.0, 400.0)), "taps away from buttons pass through")
	hud.hide_choices()
	assert_false(hud.press(hud.button_center(0)), "hidden buttons take no taps")


func test_ask_settings_come_from_content() -> void:
	var ask: Dictionary = ContentDB.scenes["count"].get("ask", {})
	var rounds := CountRounds.from_scene("count")
	assert_eq(rounds.show_after_recount, bool(ask.get("show_after_recount", false)))
	assert_eq(rounds.min_gap, int(ask.get("min_gap", 1)))
	assert_eq(rounds.first_try_advance, bool(ask.get("first_try_advance", false)))


func test_choices_keep_distractors_min_gap_away() -> void:
	var rounds := CountRounds.new()
	rounds.rng.seed = 5
	for gap: int in [2, 3, 4]:
		rounds.min_gap = gap
		for n: int in range(1, 11):
			var c := rounds.choices(n)
			assert_eq(c.size(), 3, "gap %d answer %d: %s" % [gap, n, c])
			assert_has(c, n)
			var unique := {}
			for v: int in c:
				assert_between(v, 1, 10)
				unique[v] = true
				if v != n:
					assert_gte(absi(v - n), gap, "gap %d answer %d: %s" % [gap, n, c])
			assert_eq(unique.size(), 3)


func test_next_round_waits_for_a_first_try_right_answer() -> void:
	var rounds := CountRounds.new()
	assert_eq(rounds.next_round(2, false), 3, "default: always move on")
	rounds.first_try_advance = true
	assert_eq(rounds.next_round(2, false), 2)
	assert_eq(rounds.next_round(2, true), 3)


func test_number_stays_after_recount_and_round_repeats_after_a_miss() -> void:
	_scene.rounds.show_after_recount = true
	_scene.rounds.first_try_advance = true
	await _boarding(3)
	for i: int in 3:
		await _tap_passenger(_scene.queue()[0])
	_run_until(_scene.Phase.ASKING)
	var hud: CountHud = _scene.hud
	assert_eq(hud.number, 0, "hidden on the first ask")
	var c: Array[int] = _scene.choices().duplicate()
	hud.press(hud.button_center(c.find(c[0] if c[0] != 3 else c[1])))
	_run_until(_scene.Phase.ASKING)
	assert_eq(hud.number, 3, "recounted number stays on top")
	hud.press(hud.button_center(c.find(3)))
	assert_eq(_scene.phase, _scene.Phase.CHEER)
	_run_until(_scene.Phase.ARRIVING, 40.0)
	assert_eq(_scene.round_index, 0, "same difficulty again")
	assert_eq(hud.number, 0)


func test_number_hidden_after_recount_when_turned_off() -> void:
	_scene.rounds.show_after_recount = false
	await _boarding(2)
	for i: int in 2:
		await _tap_passenger(_scene.queue()[0])
	_run_until(_scene.Phase.ASKING)
	var hud: CountHud = _scene.hud
	var c: Array[int] = _scene.choices().duplicate()
	hud.press(hud.button_center(c.find(c[0] if c[0] != 2 else c[1])))
	_run_until(_scene.Phase.ASKING)
	assert_eq(hud.number, 0)
