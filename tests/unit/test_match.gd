extends GutTest

const SCENE := "res://scenes/match/match.tscn"
const HUB_SCENE := "res://scenes/hub/hub.tscn"
const TEST_SAVE := "user://test_match.cfg"
const EDGE_MARGIN := 80.0
const MIN_HIT_PX := 140.0
const DT := 1.0 / 60.0
const RANGES: Array[String] = ["v1", ""]
const ORDERS: Array = [[0, 1, 2], [1, 2, 0], [2, 0, 1]]

var _scene: Node3D


func before_all() -> void:
	SaveStore.use_path(TEST_SAVE)


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	SaveStore.use_path(SaveStore.SAVE_PATH)


func before_each() -> void:
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "")
	_scene = await _instance(SCENE)
	_scene.set_process(false)
	_run(1.5)


func after_each() -> void:
	VoiceQueue.stop()


func _instance(path: String) -> Node3D:
	var scene := (load(path) as PackedScene).instantiate() as Node3D
	add_child_autofree(scene)
	await wait_physics_frames(2)
	return scene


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


func _train_center(pair: int) -> Vector2:
	return _scene.train_hit_rect(_scene.train_piece(pair)).get_center()


func _sign_center(pair: int) -> Vector2:
	return _scene.sign_center(_scene.sign_piece(pair))


func _drag(finger: int, from: Vector2, to: Vector2) -> void:
	_scene.touch_down(finger, from)
	_scene.touch_move(finger, from.lerp(to, 0.5))
	_scene.touch_move(finger, to)
	_scene.touch_up(finger, to)


func _line_id(pair: int) -> String:
	return str(_scene.picked[pair]["line"]["id"])


func _vehicle_id(pair: int) -> String:
	return str(_scene.picked[pair]["vehicle"]["id"])


## 换成内容范围 release 的一局。
func _restart(release: String) -> void:
	SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
	_scene.queue_free()
	_scene = await _instance(SCENE)
	_scene.set_process(false)
	_run(1.5)


func test_pool_follows_content_release_and_skips_lines_without_number() -> void:
	for release: String in RANGES:
		var pool := MatchRounds.pool_for(release)
		assert_gte(pool.size(), MatchRounds.PAIRS, release)
		var lines := {}
		for entry: Dictionary in pool:
			var line: Dictionary = entry["line"]
			var vehicle: Dictionary = entry["vehicle"]
			assert_ne(line["number"], null, str(line["id"]))
			assert_eq(str(vehicle["line_id"]), str(line["id"]))
			assert_ne(str(vehicle["car_type"]), "APM")
			if not release.is_empty():
				assert_lte(str(vehicle["release"]), release, str(vehicle["id"]))
			lines[line["id"]] = true
		assert_eq(lines.size(), pool.size(), "one vehicle per line")
		assert_false(lines.has("sh_LPJ"))
	assert_gt(MatchRounds.pool_for("").size(), MatchRounds.pool_for("v1").size())


func test_picks_three_distinct_lines_in_range_far_apart_first() -> void:
	for release: String in RANGES:
		var rounds := MatchRounds.from_scene("match", release)
		assert_eq(rounds.far_rounds, int(ContentDB.scenes["match"]["pick"]["far_rounds"]))
		assert_gt(rounds.far_rounds, 0)
		var allowed := {}
		for entry: Dictionary in rounds.pool:
			allowed[entry["line"]["id"]] = true
		rounds.rng.seed = 11
		for i: int in [0, 1, 2, rounds.far_rounds - 1, rounds.far_rounds, rounds.far_rounds + 4]:
			for k: int in 20:
				var picked := rounds.pick(i)
				assert_eq(picked.size(), MatchRounds.PAIRS)
				var ids := {}
				for entry: Dictionary in picked:
					assert_true(allowed.has(entry["line"]["id"]), "%s in %s" % [entry["line"]["id"], release])
					ids[entry["line"]["id"]] = true
				assert_eq(ids.size(), MatchRounds.PAIRS, "no repeats")
				if rounds.wants_far(i):
					assert_gte(MatchRounds.min_gap(picked), rounds.far_gap, "round %d far apart" % i)


func test_far_pick_falls_back_when_colors_are_too_close() -> void:
	var rounds := MatchRounds.from_scene("match", "v1")
	rounds.far_gap = 10.0
	var picked := rounds.pick(0)
	assert_eq(picked.size(), MatchRounds.PAIRS)


func test_train_order_never_matches_sign_order() -> void:
	var rounds := MatchRounds.new()
	rounds.rng.seed = 5
	for k: int in 50:
		var order := rounds.order(3)
		assert_eq(order.size(), 3)
		assert_false(order[0] == 0 and order[1] == 1 and order[2] == 2, str(order))
		assert_has(order, 0)
		assert_has(order, 1)
		assert_has(order, 2)


func test_scene_starts_with_three_signs_and_trains() -> void:
	assert_eq(_scene.picked.size(), 3)
	assert_eq(_scene.signs.size(), 3)
	assert_eq(_scene.trains.size(), 3)
	assert_eq(_scene.get_node("Signs").get_child_count(), 3)
	for pair: int in 3:
		var number := _scene.train_piece(pair).node.find_child("Number", true, false) as Node3D
		if number != null:
			assert_false(number.visible, "nose number hidden before matching")


func test_drag_train_onto_its_sign_snaps_and_says_right_line() -> void:
	var train = _scene.train_piece(0)
	_drag(0, _train_center(0), _sign_center(0))
	assert_true(train.matched)
	assert_eq(PlayLog.last("match_drop")["detail"], {"item": "train:" + _line_id(0), "result": "snap"})
	assert_true(_scene.sign_piece(0).matched)
	assert_eq(_scene.matched_count, 1)
	assert_true(_voice_is("match_right_" + _line_id(0)))
	_run(1.0)
	assert_almost_eq(train.node.position.distance_to(_scene.slot_position(0, train)), 0.0, 0.01, "snapped beside the sign")
	var rect: Rect2 = _scene.train_rect(train)
	assert_gt(rect.position.x, _sign_center(0).x, "train sits right of the sign")
	assert_almost_eq(rect.get_center().y, _sign_center(0).y, 4.0)


func test_drag_sign_onto_its_train_also_matches() -> void:
	_drag(0, _sign_center(1), _train_center(1))
	assert_true(_scene.train_piece(1).matched)
	assert_true(_voice_is("match_right_" + _line_id(1)))
	_run(1.0)
	assert_almost_eq(_scene.sign_piece(1).node.position.distance_to(_scene.sign_piece(1).home), 0.0, 0.01, "sign goes back home")


func test_wrong_drop_springs_back_and_says_train_name_without_penalty() -> void:
	var train = _scene.train_piece(0)
	var home: Vector3 = train.home
	_drag(0, _train_center(0), _sign_center(1))
	assert_false(train.matched)
	assert_eq(PlayLog.last("match_drop")["detail"]["result"], "wrong")
	assert_eq(_scene.matched_count, 0)
	assert_eq(_scene.phase, _scene.Phase.PLAY)
	assert_true(_voice_is("museum_name_" + _vehicle_id(0)))
	_run(1.0)
	assert_almost_eq(train.node.position.distance_to(home), 0.0, 0.01, "back home")
	_drag(0, _train_center(0), _sign_center(0))
	assert_true(train.matched, "can still match after a wrong try")


func test_wrong_sign_drop_says_sign_name() -> void:
	_drag(0, _sign_center(2), _train_center(0))
	assert_false(_scene.sign_piece(2).matched)
	assert_true(_voice_is("sign_" + _line_id(2)))


## 拖牌子：手指离车头点击区中心在吸附半径内就吸，外面不吸。
func test_snap_radius() -> void:
	var snap: float = _scene.SNAP_PX
	_drag(0, _sign_center(0), _train_center(0) + Vector2(snap - 10.0, 0.0))
	assert_true(_scene.sign_piece(0).matched, "inside snap radius")
	_run(1.0)
	_drag(0, _sign_center(1), _train_center(1) + Vector2(snap + 20.0, 0.0))
	assert_false(_scene.sign_piece(1).matched, "outside snap radius")


func test_train_snaps_when_its_nose_reaches_the_sign() -> void:
	var train = _scene.train_piece(2)
	var from := _train_center(2)
	var nose_offset: Vector2 = _scene.nose(train) - from
	var drop: Vector2 = _sign_center(2) - nose_offset + Vector2(_scene.SNAP_PX - 20.0, 0.0)
	assert_gt(drop.distance_to(_sign_center(2)), _scene.SNAP_PX, "finger itself is too far")
	_drag(0, from, drop)
	assert_true(train.matched, "nose within snap radius")


func test_train_dropped_far_from_any_sign_goes_home_quietly() -> void:
	var train = _scene.train_piece(0)
	var from := _train_center(0)
	_scene.touch_down(0, from)
	VoiceQueue.stop()
	var to := from + Vector2(-40.0, 0.0)
	_scene.touch_move(0, to)
	_scene.touch_up(0, to)
	assert_false(train.matched)
	assert_eq(PlayLog.last("match_drop")["detail"]["result"], "none")
	assert_false(VoiceQueue.is_playing(), "no voice for a drop without target")


func test_three_pairs_cheer_drive_off_and_start_next_round() -> void:
	for pair: int in 3:
		_drag(0, _train_center(pair), _sign_center(pair))
		_run(0.5)
	assert_eq(_scene.matched_count, 3)
	assert_eq(_scene.phase, _scene.Phase.DONE)
	_run_until(_scene.Phase.CHEER)
	assert_eq(_scene.phase, _scene.Phase.CHEER)
	assert_true(_voice_is("match_done"))
	assert_gt((_scene.get_node("Celebration") as Celebration).pieces.size(), 0)
	_run_until(_scene.Phase.DEPART)
	var x0: float = _scene.train_piece(0).node.position.x
	_run(0.5)
	assert_lt(_scene.train_piece(0).node.position.x, x0, "trains drive off to the left")
	_run_until(_scene.Phase.PLAY)
	assert_eq(_scene.round_index, 1)
	assert_eq(_scene.matched_count, 0)
	assert_eq(_scene.trains.size(), 3)
	for t in _scene.trains:
		assert_false(t.matched)


func test_tap_plays_name_on_press_and_picks_up() -> void:
	var train = _scene.train_piece(1)
	var home: Vector3 = train.home
	assert_true(_scene.touch_down(0, _train_center(1)))
	assert_true(_voice_is("museum_name_" + _vehicle_id(1)), "name on press, not on release")
	assert_gt(train.node.scale.x, 1.0, "picked up a little bigger")
	_scene.touch_up(0, _train_center(1))
	assert_almost_eq(train.node.scale.x, 1.0, 0.001)
	_run(1.0)
	assert_almost_eq(train.node.position.distance_to(home), 0.0, 0.01, "a tap does not move it")
	assert_true(_scene.touch_down(0, _sign_center(2)))
	assert_true(_voice_is("sign_" + _line_id(2)))
	_scene.touch_up(0, _sign_center(2))


func test_blank_press_is_not_swallowed() -> void:
	assert_false(_scene.touch_down(0, Vector2(720.0, 1000.0)))
	assert_null(_scene.held())


func test_second_finger_is_ignored() -> void:
	var a = _scene.train_piece(0)
	var b = _scene.train_piece(1)
	var b_home: Vector3 = b.home
	var from := _train_center(0)
	_scene.touch_down(0, from)
	_scene.touch_move(0, from + Vector2(-60.0, 0.0))
	assert_true(_scene.is_holding())
	assert_true(_scene.touch_down(1, _train_center(1)), "second finger swallowed")
	assert_true(_voice_is("museum_name_" + _vehicle_id(0)), "second finger plays nothing")
	_scene.touch_move(1, _sign_center(1))
	_scene.touch_up(1, _sign_center(1))
	assert_eq(_scene.held(), a)
	assert_false(b.matched)
	assert_almost_eq(b.node.scale.x, 1.0, 0.001)
	_run(0.5)
	assert_almost_eq(b.node.position.distance_to(b_home), 0.0, 0.01)
	_scene.touch_move(0, _sign_center(0))
	_scene.touch_up(0, _sign_center(0))
	assert_true(a.matched)


func test_matched_pieces_cannot_be_dragged_but_still_say_name() -> void:
	_drag(0, _train_center(0), _sign_center(0))
	_run(1.0)
	var train = _scene.train_piece(0)
	var slot: Vector3 = train.node.position
	var at := _scene.train_hit_rect(train).get_center() as Vector2
	assert_true(_scene.touch_down(0, at))
	assert_true(_voice_is("museum_name_" + _vehicle_id(0)))
	_scene.touch_move(0, at + Vector2(0.0, 200.0))
	_scene.touch_up(0, at + Vector2(0.0, 200.0))
	_run(1.0)
	assert_almost_eq(train.node.position.distance_to(slot), 0.0, 0.01)


## 每辆可选车型在右边三行、在左边配好的位置，都要满足点击区和边距规则。
func test_hit_areas_and_margins_for_every_vehicle() -> void:
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var button := _scene.get_node("HomeButton") as HomeButton
	var home_rect := Rect2(button.center() - Vector2.ONE * HomeButton.HIT_RADIUS, Vector2.ONE * HomeButton.DIAMETER)
	var pool := MatchRounds.pool_for("")
	var start := 0
	while start < pool.size():
		var chunk: Array[Dictionary] = []
		for i: int in MatchRounds.PAIRS:
			chunk.append(pool[(start + i) % pool.size()])
		start += MatchRounds.PAIRS
		for o: Array in ORDERS:
			var order: Array[int] = []
			order.assign(o)
			_scene.start_round(0, chunk, order)
			_run(1.5)
			for pair: int in 3:
				var id := str(chunk[pair]["vehicle"]["id"])
				var sign = _scene.sign_piece(pair)
				var c: Vector2 = _scene.sign_center(sign)
				var r: float = _scene.SIGN_HIT_RADIUS
				assert_gte(r * 2.0, MIN_HIT_PX)
				assert_true(safe.encloses(Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0)), "sign %d" % pair)
				assert_gt(c.distance_to(ParentGate.ZONE.end), r, "sign clear of gesture corner")
				var train = _scene.train_piece(pair)
				for where: String in ["home", "slot"]:
					train.node.position = train.home if where == "home" else _scene.slot_position(pair, train)
					var hit: Rect2 = _scene.train_hit_rect(train)
					assert_gte(hit.size.x, MIN_HIT_PX, id)
					assert_gte(hit.size.y, MIN_HIT_PX, id)
					assert_true(safe.encloses(hit), "%s %s %s" % [id, where, hit])
					assert_false(hit.intersects(home_rect), "%s %s overlaps home button" % [id, where])
					assert_false(hit.intersects(ParentGate.ZONE), "%s %s in gesture corner" % [id, where])
				train.node.position = train.home


func test_nothing_pickable_in_gesture_corner() -> void:
	var hits := 0
	var y := 0.0
	while y < ParentGate.ZONE.end.y:
		var x := 0.0
		while x < ParentGate.ZONE.end.x:
			if _scene.piece_at(Vector2(x, y)) != null:
				hits += 1
			x += 10.0
		y += 10.0
	assert_eq(hits, 0)


func test_v1_range_uses_only_v1_lines() -> void:
	await _restart("v1")
	for k: int in 10:
		_scene.start_round(k)
		for entry: Dictionary in _scene.picked:
			assert_eq(str(entry["vehicle"]["release"]), "v1")
			assert_eq(str(entry["line"]["release"]), "v1")


func test_hub_entry_count_follows_content_release() -> void:
	var expected := {"v1": 5, "v2": 8, "": ContentDB.hub_entries("").size()}
	for release: String in RANGES:
		SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
		var hub := await _instance(HUB_SCENE)
		assert_eq(hub.get_node("Entries").get_child_count(), int(expected[release]), release)
		assert_eq(hub.has_node("Entries/match"), release != "v1", "match entry from V2 on")
		hub.queue_free()
		await wait_process_frames(1)


func test_last_right_line_is_not_cut_by_cheer() -> void:
	for pair: int in 3:
		_drag(0, _train_center(pair), _sign_center(pair))
	assert_eq(_scene.phase, _scene.Phase.DONE)
	_run(_scene.DONE_DELAY + 0.1)
	if VoiceQueue.is_playing():
		assert_eq(_scene.phase, _scene.Phase.DONE, "waits for the right line")
	_run(_scene.DONE_LIMIT)
	assert_ne(_scene.phase, _scene.Phase.DONE, "cheers at the latest after DONE_LIMIT")


## 任何时刻（除了手里拿着的那辆）两辆车头车的屏幕矩形都不相交：每辆可选车型、每种行序、每种配对先后。
func test_trains_never_overlap_while_matching() -> void:
	var pool := MatchRounds.pool_for("")
	var sequences: Array = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
	var start := 0
	var overlaps: Array[String] = []
	while start < pool.size():
		var chunk: Array[Dictionary] = []
		for i: int in MatchRounds.PAIRS:
			chunk.append(pool[(start + i) % pool.size()])
		start += MatchRounds.PAIRS
		for o: Array in ORDERS:
			var order: Array[int] = []
			order.assign(o)
			for seq: Array in sequences:
				_scene.start_round(0, chunk, order)
				_run(1.5)
				for pair: int in seq:
					_drag(0, _train_center(pair), _sign_center(pair))
					for frame: int in 60:
						_scene.advance(DT)
						var where := "%s order %s seq %s after pair %d frame %d" % [chunk.map(func(c: Dictionary) -> String: return c["vehicle"]["id"]), o, seq, pair, frame]
						var clash := _first_overlap()
						if not clash.is_empty() and overlaps.size() < 5:
							overlaps.append(where + ": " + clash)
	for o: String in overlaps:
		gut.p(o)
	assert_eq(overlaps.size(), 0)


func _first_overlap() -> String:
	for a: int in 3:
		for b: int in range(a + 1, 3):
			var ra: Rect2 = _scene.train_rect(_scene.train_piece(a))
			var rb: Rect2 = _scene.train_rect(_scene.train_piece(b))
			if ra.intersects(rb):
				return "train %d %s vs train %d %s" % [a, ra, b, rb]
	return ""
