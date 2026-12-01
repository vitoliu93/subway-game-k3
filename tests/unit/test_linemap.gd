extends GutTest

const SCENE := "res://scenes/linemap/linemap.tscn"
const HUB_SCENE := "res://scenes/hub/hub.tscn"
const TEST_SAVE := "user://test_linemap.cfg"
const EDGE_MARGIN := 80.0
const VIEW := Vector2(1440.0, 1080.0)
const MIN_HIT_PX := 120.0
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


## 跑到孩子的车停在站里、不在等红灯。
func _run_until_parked(limit := 30.0) -> void:
	var t := 0.0
	while t < limit and (not _scene.player.is_parked() or _scene.player.is_held() or _scene.route_phase == _scene.RoutePhase.TRANSFER):
		_scene.advance(DT)
		t += DT


func _voice_is(id: String) -> bool:
	var stream := VoiceQueue.current_stream()
	return stream != null and stream.resource_path == "res://assets".path_join(ContentDB.voice(id))


func _queued(id: String) -> bool:
	return _scene._queue.has(id)


## 照着最短走法一步步点：坐一站点相邻站，换线点换乘站旁边的车。
func _follow_plan() -> void:
	var map: LineMap = _scene.route_map
	var plan := map.path(_scene.player.line, _scene.player_station(), _scene.target)
	for i: int in range(1, plan.size()):
		var step: Dictionary = plan[i]
		if int(step["line"]) != _scene.player.line:
			assert_true(map.is_transfer(str(step["station"])), "change line only at a transfer station")
			assert_eq(_scene.transfer_line, int(step["line"]), "the other line's train waits")
			assert_true(_scene.touch_down(0, _scene.transfer_center()))
			_scene.touch_up(0, _scene.transfer_center())
		else:
			_scene.tap_station(str(step["station"]))
		_run_until_parked()


func _route_row() -> Dictionary:
	return ContentDB.linemap("route")


func _build_row() -> Dictionary:
	return ContentDB.linemap("build")


# ---------- 数据 ----------

func test_map_comes_from_content() -> void:
	var row := _route_row()
	var map: LineMap = _scene.route_map
	assert_eq(map.stations.size(), (row["stations"] as Array).size())
	for st: Variant in row["stations"]:
		var info := st as Dictionary
		var at: Array = info["at"]
		assert_eq(map.at(str(info["id"])), Vector2(float(at[0]), float(at[1])), str(info["id"]))
		assert_true(MapIcons.has_kind(str(info["icon"])), "icon %s is drawn" % info["icon"])
	assert_eq(map.lines.size(), 2)
	for i: int in map.lines.size():
		var line: Dictionary = (row["lines"] as Array)[i]
		assert_eq(map.lines[i], PackedStringArray(line["stations"]))
		assert_between(map.lines[i].size(), 3, 5)
		assert_eq(map.colors[i], Color.html(str(ContentDB.lines[str(line["line_id"])]["color"])), "line color from lines.json")
	assert_eq(map.transfers().size(), 1, "exactly one transfer station")
	assert_eq(_scene.signals.lamps.size(), (row["lines"][0]["signals"] as Array).size() + (row["lines"][1]["signals"] as Array).size())


func test_every_station_has_name_and_question_voice() -> void:
	for id: String in _scene.route_map.stations:
		for key: String in ["linemap_name_" + id, "linemap_ask_" + id]:
			assert_ne(ContentDB.voice(key), "", key)


# ---------- 坐地铁 ----------

func test_every_quest_target_is_reachable_and_cross_line_goes_through_transfer() -> void:
	var map: LineMap = _scene.route_map
	for quest: Variant in _route_row()["quests"]:
		var from := str(quest["from"])
		var to := str(quest["to"])
		var plan := map.path(-1, from, to)
		assert_gt(plan.size(), 1, "%s -> %s reachable" % [from, to])
		var same_line := false
		for line: PackedStringArray in map.lines:
			same_line = same_line or (line.has(from) and line.has(to))
		var changes := 0
		for i: int in range(1, plan.size()):
			if int(plan[i]["line"]) != int(plan[i - 1]["line"]):
				changes += 1
				assert_eq(plan[i]["station"], plan[i - 1]["station"], "change line in place")
				assert_true(map.is_transfer(str(plan[i]["station"])))
			else:
				assert_true(map.is_adjacent(int(plan[i]["line"]), str(plan[i - 1]["station"]), str(plan[i]["station"])), "one stop at a time")
		assert_eq(changes, 0 if same_line else 1, "%s -> %s" % [from, to])


func test_quest_starts_at_from_station_and_asks_target() -> void:
	_scene.start_quest(0)
	var quest: Dictionary = _route_row()["quests"][0]
	assert_eq(_scene.player_station(), str(quest["from"]))
	assert_eq(_scene.target, str(quest["to"]))
	assert_true(_voice_is("linemap_ask_" + str(quest["to"])))


func test_train_only_moves_to_adjacent_station() -> void:
	_scene.start_quest(0)
	var map: LineMap = _scene.route_map
	var line: int = _scene.player.line
	var here: String = _scene.player_station()
	var at := map.index_on(line, here)
	for id: String in map.stations:
		if id == here or map.is_adjacent(line, here, id):
			continue
		_scene.tap_station(id)
		_scene.advance(DT)
		assert_true(_scene.player.is_parked() and not _scene.player.is_held(), "%s is not next to %s" % [id, here])
		assert_eq(_scene.player_station(), here)
		assert_true(_voice_is("linemap_name_" + id), "far station only says its name")
	var next := map.lines[line][at + 1 if at + 1 < map.lines[line].size() else at - 1]
	_scene.auto_train.auto = false
	_scene.tap_station(next)
	assert_false(_scene.player.is_parked())
	_run_until_parked()
	assert_eq(_scene.player_station(), next)
	assert_true(_voice_is("linemap_name_" + next), "arrival says the station name")


func test_other_line_needs_transfer() -> void:
	_scene.start_quest(0)
	var map: LineMap = _scene.route_map
	var other := 1 - int(_scene.player.line)
	for id: String in map.lines[other]:
		if map.is_transfer(id):
			continue
		_scene.tap_station(id)
		_scene.advance(DT)
		assert_eq(_scene.player.line, 1 - other, "still on own line after tapping %s" % id)
		assert_true(_scene.player.is_parked())


func test_cross_line_quest_prompts_transfer_and_arrives_after_it() -> void:
	var quests: Array = _route_row()["quests"]
	var map: LineMap = _scene.route_map
	var index := -1
	for i: int in quests.size():
		var from := str(quests[i]["from"])
		var to := str(quests[i]["to"])
		if map.lines_at(from)[0] != map.lines_at(to)[0]:
			index = i
			break
	assert_gt(index, -1, "content has a cross-line quest")
	_scene.start_quest(index)
	_scene.auto_train.auto = false
	var transfer := map.transfers()[0]
	var plan := map.path(_scene.player.line, _scene.player_station(), _scene.target)
	for i: int in range(1, plan.size()):
		var step: Dictionary = plan[i]
		if str(step["station"]) == transfer and int(step["line"]) == _scene.player.line:
			_scene.tap_station(transfer)
			_run_until_parked()
			assert_true(_voice_is("linemap_name_" + transfer))
			assert_true(_queued("linemap_transfer_here"), "transfer prompt follows the name")
			assert_gt(_scene.transfer_line, -1)
			_run(3.0)
			assert_true(_voice_is("linemap_transfer_here"))
			break
		_scene.tap_station(str(step["station"]))
		_run_until_parked()
	var line_before: int = _scene.player.line
	_scene.touch_down(0, _scene.transfer_center())
	assert_eq(_scene.route_phase, _scene.RoutePhase.TRANSFER)
	_run_until_parked()
	assert_eq(_scene.route_phase, _scene.RoutePhase.PLAY)
	assert_ne(_scene.player.line, line_before, "now on the other line")
	assert_eq(_scene.player_station(), transfer)
	assert_true(_voice_is("linemap_transfer_done"))
	_follow_plan()
	assert_eq(_scene.player_station(), _scene.target)
	assert_eq(_scene.route_phase, _scene.RoutePhase.CHEER)
	assert_false(_scene._celebration.pieces.is_empty(), "celebration plays")
	_run(1.5)
	assert_true(_voice_is("linemap_arrive"))
	_run(_scene.CHEER_TIME)
	assert_eq(_scene.quest_index, index + 1, "next quest")
	assert_eq(_scene.route_phase, _scene.RoutePhase.PLAY)


func test_every_quest_can_be_finished_with_the_auto_train_running() -> void:
	var quests: Array = _route_row()["quests"]
	for i: int in quests.size():
		_scene.start_quest(i)
		_follow_plan()
		assert_eq(_scene.player_station(), str(quests[i]["to"]), "quest %d" % i)
		assert_eq(_scene.route_phase, _scene.RoutePhase.CHEER, "quest %d" % i)


# ---------- 信号 ----------

func test_block_signal_red_when_section_held_green_when_clear() -> void:
	var signals := BlockSignals.new()
	signals.lamps[Vector2i(0, 0)] = Vector2.ZERO
	var a := MapTrain.create(0, 3, 0, 1.0)
	var b := MapTrain.create(0, 3, 1, 1.0)
	signals.trains.append_array([a, b])
	assert_false(signals.is_red(0, 0))
	assert_eq(b.go(0, signals), MapTrain.Event.DEPARTED)
	assert_true(signals.is_red(0, 0), "train in section: red")
	assert_eq(a.go(1, signals), MapTrain.Event.BLOCKED, "stop at red")
	assert_true(a.is_held())
	assert_eq(a.pos, 0.0, "waits in the station")
	var events: Array[int] = []
	for i: int in 120:
		events.append(b.step(DT, signals))
		var e := a.step(DT, signals)
		if e == MapTrain.Event.DEPARTED:
			break
	assert_true(events.has(MapTrain.Event.ARRIVED), "other train left the section")
	assert_false(a.is_held(), "green: goes by itself")
	assert_false(a.is_parked())
	assert_eq(a.section, 0)


func test_unguarded_section_never_blocks() -> void:
	var signals := BlockSignals.new()
	var a := MapTrain.create(0, 3, 0, 1.0)
	var b := MapTrain.create(0, 3, 1, 1.0)
	signals.trains.append_array([a, b])
	b.go(0, signals)
	assert_false(signals.is_red(0, 0))
	assert_eq(a.go(1, signals), MapTrain.Event.DEPARTED)


func test_player_stops_at_red_and_goes_on_green() -> void:
	_scene.start_quest(0)
	var line: int = _scene.player.line
	var at: int = _scene.player.station_index()
	var next := at + 1
	var section := mini(at, next)
	assert_true(_scene.signals.is_guarded(line, section), "content has a lamp here")
	assert_eq(_scene.auto_train.line, line, "auto train runs on the player's line")
	_scene.place_auto(section + 0.5, 1 if at < next else -1)
	assert_true(_scene.signals.is_red(line, section))
	_scene.tap_station(_scene.route_map.lines[line][next])
	assert_true(_scene.player.is_held(), "red: wait")
	assert_true(_voice_is("linemap_red"))
	_run(0.3)
	assert_eq(_scene.player.pos, float(at), "stays in front of the signal")
	var t := 0.0
	while _scene.player.is_parked() and t < 10.0:
		_scene.advance(DT)
		t += DT
	assert_false(_scene.player.is_parked(), "went after the section cleared")
	assert_ne(_scene.auto_train.section, section, "auto train left the section")
	assert_true(_voice_is("linemap_green"))


## 区间里的车：占着这个区间的，加上位置落在区间里的（换乘站旁边等着的车也算）。
func _occupants(key: Vector2i) -> int:
	var n := 0
	for train: MapTrain in _scene.signals.trains:
		if train.line != key.x:
			continue
		if train.section == key.y or (train.pos > key.y + 0.001 and train.pos < key.y + 0.999):
			n += 1
	return n


func test_two_trains_never_share_a_guarded_section() -> void:
	var map: LineMap = _scene.route_map
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad: PackedStringArray = []
	var quests: int = (_route_row()["quests"] as Array).size()
	for q: int in quests:
		_scene.start_quest(q)
		for i: int in 60 * 40:
			if i % 40 == 0 and _scene.route_phase == _scene.RoutePhase.PLAY and _scene.player.is_parked():
				if _scene.transfer_line >= 0 and rng.randf() < 0.5:
					_scene.do_transfer()
				else:
					var ids := map.lines[_scene.player.line]
					var k: int = clampi(_scene.player.station_index() + (1 if rng.randf() < 0.5 else -1), 0, ids.size() - 1)
					_scene.tap_station(ids[k])
			_scene.advance(DT)
			for key: Vector2i in _scene.signals.lamps:
				if _occupants(key) > 1:
					bad.append("quest %d frame %d section %s" % [q, i, key])
	assert_eq(bad.size(), 0, ", ".join(bad.slice(0, 5)))


func test_waiting_transfer_train_holds_its_section() -> void:
	var map: LineMap = _scene.route_map
	var transfer := map.transfers()[0]
	var quests: Array = _route_row()["quests"]
	for q: int in quests.size():
		var from := str(quests[q]["from"])
		if map.lines_at(from)[0] == _scene.auto_train.line:
			continue
		_scene.start_quest(q)
		_scene.auto_train.auto = false
		var plan := map.path(_scene.player.line, from, transfer)
		for i: int in range(1, plan.size()):
			_scene.tap_station(str(plan[i]["station"]))
			_run_until_parked()
		assert_eq(_scene.player_station(), transfer)
		var waiting: MapTrain = _scene.transfer_train
		assert_not_null(waiting)
		assert_true(_scene.signals.trains.has(waiting))
		assert_true(_scene.signals.is_red(waiting.line, waiting.section), "its section shows red")
		var station := roundi(waiting.pos)
		var far := waiting.section if waiting.section < station else waiting.section + 1
		_scene.auto_train.line = waiting.line
		_scene.auto_train.stops = map.lines[waiting.line].size()
		_scene.auto_train.pos = float(far)
		_scene.auto_train.target = -1
		_scene.auto_train.section = -1
		assert_eq(_scene.auto_train.go(station, _scene.signals), MapTrain.Event.BLOCKED, "auto train waits for it")
		return
	fail_test("no quest starts off the auto train's line")


func test_tap_signal_says_rule() -> void:
	var key: Vector2i = _scene.signals.lamps.keys()[0]
	assert_true(_scene.touch_down(0, _scene.signals.lamps[key]))
	assert_true(_voice_is("linemap_signal"))


# ---------- 搭线路 ----------

func _drag(from: Vector2, to: Vector2) -> void:
	_scene.touch_down(0, from)
	_scene.touch_move(0, from.lerp(to, 0.5))
	_scene.touch_move(0, to)
	_scene.touch_up(0, to)


func _drag_stations(from: String, to: String, offset := Vector2.ZERO) -> void:
	_drag(_scene.board_map.at(from), _scene.board_map.at(to) + offset)


## 跑完这条线：记下列车每次停站的站。
func _run_line() -> PackedStringArray:
	var stops: PackedStringArray = []
	var t := 0.0
	var last := -1
	while _scene.build_phase != _scene.BuildPhase.DRAW and _scene.build_phase != _scene.BuildPhase.CHEER and t < 30.0:
		_scene.advance(DT)
		t += DT
		var train: MapTrain = _scene.run_train
		if train != null and train.is_parked() and train.station_index() != last:
			last = train.station_index()
			stops.append(_scene.board_map.lines[train.line][last])
	return stops


func test_build_board_comes_from_content() -> void:
	_scene.set_mode(_scene.Mode.BUILD)
	var stations: Array = _build_row()["stations"]
	assert_between(stations.size(), 4, 6)
	assert_eq(_scene.board_map.stations.size(), stations.size())
	for row: Variant in stations:
		var at: Array = row["at"]
		assert_eq(_scene.board_map.at(str(row["station"])), Vector2(float(at[0]), float(at[1])))
	assert_true(_scene.build_button.active)
	assert_false(_scene.route_button.active)


func test_build_drag_snaps_and_only_extends_from_ends() -> void:
	_scene.set_mode(_scene.Mode.BUILD)
	var ids: PackedStringArray = _scene.builder.stations
	_drag_stations(ids[0], ids[1], Vector2(60.0, -50.0))
	assert_eq(_scene.builder.current(), PackedStringArray([ids[0], ids[1]]), "dropped near a station: snaps")
	_drag(_scene.board_map.at(ids[1]), Vector2(720.0, 1040.0))
	assert_eq(_scene.builder.current().size(), 2, "dropped far away: nothing")
	_drag_stations(ids[1], ids[0])
	assert_eq(_scene.builder.current().size(), 2, "station already on the line")
	_drag_stations(ids[2], ids[3])
	assert_eq(_scene.builder.current().size(), 2, "not from an end")
	_drag_stations(ids[0], ids[2])
	assert_eq(_scene.builder.current(), PackedStringArray([ids[2], ids[0], ids[1]]), "grows from the first end too")


func test_build_two_lines_shared_station_becomes_transfer_and_trains_run() -> void:
	_scene.set_mode(_scene.Mode.BUILD)
	var ids: PackedStringArray = _scene.builder.stations
	var per: int = _scene.builder.per_line
	for i: int in per - 1:
		_drag_stations(ids[i], ids[i + 1])
	assert_true(_scene.builder.is_line_done())
	assert_eq(_scene.build_phase, _scene.BuildPhase.READY)
	var first: PackedStringArray = _scene.builder.lines[0].duplicate()
	assert_eq(_run_line(), first, "train calls at every station of the new line in order")
	assert_eq(_scene.build_phase, _scene.BuildPhase.DRAW)
	assert_eq(_scene.builder.pen(), 1, "next pen")
	assert_true(_voice_is("linemap_build_next"))
	_drag_stations(ids[per], ids[per - 1])
	assert_true(_scene.board_map.is_transfer(ids[per - 1]), "shared station is a transfer")
	assert_eq(_scene.builder.transfers(), PackedStringArray([ids[per - 1]]))
	assert_true(_queued("linemap_build_transfer"))
	var rest := ids[per + 1] if per + 1 < ids.size() else ids[0]
	_drag_stations(ids[per - 1], rest)
	var second: PackedStringArray = _scene.builder.lines[1].duplicate()
	assert_eq(_run_line(), second)
	assert_eq(_scene.build_phase, _scene.BuildPhase.CHEER)
	assert_true(_voice_is("linemap_build_done"))
	_run(_scene.BUILD_CHEER_TIME + DT)
	assert_eq(_scene.build_phase, _scene.BuildPhase.DRAW)
	assert_true(_scene.builder.current().is_empty(), "fresh board")


func test_line_builder_rules() -> void:
	var b := LineBuilder.create(PackedStringArray(["a", "b", "c", "d", "e"]), 3, 2)
	assert_true(b.can_start("c"), "empty line: any station")
	assert_true(b.connect_stations("a", "b")["added"])
	assert_false(b.can_start("c"))
	assert_false(b.connect_stations("a", "a")["added"])
	assert_true(b.connect_stations("b", "c")["added"])
	assert_true(b.is_line_done())
	assert_false(b.can_start("a"), "done line takes no more")
	assert_true(b.next_pen())
	var r: Dictionary = b.connect_stations("d", "b")
	assert_true(r["added"])
	assert_eq(r["transfers"], PackedStringArray(["b"]))
	assert_true(b.connect_stations("b", "e")["added"])
	assert_true(b.is_all_done())
	assert_false(b.next_pen())


# ---------- 点击区和边距 ----------

func _overlap(a: Dictionary, b: Dictionary) -> bool:
	if a.has("rect") and b.has("rect"):
		return (a["rect"] as Rect2).intersects(b["rect"])
	if a.has("rect") or b.has("rect"):
		var rect: Rect2 = a["rect"] if a.has("rect") else b["rect"]
		var circle := b if a.has("rect") else a
		var c: Vector2 = circle["center"]
		var nearest := c.clamp(rect.position, rect.end)
		return nearest.distance_to(c) < float(circle["radius"])
	return (a["center"] as Vector2).distance_to(b["center"]) < float(a["radius"]) + float(b["radius"])


func _bounds(t: Dictionary) -> Rect2:
	if t.has("rect"):
		return t["rect"]
	var r := float(t["radius"])
	return Rect2(t["center"] - Vector2(r, r), Vector2(r, r) * 2.0)


func test_targets_are_big_inside_margins_and_apart() -> void:
	assert_gte(_scene.DOT_HIT * 2.0, MIN_HIT_PX)
	assert_gte(_scene.TRAIN_HIT * 2.0, MIN_HIT_PX)
	assert_gte(_scene.LAMP_HIT * 2.0, MIN_HIT_PX)
	assert_gte(_scene.CARD_SIZE, MIN_HIT_PX)
	var home := _scene.get_node("HomeButton") as HomeButton
	var home_target := {"name": "home", "center": home.center(), "radius": HomeButton.HIT_RADIUS}
	var gate := {"name": "gate", "rect": ParentGate.ZONE}
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, VIEW - Vector2.ONE * EDGE_MARGIN * 2.0)
	for mode: int in [_scene.Mode.ROUTE, _scene.Mode.BUILD]:
		_scene.set_mode(mode, false)
		var targets: Array[Dictionary] = _scene.fixed_targets()
		for t: Dictionary in targets:
			var name := "%d %s" % [mode, t["name"]]
			if not str(t["name"]).ends_with("Button"):
				assert_true(safe.encloses(_bounds(t)), name + " inside margin")
			assert_false(_overlap(t, home_target), name + " clear of home button")
			assert_false(_overlap(t, gate), name + " clear of parent gate")
		for i: int in targets.size():
			for k: int in range(i + 1, targets.size()):
				assert_false(_overlap(targets[i], targets[k]), "%d %s / %s" % [mode, targets[i]["name"], targets[k]["name"]])


func test_trains_stay_inside_margins_on_every_section() -> void:
	var map: LineMap = _scene.route_map
	var safe := Rect2(Vector2.ONE * EDGE_MARGIN, VIEW - Vector2.ONE * EDGE_MARGIN * 2.0)
	for line: int in map.lines.size():
		for step: int in (map.lines[line].size() - 1) * 4 + 1:
			var c := map.point_on(line, step / 4.0)
			var r: float = _scene.TRAIN_HIT
			assert_true(safe.encloses(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)), "line %d at %.2f" % [line, step / 4.0])


func test_same_mode_button_keeps_the_drawing() -> void:
	_scene.set_mode(_scene.Mode.BUILD)
	var ids: PackedStringArray = _scene.builder.stations
	_drag_stations(ids[0], ids[1])
	_scene.build_button.pressed.emit()
	assert_eq(_scene.builder.current().size(), 2)
	assert_true(_voice_is("linemap_mode_build"))


func test_mode_buttons_switch_modes() -> void:
	assert_eq(_scene.mode, _scene.Mode.ROUTE)
	_scene.build_button.pressed.emit()
	assert_eq(_scene.mode, _scene.Mode.BUILD)
	assert_true(_voice_is("linemap_mode_build"))
	_scene.route_button.pressed.emit()
	assert_eq(_scene.mode, _scene.Mode.ROUTE)
	assert_true(_voice_is("linemap_mode_route"))


# ---------- 首页 ----------

func test_hub_entry_follows_content_release() -> void:
	var expected := {"v1": false, "v2": false, "": true}
	for release: String in expected:
		SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, release)
		var hub := await _instance(HUB_SCENE)
		assert_eq(hub.has_node("Entries/linemap"), expected[release], "release '%s'" % release)
		hub.queue_free()
		await wait_process_frames(1)
	assert_eq(ContentDB.hub_entries("").size(), 10)
	assert_eq(ContentDB.hub_voice("linemap"), "voice/go_linemap.ogg")


# ---------- 地图背景 ----------

## 真实触摸：从窗口坐标注入，先过场景的 _input，没按中的交给 TapRouter。两次之间隔开去抖。
func _touch_at(pos: Vector2) -> void:
	var window_pos := get_viewport().get_screen_transform() * pos
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = window_pos
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_physics_frames(2)
	await wait_seconds(0.2)


func test_backdrop_draws_under_the_map_and_takes_no_input() -> void:
	var backdrop: MapBackdrop = _scene.backdrop
	var canvas := _scene.get_node("Map/Canvas") as Control
	assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_lt(backdrop.get_index(), canvas.get_index(), "drawn before the lines")
	assert_false((_route_row().get("backdrop", {}) as Dictionary).is_empty())
	assert_false((_build_row().get("backdrop", {}) as Dictionary).is_empty())


## 在河、绿地、街道上点空白，照旧是点空白：TapRouter 发 missed（涟漪、空白音效、触点日志）。
func test_tap_on_backdrop_is_still_a_blank_tap() -> void:
	var spots := {
		_scene.Mode.ROUTE: [Vector2(200.0, 290.0), Vector2(1220.0, 720.0), Vector2(1320.0, 400.0)],
		_scene.Mode.BUILD: [Vector2(800.0, 200.0), Vector2(1000.0, 900.0), Vector2(840.0, 600.0)],
	}
	for m: int in spots:
		_scene.set_mode(m, false)
		for pos: Vector2 in spots[m]:
			assert_false(_scene.touch_down(0, pos), "%s is blank in mode %d" % [pos, m])
			_scene.touch_up(0, pos)
			watch_signals(_scene._router)
			await _touch_at(pos)
			assert_signal_emitted(_scene._router, "missed", "%s mode %d" % [pos, m])
