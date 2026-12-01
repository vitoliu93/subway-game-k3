extends GutTest

const SCENE := "res://scenes/puzzle/puzzle.tscn"
const HUB_SCENE := "res://scenes/hub/hub.tscn"
const TEST_SAVE := "user://test_puzzle.cfg"
const EDGE_MARGIN := 80.0
const MIN_BLOCK_PX := 200.0
const DT := 1.0 / 60.0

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
	_run(1.0)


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


func _run_until(phase: int, limit := 30.0) -> void:
	var t := 0.0
	while _scene.phase != phase and t < limit:
		_scene.advance(DT)
		t += DT


func _voice_is(id: String) -> bool:
	var stream := VoiceQueue.current_stream()
	return stream != null and stream.resource_path == "res://assets".path_join(ContentDB.voice(id))


func _drag(from: Vector2, to: Vector2) -> void:
	_scene.touch_down(0, from)
	_scene.touch_move(0, from.lerp(to, 0.5))
	_scene.touch_move(0, to)
	_scene.touch_up(0, to)


func _piece(id: String) -> Dictionary:
	return ContentDB.track_pieces[id]


## 4 个弯道的小圆：左上、右上、右下、左下。
func _ring() -> Array[Dictionary]:
	return [
		TrackKit.placement(_piece("curve"), Vector2i(0, 0), 3),
		TrackKit.placement(_piece("curve"), Vector2i(1, 0), 0),
		TrackKit.placement(_piece("curve"), Vector2i(1, 1), 1),
		TrackKit.placement(_piece("curve"), Vector2i(0, 1), 2),
	]


## 托盘里第一块和某个空槽同形状的块，和那个槽。
func _matching_pair() -> Array:
	for i: int in _scene.empty_slots():
		var slot = _scene.slots[i]
		for block in _scene.tray_blocks():
			if str(block.piece["id"]) == str(slot.placement["piece"]["id"]):
				return [block, slot, i]
	return []


func _fill_all() -> void:
	while not _scene.empty_slots().is_empty() and _scene.phase == _scene.Phase.PLAY:
		var pair := _matching_pair()
		_drag(_scene.block_center(pair[0]), _scene.slot_center(pair[1]))
		_run(0.5)


func _level_index(id: String) -> int:
	var levels := PuzzleLevels.levels()
	for i: int in levels.size():
		if str(levels[i]["id"]) == id:
			return i
	return -1


func test_ring_of_four_curves_is_closed() -> void:
	var trace := TrackKit.trace(_ring())
	assert_true(trace["closed"])
	assert_eq((trace["steps"] as Array).size(), 4)
	assert_eq(int(trace["open_ports"]), 0)


func test_missing_piece_is_open() -> void:
	var ring := _ring()
	ring.remove_at(2)
	var trace := TrackKit.trace(ring)
	assert_false(trace["closed"])
	assert_eq(int(trace["open_ports"]), 2)


func test_wrong_piece_or_turn_is_open() -> void:
	var wrong := _ring()
	wrong[2] = TrackKit.placement(_piece("straight"), Vector2i(1, 1), 0)
	assert_false(TrackKit.trace(wrong)["closed"], "straight where a curve belongs")
	var turned := _ring()
	turned[1] = TrackKit.placement(_piece("curve"), Vector2i(1, 0), 2)
	assert_false(TrackKit.trace(turned)["closed"], "curve facing the wrong way")


func test_overlap_is_not_closed() -> void:
	var ring := _ring()
	ring.append(TrackKit.placement(_piece("curve"), Vector2i(0, 0), 3))
	assert_false(TrackKit.trace(ring)["closed"])


func test_ports_are_rotated_with_the_piece() -> void:
	var u := TrackKit.placement(_piece("uturn"), Vector2i(2, 0), 1)
	assert_eq(TrackKit.cells(u), [Vector2i(2, 0), Vector2i(2, 1)] as Array[Vector2i])
	for port: Dictionary in TrackKit.ports(u):
		assert_eq(int(port["side"]), TrackKit.side_index("W"))


func test_route_points_end_on_ports() -> void:
	for id: String in ContentDB.track_pieces:
		var piece := _piece(id)
		var pts := TrackKit.local_route_points(piece, 0)
		var ends: Array = (piece["routes"] as Array)[0]["ports"]
		for k: int in 2:
			var port: Dictionary = (piece["ports"] as Array)[int(ends[k])]
			var cell: Array = port["cell"]
			var expect := Vector2(float(cell[0]), float(cell[1])) + Vector2(TrackKit.SIDE_VEC[TrackKit.side_index(str(port["side"]))]) * 0.5
			assert_almost_eq(pts[0 if k == 0 else pts.size() - 1].distance_to(expect), 0.0, 0.001, id)


func test_every_content_level_closes_and_tray_covers_the_gaps() -> void:
	var levels := PuzzleLevels.levels()
	assert_eq(levels.size(), ContentDB.puzzles.size())
	assert_gt(levels.size(), 1)
	for lvl: Dictionary in levels:
		assert_true(TrackKit.trace(PuzzleLevels.placements(lvl))["closed"], str(lvl["id"]))
		var slots: Array = lvl["slots"]
		assert_between(slots.size(), 3, 4, str(lvl["id"]))
		var tray: Array = (lvl["tray"] as Array).duplicate()
		for i: int in slots.size():
			if i == int(lvl["fixed"]):
				continue
			var id := str(slots[i]["piece"])
			assert_has(tray, id, str(lvl["id"]))
			tray.erase(id)
		assert_lte(tray.size(), 1, "at most one extra piece")
	assert_eq(PuzzleLevels.level(levels.size()), levels[0], "levels wrap around")


func test_round_is_built_from_content() -> void:
	for i: int in PuzzleLevels.levels().size():
		_scene.start_round(i)
		var lvl := PuzzleLevels.level(i)
		assert_eq(_scene.level, lvl)
		assert_eq(_scene.slots.size(), (lvl["slots"] as Array).size())
		assert_eq(_scene.tray_blocks().size(), (lvl["tray"] as Array).size())
		assert_eq(_scene.empty_slots().size(), (lvl["slots"] as Array).size() - 1, "one piece is already laid")
		assert_false(_scene.current_trace()["closed"])
		assert_not_null(_scene.follower, "train waits on the laid piece")


func test_vehicles_rotate_within_content_release() -> void:
	var v1 := ContentDB.vehicles_up_to("v1")
	for i: int in v1.size() * 2:
		assert_eq(str(PuzzleLevels.vehicle(i, "v1")["release"]), "v1")
	assert_eq(PuzzleLevels.vehicle(v1.size(), "v1"), v1[0], "wraps around")
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var seen := {}
	var all := ContentDB.vehicles_up_to("")
	for i: int in all.size():
		_scene.start_round(i)
		seen[_scene.vehicle["id"]] = true
		assert_not_null(_scene.follower, str(_scene.vehicle["id"]))
		var rect: Rect2 = _scene.train_rect()
		assert_true(safe.encloses(rect), "%s %s" % [_scene.vehicle["id"], rect])
	assert_eq(seen.size(), all.size(), "every vehicle in range gets a turn")


func test_drag_to_matching_slot_snaps_and_turns() -> void:
	var pair := _matching_pair()
	var block = pair[0]
	var slot = pair[1]
	assert_almost_eq(block.node.rotation.y, 0.0, 0.001, "tray pieces lie unturned")
	_drag(_scene.block_center(block), _scene.slot_center(slot) + Vector2(60.0, -40.0))
	assert_eq(slot.block, block)
	assert_eq(block.slot, pair[2])
	assert_true(_voice_is("puzzle_snap"))
	assert_eq(PlayLog.last("puzzle_drop")["detail"], {"piece": str(block.piece["id"]), "result": "snap"})
	_run(1.0)
	assert_almost_eq(block.node.position.distance_to(slot.position), 0.0, 0.01)
	assert_almost_eq(absf(angle_difference(block.node.rotation.y, slot.turn)), 0.0, 0.001, "turned to fit")


func test_wrong_shape_slides_back_and_says_name() -> void:
	_scene.start_round(_level_index("ring_plus"))
	_run(0.5)
	var straight = null
	for block in _scene.tray_blocks():
		if str(block.piece["id"]) == "straight":
			straight = block
	assert_not_null(straight)
	var home: Vector3 = straight.home
	var slot = _scene.slots[_scene.empty_slots()[0]]
	_drag(_scene.block_center(straight), _scene.slot_center(slot))
	assert_null(slot.block)
	assert_eq(straight.slot, -1)
	assert_true(_voice_is("piece_straight"))
	assert_eq(PlayLog.last("puzzle_drop")["detail"], {"piece": "straight", "result": "back"})
	_run(1.0)
	assert_almost_eq(straight.node.position.distance_to(home), 0.0, 0.01, "back in the tray")
	assert_eq(_scene.phase, _scene.Phase.PLAY)


func test_too_far_slides_back_and_says_name() -> void:
	var pair := _matching_pair()
	var block = pair[0]
	var from: Vector2 = _scene.block_center(block)
	_drag(from, from + Vector2(0.0, -60.0))
	assert_eq(block.slot, -1)
	assert_true(_voice_is(str(block.piece["voice"])))
	_run(1.0)
	assert_almost_eq(block.node.position.distance_to(block.home), 0.0, 0.01)


func test_snap_radius() -> void:
	var pair := _matching_pair()
	var snap: float = _scene.SNAP_PX
	var block = pair[0]
	var slot = pair[1]
	var centers: Array[Vector2] = []
	for i: int in _scene.empty_slots():
		if str(_scene.slots[i].placement["piece"]["id"]) == str(block.piece["id"]):
			centers.append(_scene.slot_center(_scene.slots[i]))
	var outside := Vector2.INF
	for k: int in 8:
		var p: Vector2 = _scene.slot_center(slot) + Vector2.RIGHT.rotated(TAU * k / 8.0) * (snap + 30.0)
		if DragHold.nearest(p, centers, snap) < 0:
			outside = p
			break
	assert_ne(outside, Vector2.INF)
	_drag(_scene.block_center(block), outside)
	assert_eq(block.slot, -1, "outside snap radius")
	_run(1.0)
	_drag(_scene.block_center(block), _scene.slot_center(slot) + Vector2(snap - 30.0, 0.0))
	assert_ne(block.slot, -1, "inside snap radius")


func test_closing_the_loop_runs_two_laps_then_next_round() -> void:
	var placed_before: int = _scene.slots.size() - _scene.empty_slots().size()
	assert_eq(placed_before, 1)
	_fill_all()
	assert_true(_scene.current_trace()["closed"])
	assert_eq(_scene.phase, _scene.Phase.CLOSED)
	_run(_scene.FLASH_DELAY + 0.05)
	for block in _scene.blocks:
		for glow: Node3D in BlockBuilder.glows(block.node):
			assert_eq(glow.visible, block.slot >= 0, "laid pieces flash, spare pieces do not")
	_run_until(_scene.Phase.RUN)
	for block in _scene.blocks:
		for glow: Node3D in BlockBuilder.glows(block.node):
			assert_false(glow.visible, "flash is over when the train runs")
	var loop: TrackPath = _scene.loop
	assert_not_null(loop)
	assert_true(loop.closed)
	assert_eq(_scene.follower.track, loop)
	var follower: TrainFollower = _scene.follower
	var lap := loop.length()
	var t := 0.0
	while _scene.travelled < lap + 1.0 and t < 20.0:
		_scene.advance(DT)
		t += DT
	assert_gte(_scene.travelled, lap, "ran a full lap")
	assert_between(follower.s, 0.0, lap, "s wraps on the loop")
	for i: int in follower.car_count():
		var car := follower._cars[i]
		assert_almost_eq(car.global_position.distance_to(loop.position_at(follower.car_progress(i))), 0.0, 0.05, "car %d on the loop" % i)
	_run_until(_scene.Phase.CHEER)
	assert_eq(_scene.phase, _scene.Phase.CHEER)
	assert_gte(_scene.travelled, 2.0 * lap - 0.1, "two laps")
	assert_true(_voice_is("puzzle_done"))
	assert_gt((_scene.get_node("Celebration") as Celebration).pieces.size(), 0)
	_run_until(_scene.Phase.PLAY)
	assert_eq(_scene.round_index, 1)
	assert_eq(_scene.level, PuzzleLevels.level(1))


func test_closure_comes_from_ports_not_from_counting() -> void:
	var empty: Array[int] = _scene.empty_slots()
	for k: int in empty.size() - 1:
		var pair := _matching_pair()
		_drag(_scene.block_center(pair[0]), _scene.slot_center(pair[1]))
		_run(0.3)
		assert_false(_scene.current_trace()["closed"])
		assert_eq(_scene.phase, _scene.Phase.PLAY)
	var pair := _matching_pair()
	_drag(_scene.block_center(pair[0]), _scene.slot_center(pair[1]))
	assert_eq(_scene.phase, _scene.Phase.CLOSED)


func test_tap_names_blocks_and_honks_train() -> void:
	var laid = _scene.blocks[0]
	assert_true(laid.fixed)
	var train_rect: Rect2 = _scene.train_rect()
	assert_true(_scene.touch_down(0, train_rect.get_center()), "train swallows the tap")
	_scene.touch_up(0, train_rect.get_center())
	var block = _scene.tray_blocks()[0]
	assert_true(_scene.touch_down(0, _scene.block_center(block)))
	assert_true(_voice_is(str(block.piece["voice"])), "name on press")
	assert_eq(_scene.held(), block)
	_scene.touch_up(0, _scene.block_center(block))
	assert_null(_scene.held())


func test_running_train_tap_is_swallowed() -> void:
	_fill_all()
	_run_until(_scene.Phase.RUN)
	_run(1.0)
	var at: Vector2 = _scene.train_rect().get_center()
	assert_true(_scene.touch_down(0, at))
	assert_null(_scene.held())


func test_blank_press_is_not_swallowed() -> void:
	assert_false(_scene.touch_down(0, Vector2(1300.0, 600.0)))
	assert_null(_scene.held())


## 每一关：托盘块、已摆好的块、槽位都不小于 200 像素，在 80 像素边距内，不碰回首页按钮和手势区，托盘块互不重叠。
func test_hit_areas_and_margins_for_every_level() -> void:
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var button := _scene.get_node("HomeButton") as HomeButton
	var home_rect := Rect2(button.center() - Vector2.ONE * HomeButton.HIT_RADIUS, Vector2.ONE * HomeButton.DIAMETER)
	for i: int in PuzzleLevels.levels().size():
		_scene.start_round(i)
		_run(1.0)
		var id := str(_scene.level["id"])
		var tray_rects: Array[Rect2] = []
		for block in _scene.blocks:
			var r: Rect2 = _scene.block_rect(block)
			assert_gte(r.size.x, MIN_BLOCK_PX, "%s %s" % [id, block.piece["id"]])
			assert_gte(r.size.y, MIN_BLOCK_PX, "%s %s" % [id, block.piece["id"]])
			assert_true(safe.encloses(r), "%s %s %s" % [id, block.piece["id"], r])
			assert_false(r.intersects(home_rect), "%s overlaps home button" % id)
			assert_false(r.intersects(ParentGate.ZONE), "%s in gesture corner" % id)
			if block.slot < 0:
				for other: Rect2 in tray_rects:
					assert_false(r.intersects(other), "%s tray blocks overlap" % id)
				tray_rects.append(r)
		for slot in _scene.slots:
			assert_true(safe.has_point(_scene.slot_center(slot)), id)
		var train: Rect2 = _scene.train_rect()
		assert_true(safe.encloses(train), "%s train %s" % [id, train])


func test_nothing_pickable_in_gesture_corner() -> void:
	var y := 0.0
	var hits := 0
	while y < ParentGate.ZONE.end.y:
		var x := 0.0
		while x < ParentGate.ZONE.end.x:
			if _scene.block_at(Vector2(x, y)) != null or _scene.train_rect().has_point(Vector2(x, y)):
				hits += 1
			x += 10.0
		y += 10.0
	assert_eq(hits, 0)


func test_hub_entry_follows_content_release() -> void:
	for release: String in ["v1", "v2", ""]:
		SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
		var hub := await _instance(HUB_SCENE)
		var count := ContentDB.hub_entries(release).size()
		assert_eq(hub.get_node("Entries").get_child_count(), count, release)
		assert_eq(hub.has_node("Entries/puzzle"), release != "v1", "puzzle entry from V2 on")
		hub.queue_free()
		await wait_process_frames(1)
	assert_eq(ContentDB.hub_entries("v2").size(), 8)
	assert_eq(int(load("res://scenes/hub/hub.gd").layout_for(7).y), 4, "7 entries in rows of 4 + 3")
	assert_eq(int(load("res://scenes/hub/hub.gd").layout_for(8).y), 4, "8 entries in rows of 4 + 4")
	assert_eq(int(load("res://scenes/hub/hub.gd").layout_for(4).y), 2)
	assert_eq(int(load("res://scenes/hub/hub.gd").layout_for(6).y), 3)
