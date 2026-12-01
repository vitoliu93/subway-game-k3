extends GutTest

const SCENE := "res://scenes/sandbox/sandbox.tscn"
const HUB_SCENE := "res://scenes/hub/hub.tscn"
const TEST_SAVE := "user://test_sandbox.cfg"
const EDGE_MARGIN := 80.0
const MIN_CELL_PX := 150.0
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


## 跑到 done 返回 true 或超时。
func _run_until(done: Callable, limit := 30.0) -> bool:
	var t := 0.0
	while t < limit:
		if done.call():
			return true
		_scene.advance(DT)
		t += DT
	return done.call()


func _voice_is(id: String) -> bool:
	var stream := VoiceQueue.current_stream()
	return stream != null and stream.resource_path == "res://assets".path_join(ContentDB.voice(id))


func _drag(from: Vector2, to: Vector2) -> void:
	_scene.touch_down(0, from)
	_scene.touch_move(0, from.lerp(to, 0.5))
	_scene.touch_move(0, to)
	_scene.touch_up(0, to)


func _tap(at: Vector2) -> bool:
	var hit: bool = _scene.touch_down(0, at)
	_scene.touch_up(0, at)
	return hit


## 格子里离车身最远的一个角（往里收 25 像素），点块时不点到车。
func _cell_point(cell: Vector2i) -> Vector2:
	var rect: Rect2 = _scene.cell_rect(cell).grow(-25.0)
	var body: Rect2 = _scene.train_body_rect()
	var best := rect.get_center()
	var best_d := -1.0
	for p: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
		var d := p.distance_to(body.get_center()) if body.size != Vector2.ZERO else 0.0
		if not body.has_point(p) and d > best_d:
			best = p
			best_d = d
	return best


func _piece(id: String) -> Dictionary:
	return ContentDB.track_pieces[id]


func _rot(cell: Vector2i) -> int:
	return int(_scene.block_at_cell(cell).p["rot"])


func _steps_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for step: Dictionary in _scene.chain.steps():
		result.append((step["p"] as Dictionary)["at"])
	return result


## 带道岔的环：车库（0,1）往东接到（1,1）的右道岔岔出腿，车从腿进去回到岔尖往北，
## 绕（1,0）（2,0）（3,0）（3,1）（3,2）（2,2）（1,2）一圈，从直腿回到岔尖，一直绕。
## spur 为 true 时（2,0）换成右道岔，岔出腿往南接（2,1）一段竖直道（断头）。
func _build_loop(spur := false) -> void:
	_scene.place("switch_right", Vector2i(1, 1), 1)
	_scene.place("curve", Vector2i(1, 0), 3)
	if spur:
		_scene.place("switch_right", Vector2i(2, 0), 0)
		_scene.place("straight", Vector2i(2, 1), 1)
	else:
		_scene.place("straight", Vector2i(2, 0), 0)
	_scene.place("curve", Vector2i(3, 0), 0)
	_scene.place("straight", Vector2i(3, 1), 1)
	_scene.place("curve", Vector2i(3, 2), 1)
	_scene.place("straight", Vector2i(2, 2), 0)
	_scene.place("curve", Vector2i(1, 2), 2)


# ---------- 道岔的追踪 ----------

## 直道（0,0）→ 右道岔（1,0），直腿接直道（2,0），岔出腿接弯道（1,1）。
func _switch_row(state: int) -> Array[Dictionary]:
	return [
		TrackKit.placement(_piece("straight"), Vector2i(0, 0), 0),
		TrackKit.placement(_piece("switch_right"), Vector2i(1, 0), 0, state),
		TrackKit.placement(_piece("straight"), Vector2i(2, 0), 0),
		TrackKit.placement(_piece("curve"), Vector2i(1, 1), 2),
	]


func test_switch_pieces_are_switches_and_puzzle_pieces_are_not() -> void:
	for id: String in ["straight", "curve", "uturn", "garage"]:
		assert_false(TrackKit.is_switch(_piece(id)), id)
	for id: String in ["switch_right", "switch_left"]:
		assert_true(TrackKit.is_switch(_piece(id)), id)
		assert_eq(TrackKit.switch_port(_piece(id)), 0, id)
		assert_eq(TrackKit.routes_from(_piece(id), 0).size(), 2, id)


func test_switch_state_picks_the_route_from_the_point() -> void:
	var start := {"index": 0, "route": 0, "reverse": false}
	var straight := TrackKit.walk(_switch_row(0), start, 8)
	assert_eq(straight.size(), 2)
	assert_eq(straight[0], {"index": 1, "route": 0, "reverse": false}, "straight route through the switch")
	assert_eq(int(straight[1]["index"]), 2)
	var curve := TrackKit.walk(_switch_row(1), start, 8)
	assert_eq(curve.size(), 2)
	assert_eq(curve[0], {"index": 1, "route": 1, "reverse": false}, "curved route through the switch")
	assert_eq(int(curve[1]["index"]), 3)


func test_trailing_through_a_switch_goes_back_to_the_point_in_any_state() -> void:
	for state: int in 2:
		var row := _switch_row(state)
		var from_leg := TrackKit.walk(row, {"index": 2, "route": 0, "reverse": true}, 1)
		assert_eq(from_leg[0], {"index": 1, "route": 0, "reverse": true}, "straight leg, state %d" % state)
		var from_branch := TrackKit.walk(row, {"index": 3, "route": 0, "reverse": false}, 1)
		assert_eq(from_branch[0], {"index": 1, "route": 1, "reverse": true}, "branch leg, state %d" % state)


func test_trace_follows_switch_state() -> void:
	var closed := TrackKit.trace(_switch_row(0))
	assert_false(closed["closed"], "a switch always leaves one port open")
	assert_eq(int(closed["open_ports"]), 3)
	assert_eq(int((closed["steps"] as Array)[1]["route"]), 0)
	assert_eq(int((TrackKit.trace(_switch_row(1))["steps"] as Array)[1]["route"]), 1)


# ---------- 搭建 ----------

func test_empty_board_from_content() -> void:
	var setup: Dictionary = ContentDB.scenes["sandbox"]["sandbox"]
	assert_eq(_scene.board.size, Vector2i(int(setup["board"][0]), int(setup["board"][1])))
	assert_eq(_scene.tray.size(), (setup["tray"] as Array).size())
	assert_eq(_scene.blocks.size(), 1, "only the garage")
	var garage = _scene.blocks[0]
	assert_true(garage.fixed)
	assert_eq(garage.p["at"], Vector2i(int(setup["garage"]["at"][0]), int(setup["garage"]["at"][1])))
	assert_eq(_scene.follower.car_count(), int(setup["cars"]))
	assert_eq(str(_scene.vehicle["id"]), str(setup["vehicle"]))
	assert_true(_voice_is("sandbox_start"))


func test_drag_from_tray_places_moves_and_deletes() -> void:
	var tray_rect: Rect2 = _scene.tray_rect(_scene.tray_item("straight"))
	_drag(_scene.tray_center("straight"), _scene.cell_center(Vector2i(2, 1)) + Vector2(30.0, -20.0))
	var block = _scene.block_at_cell(Vector2i(2, 1))
	assert_not_null(block, "snapped to the nearest free cell")
	assert_eq(_scene.blocks.size(), 2)
	assert_eq(_scene.tray_rect(_scene.tray_item("straight")), tray_rect, "tray keeps its piece")
	_run(1.0)
	assert_almost_eq(block.node.position.distance_to(_scene.grid_to_world(Vector2(2, 1))), 0.0, 0.01)
	_drag(_scene.cell_center(Vector2i(2, 1)), _scene.cell_center(Vector2i(4, 3)))
	assert_null(_scene.block_at_cell(Vector2i(2, 1)))
	assert_eq(_scene.block_at_cell(Vector2i(4, 3)), block, "moved")
	assert_eq(int(block.p["rot"]), 0, "moving does not turn it")
	_drag(_scene.cell_center(Vector2i(4, 3)), _scene.tray_center("curve"))
	assert_null(_scene.block_at_cell(Vector2i(4, 3)), "dropped on the tray: deleted")
	assert_eq(_scene.blocks.size(), 1)
	assert_eq(_scene.board.blocks.size(), 1)


func test_drop_on_taken_cell_snaps_elsewhere_or_returns() -> void:
	_scene.place("straight", Vector2i(2, 1))
	var curve = _scene.place("curve", Vector2i(4, 1))
	_drag(_scene.cell_center(Vector2i(4, 1)), _scene.cell_center(Vector2i(2, 1)))
	assert_ne(curve.p["at"], Vector2i(2, 1), "cell is taken")
	_drag(_scene.cell_center(curve.p["at"]), Vector2(720.0, 40.0))
	assert_true(_scene.board.has(curve.p), "far from any cell: back on the board")
	_drag(_scene.tray_center("curve"), Vector2(720.0, 40.0))
	assert_eq(_scene.blocks.size(), 3, "new piece dropped nowhere disappears")


func test_tap_on_tray_says_name_and_adds_nothing() -> void:
	assert_true(_tap(_scene.tray_center("uturn")))
	assert_true(_voice_is("piece_uturn"))
	assert_eq(_scene.blocks.size(), 1)


func test_tap_turns_a_piece_on_press() -> void:
	var curve = _scene.place("curve", Vector2i(3, 2))
	_scene.touch_down(0, _scene.cell_center(Vector2i(3, 2)))
	assert_eq(int(curve.p["rot"]), 1, "turns on press")
	_scene.touch_up(0, _scene.cell_center(Vector2i(3, 2)))
	assert_not_null(curve.tween, "elastic turn")
	await wait_seconds(_scene.TURN_TIME + 0.1)
	assert_almost_eq(curve.node.rotation.y, -PI * 0.5, 0.01)
	for k: int in 3:
		_tap(_scene.cell_center(Vector2i(3, 2)))
	assert_eq(int(curve.p["rot"]), 0, "four taps: full circle")
	await wait_seconds(_scene.TURN_TIME + 0.1)
	assert_almost_eq(cos(curve.node.rotation.y), 1.0, 0.001)


func test_tap_turns_a_long_piece_where_it_fits() -> void:
	var u = _scene.place("uturn", Vector2i(4, 3))
	assert_eq(TrackKit.cells(u.p), [Vector2i(4, 3), Vector2i(5, 3)] as Array[Vector2i])
	_tap(_scene.cell_center(Vector2i(4, 3)))
	for c: Vector2i in TrackKit.cells(u.p):
		assert_true(_scene.board.inside(c), str(c))
	assert_eq(int(u.p["rot"]), 1)
	assert_true(TrackKit.cells(u.p).has(Vector2i(4, 3)) or TrackKit.cells(u.p).has(Vector2i(5, 3)), "turns around its own cells")


func test_drag_after_press_undoes_the_turn() -> void:
	var curve = _scene.place("curve", Vector2i(3, 2), 2)
	_drag(_scene.cell_center(Vector2i(3, 2)), _scene.cell_center(Vector2i(4, 0)))
	assert_eq(curve.p["at"], Vector2i(4, 0))
	assert_eq(int(curve.p["rot"]), 2, "a drag is not a turn")


func test_tap_switch_throws_it() -> void:
	var sw = _scene.place("switch_right", Vector2i(3, 1))
	var lever := sw.node.get_node("Lever") as Node3D
	var before := lever.rotation
	assert_true((sw.node.get_node("Lane0") as Node3D).visible)
	assert_false((sw.node.get_node("Lane1") as Node3D).visible)
	_tap(_scene.cell_center(Vector2i(3, 1)))
	assert_eq(TrackKit.state_of(sw.p), 1)
	assert_eq(int(sw.p["rot"]), 0, "tapping a switch does not turn it")
	assert_true(_voice_is("sandbox_switch"))
	assert_false((sw.node.get_node("Lane0") as Node3D).visible)
	assert_true((sw.node.get_node("Lane1") as Node3D).visible)
	await wait_seconds(_scene.TURN_TIME + 0.1)
	assert_almost_eq(lever.rotation.distance_to(BlockBuilder.lever_rotation(sw.piece, 1)), 0.0, 0.01)
	assert_gt(lever.rotation.distance_to(before), 0.5, "lever moved over")
	_tap(_scene.cell_center(Vector2i(3, 1)))
	assert_eq(TrackKit.state_of(sw.p), 0, "and back")


func test_drag_switch_undoes_the_throw() -> void:
	var sw = _scene.place("switch_right", Vector2i(3, 1))
	_drag(_scene.cell_center(Vector2i(3, 1)), _scene.cell_center(Vector2i(5, 3)))
	assert_eq(sw.p["at"], Vector2i(5, 3))
	assert_eq(TrackKit.state_of(sw.p), 0, "a drag is not a throw")
	assert_true((sw.node.get_node("Lane0") as Node3D).visible)
	assert_false(VoiceQueue.is_playing() and _voice_is("sandbox_switch"), "throw voice cut")


func test_switch_turns_itself_to_meet_neighbours() -> void:
	_scene.place("straight", Vector2i(2, 1))
	_scene.place("straight", Vector2i(3, 0), 1)
	_scene.place("straight", Vector2i(3, 2), 1)
	_drag(_scene.tray_center("switch_right"), _scene.cell_center(Vector2i(3, 1)))
	var sw = _scene.block_at_cell(Vector2i(3, 1))
	assert_not_null(sw)
	assert_eq(int(sw.p["rot"]), 1, "point N, legs S and W all connect")
	var placed: Array[Dictionary] = _scene.board.placements()
	assert_eq(TrackKit.connected_ports(placed, placed.find(sw.p)), 3)
	_scene.block_at_cell(Vector2i(3, 0)).p["rot"] = 0
	_drag(_scene.cell_center(Vector2i(3, 1)), _scene.cell_center(Vector2i(3, 1)) + Vector2(40.0, 0.0))
	assert_eq(sw.p["at"], Vector2i(3, 1))
	var best := int(sw.p["rot"])
	_drag(_scene.cell_center(Vector2i(3, 1)), _scene.cell_center(Vector2i(3, 1)) + Vector2(40.0, 0.0))
	assert_ne(int(sw.p["rot"]), best, "dropped back on its cell: next best direction")


func test_garage_cannot_move_or_turn() -> void:
	var garage = _scene.blocks[0]
	var at: Vector2i = garage.p["at"]
	_drag(_scene.cell_center(at), _scene.cell_center(Vector2i(3, 3)))
	assert_eq(garage.p["at"], at)
	assert_eq(int(garage.p["rot"]), 0)


# ---------- 列车 ----------

func test_train_follows_chain_and_stops_at_dead_end() -> void:
	_scene.place("straight", Vector2i(1, 1))
	_scene.place("straight", Vector2i(2, 1))
	assert_eq(_steps_cells(), [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i])
	assert_true(_tap(_scene.train_rect().get_center()))
	assert_true(_scene.running)
	assert_true(_voice_is("sandbox_go"))
	assert_true(_run_until(func() -> bool: return not _scene.running))
	assert_true(_scene.at_dead_end)
	assert_true(_voice_is("sandbox_dead_end"))
	assert_almost_eq(_scene.speed, 0.0, 0.001)
	assert_almost_eq(_scene.remaining(), 0.0, 0.02, "nose stops STOP_GAP before the end")
	var end: Vector3 = _scene.chain.path.position_at(_scene.chain.length())
	assert_almost_eq(end.x, (3.0 - 0.5 - _scene._grid_center.x) * _scene.chain.unit, 0.01, "end of the last straight")


func test_waits_at_dead_end_until_tapped() -> void:
	_scene.place("straight", Vector2i(1, 1))
	_scene.tap_train()
	_run_until(func() -> bool: return _scene.at_dead_end)
	var s: float = _scene.follower.s
	_scene.place("straight", Vector2i(2, 1))
	_run(2.0)
	assert_almost_eq(_scene.follower.s, s, 0.001, "does not drive off on its own")
	_scene.tap_train()
	assert_true(_scene.running)
	_run(1.0)
	assert_gt(_scene.follower.s, s + 1.0)


func test_slows_down_before_the_dead_end() -> void:
	_scene.place("straight", Vector2i(1, 1))
	_scene.place("straight", Vector2i(2, 1))
	_scene.place("straight", Vector2i(3, 1))
	_scene.tap_train()
	var speeds: Array[float] = []
	_run_until(func() -> bool:
		speeds.append(_scene.speed)
		return _scene.at_dead_end)
	assert_almost_eq(speeds.max(), _scene.CRUISE, 0.01, "reaches cruise speed")
	var hardest := 0.0
	for i: int in range(1, speeds.size()):
		if speeds[i - 1] > 1.0:
			hardest = maxf(hardest, speeds[i - 1] - speeds[i])
	assert_gt(hardest, 0.0, "it braked")
	assert_lte(hardest, _scene.DECEL * DT * 1.5, "no sudden stop: brakes gently")


func test_tap_stops_and_starts() -> void:
	_build_loop()
	_scene.tap_train()
	_run(2.0)
	_scene.tap_train()
	assert_false(_scene.running)
	assert_true(_voice_is("sandbox_stop"))
	_run(3.0)
	assert_almost_eq(_scene.speed, 0.0, 0.001)
	_scene.tap_train()
	assert_true(_scene.running)


func test_loop_goes_round_and_round() -> void:
	_build_loop()
	_scene.tap_train()
	_run(60.0)
	assert_true(_scene.running, "never hits a dead end")
	var lap: float = (4.0 * PI * 0.25 + 4.0) * _scene.chain.unit
	assert_gt(_scene.travelled, 3.0 * lap, "three laps and more")
	assert_lt(_scene.chain.segments.size(), 12, "old path behind the train is trimmed")


func test_switch_state_picks_the_way_and_can_be_thrown_while_running() -> void:
	_build_loop(true)
	var sw = _scene.block_at_cell(Vector2i(2, 0))
	_scene.tap_train()
	_run(1.0)
	assert_false(_scene.is_occupied(sw.p))
	_tap(_cell_point(Vector2i(2, 0)))
	assert_eq(TrackKit.state_of(sw.p), 1, "thrown while the train runs")
	assert_true(_run_until(func() -> bool: return _scene.at_dead_end))
	var spur = _scene.block_at_cell(Vector2i(2, 1))
	assert_true(_scene.is_occupied(spur.p), "took the branch into the spur")
	assert_false(_scene.is_occupied(_scene.block_at_cell(Vector2i(3, 0)).p))


func test_switch_straight_keeps_the_loop() -> void:
	_build_loop(true)
	_scene.tap_train()
	_run(40.0)
	assert_true(_scene.running, "switch set straight: stays on the loop")
	assert_false(_scene.at_dead_end)


func test_switch_under_the_train_cannot_be_thrown() -> void:
	_build_loop(true)
	var sw = _scene.block_at_cell(Vector2i(2, 0))
	_scene.tap_train()
	assert_true(_run_until(func() -> bool: return _scene.is_occupied(sw.p)))
	_tap(_cell_point(Vector2i(2, 0)))
	assert_eq(TrackKit.state_of(sw.p), 0, "train is on it")
	assert_true(_voice_is("sandbox_busy"))
	var straight = _scene.block_at_cell(Vector2i(2, 0))
	_drag(_cell_point(Vector2i(2, 0)), _scene.cell_center(Vector2i(5, 3)))
	assert_eq(straight.p["at"], Vector2i(2, 0), "cannot drag it away either")
	assert_true(_run_until(func() -> bool: return not _scene.is_occupied(sw.p)))
	_tap(_cell_point(Vector2i(2, 0)))
	assert_eq(TrackKit.state_of(sw.p), 1, "free again once the train has left")


func test_held_piece_cannot_be_dragged_once_the_train_is_on_it() -> void:
	_build_loop(true)
	var sw = _scene.block_at_cell(Vector2i(2, 0))
	_scene.tap_train()
	_run(1.0)
	var at := _cell_point(Vector2i(2, 0))
	assert_true(_scene.touch_down(0, at))
	assert_eq(TrackKit.state_of(sw.p), 1, "thrown on press")
	assert_true(_run_until(func() -> bool: return _scene.is_occupied(sw.p)))
	_scene.touch_move(0, _scene.cell_center(Vector2i(5, 3)))
	_scene.touch_up(0, _scene.cell_center(Vector2i(5, 3)))
	assert_eq(sw.p["at"], Vector2i(2, 0), "stays under the train")
	assert_true(_scene.board.has(sw.p))
	assert_eq(TrackKit.state_of(sw.p), 1, "the throw stands")
	assert_true(_voice_is("sandbox_busy"))
	assert_true(_run_until(func() -> bool: return _scene.at_dead_end), "train follows the thrown switch into the spur")
	assert_true(_scene.is_occupied(_scene.block_at_cell(Vector2i(2, 1)).p))


func test_dead_end_tap_reverses() -> void:
	_scene.place("straight", Vector2i(1, 1))
	_scene.tap_train()
	_run_until(func() -> bool: return _scene.at_dead_end)
	var lead: Node3D = _scene.follower.cars[0]
	var x := lead.global_position.x
	_scene.tap_train()
	assert_true(_scene.running)
	assert_true(_voice_is("sandbox_reverse"))
	assert_ne(_scene.follower.cars[0], lead, "the last car leads now")
	_run(1.0)
	assert_lt(lead.global_position.x, x, "drives back west")
	assert_true(_run_until(func() -> bool: return _scene.at_dead_end), "stops at the garage bumper")


# ---------- 转向架 ----------

func test_bogies_stay_on_the_path_and_body_points_along_them() -> void:
	_build_loop()
	_scene.tap_train()
	var rails := _scene.get_node("Rails") as Node3D
	var path: PolyPath = _scene.chain.path
	var on_curve := 0
	for frame: int in 600:
		_scene.advance(DT)
		if frame % 20 != 0:
			continue
		var follower: BogieFollower = _scene.follower
		for i: int in follower.car_count():
			var car := follower.cars[i]
			var front := rails.to_local((car.get_node("Bogies/Bogie2") as Node3D).global_position)
			var rear := rails.to_local((car.get_node("Bogies/Bogie1") as Node3D).global_position)
			var want_front := path.position_at(follower.bogie_s(i, true))
			var want_rear := path.position_at(follower.bogie_s(i, false))
			assert_almost_eq(Vector2(front.x - want_front.x, front.z - want_front.z).length(), 0.0, 0.05, "front bogie on the path")
			assert_almost_eq(Vector2(rear.x - want_rear.x, rear.z - want_rear.z).length(), 0.0, 0.05, "rear bogie on the path")
			var chord := Vector3(want_front.x - want_rear.x, 0.0, want_front.z - want_rear.z).normalized()
			var heading := car.transform.basis.x.normalized()
			assert_almost_eq(heading.angle_to(chord), 0.0, 0.01, "body points along the bogie chord")
			var centre := path.position_at(follower.car_s(i))
			var body := rails.to_local(car.global_position)
			if Vector2(body.x - centre.x, body.z - centre.z).length() > 0.05:
				on_curve += 1
	assert_gt(on_curve, 0, "on curves the body sits on the bogie chord, off the centre line")


func test_bogie_follower_on_a_plain_curve() -> void:
	var pts := PackedVector3Array()
	for i: int in 65:
		var a := PI * 0.5 * float(i) / 64.0
		pts.append(Vector3(sin(a), 0.0, 1.0 - cos(a)) * 10.0)
	var path := PolyPath.create(pts)
	assert_almost_eq(path.length(), PI * 5.0, 0.01)
	var root := Node3D.new()
	add_child_autofree(root)
	var vehicle: Dictionary = ContentDB.vehicles.values()[0]
	var line: Dictionary = ContentDB.lines[str(vehicle["line_id"])]
	var train := TrainBuilder.build(root, vehicle, line, 2)
	var follower := BogieFollower.attach(train, TrainBuilder.layout(vehicle), TrainBuilder.WHEEL_RADIUS)
	follower.path = path
	follower.s = 9.0
	follower.apply()
	for i: int in 2:
		var car := follower.cars[i]
		var front: Vector3 = (car.get_node("Bogies/Bogie2") as Node3D).global_position
		var rear: Vector3 = (car.get_node("Bogies/Bogie1") as Node3D).global_position
		for p: Vector3 in [front, rear]:
			var r := Vector2(p.x, p.z - 10.0).length()
			assert_almost_eq(r, 10.0, 0.05, "bogie on the circle")
		var mid := car.global_position
		assert_lt(Vector2(mid.x, mid.z - 10.0).length(), 10.0, "body centre sits on the chord, inside the curve")
		var chord := (path.position_at(follower.bogie_s(i, true)) - path.position_at(follower.bogie_s(i, false))).normalized()
		assert_almost_eq(car.transform.basis.x.angle_to(chord), 0.0, 0.001)
	var wheel := train.get_node("Car1/Wheels").get_child(0) as Node3D
	follower.move(1.0)
	assert_ne(wheel.rotation.z, 0.0, "wheels turn")


# ---------- 布局和首页 ----------

func test_hit_areas_and_margins() -> void:
	var view := get_viewport().get_visible_rect().size
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, view - Vector2.ONE * EDGE_MARGIN * 2.0)
	var button := _scene.get_node("HomeButton") as HomeButton
	var home_rect := Rect2(button.center() - Vector2.ONE * HomeButton.HIT_RADIUS, Vector2.ONE * HomeButton.DIAMETER)
	var rects: Array[Rect2] = []
	for y: int in _scene.board.size.y:
		for x: int in _scene.board.size.x:
			rects.append(_scene.cell_rect(Vector2i(x, y)))
	for item in _scene.tray:
		rects.append(_scene.tray_rect(item))
	for r: Rect2 in rects:
		assert_gte(r.size.x, MIN_CELL_PX, str(r))
		assert_gte(r.size.y, MIN_CELL_PX, str(r))
		assert_true(safe.encloses(r), str(r))
		assert_false(r.intersects(home_rect), "%s overlaps home button" % r)
		assert_false(r.intersects(ParentGate.ZONE), "%s in gesture corner" % r)
	for i: int in _scene.tray.size():
		for k: int in range(i + 1, _scene.tray.size()):
			assert_false(_scene.tray_rect(_scene.tray[i]).intersects(_scene.tray_rect(_scene.tray[k])), "tray pieces overlap")
		assert_gt(_scene.tray_rect(_scene.tray[i]).position.y, _scene.TRAY_TOP_PX, "tray sits below the drop line")
	assert_lt(_scene.cell_rect(Vector2i(0, _scene.board.size.y - 1)).end.y, _scene.TRAY_TOP_PX, "board sits above the drop line")
	assert_true(safe.encloses(_scene.train_rect()))


func test_nothing_pickable_in_gesture_corner() -> void:
	var hits := 0
	var y := 0.0
	while y < ParentGate.ZONE.end.y:
		var x := 0.0
		while x < ParentGate.ZONE.end.x:
			var p := Vector2(x, y)
			if _scene.block_at_cell(_scene.cell_at(p)) != null or _scene.train_rect().has_point(p):
				hits += 1
			for item in _scene.tray:
				if _scene.tray_rect(item).has_point(p):
					hits += 1
			x += 10.0
		y += 10.0
	assert_eq(hits, 0)


func test_blank_press_is_not_swallowed() -> void:
	assert_false(_scene.touch_down(0, _scene.cell_center(Vector2i(4, 2))))
	assert_false(_scene.touch_down(0, Vector2(720.0, 1040.0)))


func test_hub_entry_follows_content_release() -> void:
	var expected := {"v1": false, "v2": false, "": true}
	for release: String in expected:
		SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
		var hub := await _instance(HUB_SCENE)
		assert_eq(hub.has_node("Entries/sandbox"), expected[release], "release '%s'" % release)
		assert_eq(hub.get_node("Entries").get_child_count(), ContentDB.hub_entries(release).size(), release)
		hub.queue_free()
		await wait_process_frames(1)
	assert_eq(ContentDB.hub_entries("").size(), 10)
	assert_eq(int(load("res://scenes/hub/hub.gd").layout_for(9).y), 3, "9 entries in a 3 x 3 grid")
	assert_eq(ContentDB.hub_voice("sandbox"), "voice/go_sandbox.ogg")
