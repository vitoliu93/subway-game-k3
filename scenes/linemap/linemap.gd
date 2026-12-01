extends Node3D
## 线路图。两种模式，左下角两个模式按钮切换：
## 坐地铁：两条线、一个换乘站。语音出题「我们去有船的站」，点相邻站车就开过去，到站报站名。
## 停在换乘站时另一条线的车在旁边等，点它小人跳过去，换成那条线。到目标站庆祝，下一题。
## 1 号线上还有一列自动车。车要进的区间有别的车就亮红灯，在站里等，区间空了变绿自动出发。
## 搭线路：从一站拖到另一站画线段，一条线连满就跑一趟、每站报站名；第二条线和第一条共享的站变成换乘站。
## 地图画在 CanvasLayer 上，坐标是 1440×1080 设计像素，来自 linemap.json。
## 按下即响应，不经过 TapRouter 的去抖；没点中东西的交给空行的 TapRouter，出涟漪和空白音效。
## 位置相关的运动全部走 advance(delta)。

enum Mode { ROUTE, BUILD }
enum RoutePhase { PLAY, TRANSFER, CHEER }
enum BuildPhase { DRAW, READY, RUN, CHEER }

## 拖线时手里拿着的起点站。
class Grab:
	var station := ""

const SCENE_ID := "linemap"
const MAP_LAYER := 1
const LINE_WIDTH := 22.0
const DOT_RADIUS := 24.0
const TRANSFER_RADIUS := 36.0
## 点击区半径：站点、列车、信号灯。直径都不小于 120 像素。
const DOT_HIT := 62.0
const TRAIN_HIT := 62.0
const LAMP_HIT := 60.0
const CARD_SIZE := 130.0
## 卡片中心离站点的距离：正方向 CARD_GAP，斜方向两个分量各 CARD_DIAG。
const CARD_GAP := 130.0
const CARD_DIAG := 120.0
const SIDES: Dictionary[String, Vector2] = {
	"N": Vector2(0, -1), "E": Vector2(1, 0), "S": Vector2(0, 1), "W": Vector2(-1, 0),
	"NE": Vector2(1, -1), "NW": Vector2(-1, -1), "SE": Vector2(1, 1), "SW": Vector2(-1, 1),
}
## 题目卡片：左上家长区右边，画目标站的图案，点它重播题目。
const BUBBLE_CENTER := Vector2(460.0, 160.0)
const BUBBLE_SIZE := 150.0
const MODE_Y := 925.0
const MODE_X: Array[float] = [155.0, 345.0]
const SNAP_PX := 130.0
const TRAIN_SPEED := 0.5
const RUN_SPEED := 0.7
const RUN_DWELL := 0.7
## 换乘时另一条线的车停在换乘站旁边，离站这么多个区间。
const TRANSFER_PARK := 0.45
const HOP_TIME := 0.6
const HOP_HEIGHT := 70.0
const CHEER_TIME := 3.5
const BUILD_CHEER_TIME := 4.0
const IDLE_REPEAT := 12.0
const HINT_TIME := 2.0
const TAP_FLASH := 0.5
const VOICE_GAP := 0.15
const AUTO_SCALE := 0.85
const PERSON_SCALE := 0.7

const VOICE_MODE := {Mode.ROUTE: "linemap_mode_route", Mode.BUILD: "linemap_mode_build"}
const VOICE_TRANSFER_HERE := "linemap_transfer_here"
const VOICE_TRANSFER_DONE := "linemap_transfer_done"
const VOICE_ARRIVE := "linemap_arrive"
const VOICE_RED := "linemap_red"
const VOICE_GREEN := "linemap_green"
const VOICE_SIGNAL := "linemap_signal"
const VOICE_BUILD_START := "linemap_build_start"
const VOICE_BUILD_TRANSFER := "linemap_build_transfer"
const VOICE_BUILD_NEXT := "linemap_build_next"
const VOICE_BUILD_DONE := "linemap_build_done"

var mode := Mode.ROUTE
var route_phase := RoutePhase.PLAY
var build_phase := BuildPhase.DRAW
var route_row: Dictionary = {}
var build_row: Dictionary = {}
var route_map: LineMap
var backdrop: MapBackdrop
var board_map: LineMap
var signals: BlockSignals
var player: MapTrain
var auto_train: MapTrain
var quest_index := 0
var target := ""
## 换乘站旁边等着的另一条线的车：线和位置；没有时 line 为 -1。
var transfer_line := -1
var transfer_pos := 0.0
var transfer_heading := 1
var transfer_train: MapTrain
var builder: LineBuilder
var run_train: MapTrain
var pen_colors: Array[Color] = []
var route_button: ModeButton
var build_button: ModeButton

var _router: TapRouter
var _celebration: Celebration
var _canvas: Control
var _drag := DragHold.new()
var _drag_pos := Vector2.ZERO
var _phase_time := 0.0
var _idle := 0.0
var _clock := 0.0
var _queue: Array[String] = []
var _voice_left := 0.0
var _hint := ""
var _hint_left := 0.0
var _hop_from := Vector2.ZERO
var _run_rest := 0.0
var _no_signals := BlockSignals.new()


func _ready() -> void:
	route_row = ContentDB.linemap("route")
	build_row = ContentDB.linemap("build")
	route_map = LineMap.from_route(route_row)
	for id: Variant in build_row.get("pens", []):
		pen_colors.append(LineMap.line_color(str(id)))
	var layer := CanvasLayer.new()
	layer.name = "Map"
	layer.layer = MAP_LAYER
	add_child(layer)
	backdrop = MapBackdrop.new()
	layer.add_child(backdrop)
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_map)
	layer.add_child(_canvas)
	_preload_audio()
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	var no_rows: Array[Dictionary] = []
	_router.setup(self, no_rows, ContentDB.miss_sfx(SCENE_ID))
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	_celebration = Celebration.attach(self, ContentDB.scene_sfx(SCENE_ID, "cheer"))
	route_button = ModeButton.attach(self, ModeButton.Icon.ROUTE, Vector2(MODE_X[0], MODE_Y))
	route_button.pressed.connect(_on_mode_pressed.bind(Mode.ROUTE))
	build_button = ModeButton.attach(self, ModeButton.Icon.BUILD, Vector2(MODE_X[1], MODE_Y))
	build_button.pressed.connect(_on_mode_pressed.bind(Mode.BUILD))
	HomeButton.attach(self)
	set_mode(Mode.ROUTE, false)


func _process(delta: float) -> void:
	advance(delta)


func router() -> TapRouter:
	return _router


## 按模式按钮：已在这个模式只重播模式语音，画了一半的线不清掉。
func _on_mode_pressed(next: Mode) -> void:
	if next == mode:
		_say([VOICE_MODE[next]])
		return
	set_mode(next)


## 切模式：从头开始这个模式。speak 为 false 时不播模式语音（开场直接出题）。
func set_mode(next: Mode, speak := true) -> void:
	mode = next
	route_button.active = next == Mode.ROUTE
	build_button.active = next == Mode.BUILD
	_drag.clear()
	_queue.clear()
	_hint = ""
	VoiceQueue.stop()
	if next == Mode.ROUTE:
		start_quest(0 if not speak else quest_index, speak)
	else:
		start_build(speak)


func current_map() -> LineMap:
	return route_map if mode == Mode.ROUTE else board_map


# ---------- 坐地铁 ----------

## 出第 index 道题：孩子的车放到起点站，自动车放回起点，播题目。
func start_quest(index: int, after_mode_voice := false) -> void:
	backdrop.show_row(route_row)
	var quests: Array = route_row.get("quests", [])
	quest_index = index % quests.size()
	var quest: Dictionary = quests[quest_index]
	target = str(quest["to"])
	var from := str(quest["from"])
	var line := route_map.lines_at(from)[0]
	signals = BlockSignals.from_route(route_row)
	transfer_train = null
	transfer_line = -1
	player = MapTrain.create(line, route_map.lines[line].size(), route_map.index_on(line, from), TRAIN_SPEED)
	signals.trains.append(player)
	auto_train = null
	var auto: Dictionary = route_row.get("auto_train", {})
	if not auto.is_empty():
		var auto_line := _line_index(str(auto["line"]))
		auto_train = MapTrain.create(auto_line, route_map.lines[auto_line].size(), int(auto["start"]), float(auto["speed"]))
		auto_train.auto = true
		auto_train.dwell = float(auto["dwell"])
		auto_train.heading = -1 if auto_train.station_index() >= auto_train.stops - 1 else 1
		signals.trains.append(auto_train)
	_set_route_phase(RoutePhase.PLAY)
	_update_transfer()
	_idle = 0.0
	var voices: Array[String] = []
	if after_mode_voice:
		voices.append(VOICE_MODE[Mode.ROUTE])
	voices.append(_ask_voice())
	_say(voices)


## 把自动车摆到 line 线的 pos 处（pos 带小数时在区间里，占着这个区间）。测试和截图用。
func place_auto(pos: float, heading: int) -> void:
	auto_train.pos = pos
	auto_train.heading = heading
	auto_train.held = -1
	if is_equal_approx(pos, roundf(pos)):
		auto_train.target = -1
		auto_train.section = -1
	else:
		auto_train.target = floori(pos) + (1 if heading > 0 else 0)
		auto_train.section = floori(pos)


func player_station() -> String:
	var i := player.station_index()
	return route_map.lines[player.line][i] if i >= 0 else ""


## 点站：车停着、点的是同一条线上的相邻站，就开过去；别的只报站名。
func tap_station(id: String) -> void:
	_idle = 0.0
	if mode == Mode.BUILD:
		_say([_name_voice(id)])
		return
	var here := player_station()
	if route_phase == RoutePhase.PLAY and here != "" and route_map.is_adjacent(player.line, here, id):
		_drive_to(route_map.index_on(player.line, id))
		return
	var voices: Array[String] = [_name_voice(id)]
	_show_hint("station:" + id, TAP_FLASH)
	if id != here and transfer_line >= 0 and route_map.lines[transfer_line].has(id):
		voices.append(VOICE_TRANSFER_HERE)
		_show_hint("transfer")
	_say(voices)


## 点换乘站旁边等着的车：小人跳过去，换成那条线的车。
func do_transfer() -> void:
	if transfer_line < 0 or route_phase != RoutePhase.PLAY:
		return
	_idle = 0.0
	_hop_from = train_center(player)
	signals.trains.erase(player)
	player = transfer_train
	player.target = roundi(player.pos)
	transfer_train = null
	transfer_line = -1
	_hint = ""
	_play_sfx("hop")
	_set_route_phase(RoutePhase.TRANSFER)


func _drive_to(index: int) -> void:
	var event := player.go(index, signals)
	if event == MapTrain.Event.BLOCKED:
		_play_sfx("signal")
		_say([VOICE_RED])
		_show_hint("lamp:%d:%d" % [player.line, mini(index, player.station_index())])
	elif event == MapTrain.Event.DEPARTED:
		_departed()


func _departed() -> void:
	_clear_transfer()
	_hint = ""
	_play_sfx("run")


func _arrive() -> void:
	var here := player_station()
	_idle = 0.0
	if here == target:
		_say([_name_voice(here), VOICE_ARRIVE])
		_celebration.play(route_map.at(here))
		_set_route_phase(RoutePhase.CHEER)
		return
	_update_transfer()
	var voices: Array[String] = [_name_voice(here)]
	if transfer_line >= 0 and not route_map.lines[player.line].has(target) and route_map.lines[transfer_line].has(target):
		voices.append(VOICE_TRANSFER_HERE)
		_show_hint("transfer")
	_say(voices)


## 停在换乘站时，另一条线的车停在旁边的区间里，占着这个区间（和别的车一样守闭塞）。
## 先往去目标那一头摆，不顺路就往站序号大的一头；那一头的区间有车就换另一头。
func _update_transfer() -> void:
	_clear_transfer()
	var here := player_station()
	if here == "" or not route_map.is_transfer(here):
		return
	for line: int in route_map.lines_at(here):
		if line == player.line:
			continue
		var at := route_map.index_on(line, here)
		var stops := route_map.lines[line].size()
		var wanted: Array[int] = [1, -1]
		var plan := route_map.path(line, here, target)
		if plan.size() > 1 and int(plan[1]["line"]) == line:
			wanted.push_front(signi(route_map.index_on(line, str(plan[1]["station"])) - at))
		var sides: Array[int] = []
		for side: int in wanted:
			if not sides.has(side) and at + side >= 0 and at + side < stops:
				sides.append(side)
		var pick := sides[0]
		for side: int in sides:
			if signals.holder(line, mini(at, at + side)) == null:
				pick = side
				break
		transfer_train = MapTrain.create(line, stops, at, TRAIN_SPEED)
		transfer_train.pos = at + pick * TRANSFER_PARK
		transfer_train.heading = pick
		if signals.holder(line, mini(at, at + pick)) == null:
			transfer_train.section = mini(at, at + pick)
		signals.trains.append(transfer_train)
		transfer_line = line
		transfer_pos = transfer_train.pos
		transfer_heading = pick
		return


func _clear_transfer() -> void:
	if transfer_train != null:
		signals.trains.erase(transfer_train)
	transfer_train = null
	transfer_line = -1


## 空闲提示：下一步该点的站或该换的车闪一下。
func _hint_next() -> void:
	var here := player_station()
	if here == "":
		return
	var plan := route_map.path(player.line, here, target)
	if plan.size() < 2:
		return
	if int(plan[1]["line"]) != player.line:
		_show_hint("transfer")
	else:
		_show_hint("station:" + str(plan[1]["station"]))


func _advance_route(delta: float) -> void:
	if auto_train != null:
		auto_train.step(delta, signals)
	match route_phase:
		RoutePhase.PLAY:
			var waiting := player.is_held()
			var event := player.step(delta, signals)
			if event == MapTrain.Event.DEPARTED and waiting:
				_say([VOICE_GREEN])
				_departed()
			elif event == MapTrain.Event.ARRIVED:
				_arrive()
			if player.is_parked() and not player.is_held() and _queue.is_empty():
				_idle += delta
				if _idle >= IDLE_REPEAT:
					_idle = 0.0
					_say([_ask_voice()])
					_hint_next()
		RoutePhase.TRANSFER:
			player.step(delta, signals)
			if _phase_time >= HOP_TIME and player.is_parked():
				_set_route_phase(RoutePhase.PLAY)
				_say([VOICE_TRANSFER_DONE])
		RoutePhase.CHEER:
			if _phase_time >= CHEER_TIME:
				start_quest(quest_index + 1)


# ---------- 搭线路 ----------

## 清空重来：站摆好，笔用第一种颜色。
func start_build(speak := true) -> void:
	backdrop.show_row(build_row)
	var ids: PackedStringArray = []
	board_map = LineMap.new()
	for row: Variant in build_row.get("stations", []):
		var info := row as Dictionary
		var id := str(info["station"])
		var st: Dictionary = route_map.stations[id].duplicate()
		st["at"] = info["at"]
		st["card"] = info["card"]
		board_map.add_station(st)
		ids.append(id)
	builder = LineBuilder.create(ids, int(build_row.get("stations_per_line", 3)), pen_colors.size())
	run_train = null
	_set_build_phase(BuildPhase.DRAW)
	var voices: Array[String] = []
	if speak:
		voices.append(VOICE_MODE[Mode.BUILD])
	voices.append(VOICE_BUILD_START)
	_say(voices)


## 接一段：from → to。接上返回 true。
func connect_stations(from: String, to: String) -> bool:
	var result := builder.connect_stations(from, to)
	if not result["added"]:
		return false
	_play_sfx("snap")
	_rebuild_board_lines()
	var voices: Array[String] = [_name_voice(to)]
	if not (result["transfers"] as PackedStringArray).is_empty():
		voices.append(VOICE_BUILD_TRANSFER)
	_say(voices)
	if builder.is_line_done():
		_set_build_phase(BuildPhase.READY)
	return true


func _rebuild_board_lines() -> void:
	board_map.lines.clear()
	board_map.colors.clear()
	for i: int in builder.lines.size():
		if builder.lines[i].size() >= 2:
			board_map.add_line(builder.lines[i], pen_colors[i])


func _advance_build(delta: float) -> void:
	match build_phase:
		BuildPhase.READY:
			if _queue.is_empty() and _voice_left <= 0.0:
				var line := builder.pen()
				run_train = MapTrain.create(line, board_map.lines[line].size(), 0, RUN_SPEED)
				_play_sfx("horn")
				_say([_name_voice(board_map.lines[line][0])])
				_run_rest = 0.0
				_set_build_phase(BuildPhase.RUN)
		BuildPhase.RUN:
			if run_train.is_parked():
				_run_rest += delta
				if _run_rest < RUN_DWELL:
					return
				if run_train.station_index() < run_train.stops - 1:
					run_train.go(run_train.station_index() + 1, _no_signals)
					_play_sfx("run")
					return
				if builder.next_pen():
					run_train = null
					_say([VOICE_BUILD_NEXT])
					_set_build_phase(BuildPhase.DRAW)
				else:
					_celebration.play(_canvas.get_rect().get_center())
					_say([VOICE_BUILD_DONE])
					_set_build_phase(BuildPhase.CHEER)
				return
			if run_train.step(delta, _no_signals) == MapTrain.Event.ARRIVED:
				_run_rest = 0.0
				_say([_name_voice(board_map.lines[run_train.line][run_train.station_index()])])
		BuildPhase.CHEER:
			if _phase_time >= BUILD_CHEER_TIME:
				start_build(false)


# ---------- 输入 ----------

## 手指按下、拖动、松开。_input 转进来，测试直接调。按中东西时返回 true（事件被吞掉）。
func touch_down(finger: int, pos: Vector2) -> bool:
	if not _drag.is_empty():
		return true
	if mode == Mode.ROUTE:
		return _touch_route(pos)
	var id := station_at(pos)
	if id == "":
		if run_train != null and train_center(run_train).distance_to(pos) <= TRAIN_HIT:
			_play_sfx("horn")
			return true
		return false
	_say([_name_voice(id)])
	if build_phase == BuildPhase.DRAW and builder.can_start(id):
		var grab := Grab.new()
		grab.station = id
		_drag.grab(grab, finger, pos)
		_drag_pos = pos
	return true


func _touch_route(pos: Vector2) -> bool:
	if route_phase == RoutePhase.TRANSFER:
		return true
	if transfer_line >= 0 and transfer_center().distance_to(pos) <= TRAIN_HIT:
		do_transfer()
		return true
	if Rect2(BUBBLE_CENTER - Vector2.ONE * BUBBLE_SIZE * 0.5, Vector2.ONE * BUBBLE_SIZE).has_point(pos):
		_idle = 0.0
		_say([_ask_voice()])
		return true
	var lamp := lamp_at(pos)
	if lamp != Vector2i(-1, -1):
		_play_sfx("signal")
		_say([VOICE_SIGNAL])
		_show_hint("lamp:%d:%d" % [lamp.x, lamp.y])
		return true
	var card := card_at(pos)
	if card != "":
		tap_station(card)
		return true
	if train_center(player).distance_to(pos) <= TRAIN_HIT:
		_play_sfx("horn")
		return true
	var dot := dot_at(pos)
	if dot != "":
		tap_station(dot)
		return true
	if auto_train != null and train_center(auto_train).distance_to(pos) <= TRAIN_HIT:
		_play_sfx("horn")
		return true
	return false


func touch_move(finger: int, pos: Vector2) -> void:
	if _drag.move(finger, pos):
		_drag_pos = pos


func touch_up(finger: int, pos: Vector2) -> void:
	if not _drag.owns(finger):
		return
	var from := (_drag.item as Grab).station
	var dragging := _drag.dragging
	_drag.clear()
	if not dragging or mode != Mode.BUILD:
		return
	var to := snap_station(pos, from)
	if to != "":
		connect_stations(from, to)


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if touch_down(touch.index, touch.position):
				get_viewport().set_input_as_handled()
		else:
			touch_up(touch.index, touch.position)
		return
	var drag := event as InputEventScreenDrag
	if drag != null:
		touch_move(drag.index, drag.position)


# ---------- 几何 ----------

func card_center(id: String) -> Vector2:
	var map := current_map()
	var side: Vector2 = SIDES.get(str(map.stations[id]["card"]), Vector2.UP)
	var gap := CARD_DIAG if side.x != 0.0 and side.y != 0.0 else CARD_GAP
	return map.at(id) + side * gap


func card_rect(id: String) -> Rect2:
	return Rect2(card_center(id) - Vector2.ONE * CARD_SIZE * 0.5, Vector2.ONE * CARD_SIZE)


func card_at(pos: Vector2) -> String:
	for id: String in current_map().stations:
		if card_rect(id).has_point(pos):
			return id
	return ""


func dot_at(pos: Vector2) -> String:
	for id: String in current_map().stations:
		if current_map().at(id).distance_to(pos) <= DOT_HIT:
			return id
	return ""


## 卡片或站点按中的站。
func station_at(pos: Vector2) -> String:
	var id := card_at(pos)
	return id if id != "" else dot_at(pos)


## 松手吸附的站：离站点或卡片中心最近、在 SNAP_PX 以内，不算起点站。
func snap_station(pos: Vector2, except: String) -> String:
	var ids: Array[String] = []
	var points: Array[Vector2] = []
	for id: String in board_map.stations:
		if id == except:
			continue
		ids.append(id)
		points.append(board_map.at(id))
		ids.append(id)
		points.append(card_center(id))
	var best := DragHold.nearest(pos, points, SNAP_PX)
	return ids[best] if best >= 0 else ""


func train_center(train: MapTrain) -> Vector2:
	var map := current_map()
	return map.point_on(train.line, train.pos)


func transfer_center() -> Vector2:
	return route_map.point_on(transfer_line, transfer_pos)


func lamp_at(pos: Vector2) -> Vector2i:
	if signals == null:
		return Vector2i(-1, -1)
	for key: Vector2i in signals.lamps:
		if signals.lamps[key].distance_to(pos) <= LAMP_HIT:
			return key
	return Vector2i(-1, -1)


## 全部固定的可点目标：站卡片、站点、信号灯、题目卡片、模式按钮。测试查边距和重叠用。
## 每项 { name, center, radius } 是圆，{ name, rect } 是方块。
func fixed_targets() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var map := current_map()
	for id: String in map.stations:
		result.append({"name": "card:" + id, "rect": card_rect(id)})
		result.append({"name": "dot:" + id, "center": map.at(id), "radius": DOT_HIT})
	if mode == Mode.ROUTE:
		for key: Vector2i in signals.lamps:
			result.append({"name": "lamp:%d:%d" % [key.x, key.y], "center": signals.lamps[key], "radius": LAMP_HIT})
		result.append({"name": "bubble", "rect": Rect2(BUBBLE_CENTER - Vector2.ONE * BUBBLE_SIZE * 0.5, Vector2.ONE * BUBBLE_SIZE)})
	for button: ModeButton in [route_button, build_button]:
		result.append({"name": str(button.name), "center": button.center(), "radius": ModeButton.HIT_RADIUS})
	return result


# ---------- 画 ----------

func advance(delta: float) -> void:
	_phase_time += delta
	_clock += delta
	_tick_voice(delta)
	if _hint_left > 0.0:
		_hint_left -= delta
		if _hint_left <= 0.0:
			_hint = ""
	if mode == Mode.ROUTE:
		_advance_route(delta)
	else:
		_advance_build(delta)
	_canvas.queue_redraw()


func _draw_map() -> void:
	var ci := _canvas
	var map := current_map()
	if map == null:
		return
	for i: int in map.lines.size():
		var pts := PackedVector2Array()
		for id: String in map.lines[i]:
			pts.append(map.at(id))
		_draw_line(ci, pts, map.colors[i])
	if mode == Mode.ROUTE:
		for key: Vector2i in signals.lamps:
			var mid := (route_map.section_points(key.x, key.y)[0] + route_map.section_points(key.x, key.y)[1]) * 0.5
			ci.draw_line(mid, signals.lamps[key], MapIcons.DIM, 6.0, true)
	if mode == Mode.BUILD and _drag.is_dragging():
		var from := (_drag.item as Grab).station
		var to := snap_station(_drag_pos, from)
		var color := pen_colors[builder.pen()]
		color.a = 0.6
		ci.draw_line(board_map.at(from), board_map.at(to) if to != "" else _drag_pos, color, LINE_WIDTH, true)
	for id: String in map.stations:
		var color: Color = Geo.METAL
		var on := map.lines_at(id)
		if not on.is_empty():
			color = map.colors[on[0]]
		if mode == Mode.BUILD and build_phase == BuildPhase.DRAW and builder.can_start(id) and not builder.current().is_empty():
			var pulse := 0.5 + 0.5 * sin(_clock * TAU / 1.2)
			ci.draw_circle(map.at(id), DOT_RADIUS + 14.0 + 8.0 * pulse, Color(pen_colors[builder.pen()], 0.35))
		MapIcons.stop(ci, map.at(id), color, map.is_transfer(id), DOT_RADIUS, TRANSFER_RADIUS)
		var lit := _hint == "station:" + id or (mode == Mode.ROUTE and id == target and _pulse_on())
		MapIcons.card(ci, card_rect(id), str(map.stations[id]["icon"]), str(map.stations[id]["name_zh"]), lit)
	if mode == Mode.ROUTE:
		_draw_route(ci)
	else:
		_draw_build(ci)


func _draw_route(ci: CanvasItem) -> void:
	for key: Vector2i in signals.lamps:
		var glow := 1.0 if _hint == "lamp:%d:%d" % [key.x, key.y] and _pulse_on() else 0.0
		MapIcons.lamp(ci, signals.lamps[key], signals.is_red(key.x, key.y), glow)
	if auto_train != null:
		_draw_train(ci, route_map, auto_train, AUTO_SCALE)
	if transfer_line >= 0:
		var c := transfer_center()
		if _hint == "transfer" and _pulse_on():
			ci.draw_circle(c, TRAIN_HIT + 6.0, Color(Geo.SAFETY, 0.6))
		MapIcons.train(ci, c, route_map.direction_on(transfer_line, transfer_pos), float(transfer_heading), route_map.colors[transfer_line])
	_draw_train(ci, route_map, player, 1.0)
	var feet := train_center(player) + Vector2(0.0, -8.0)
	if route_phase == RoutePhase.TRANSFER:
		var t := clampf(_phase_time / HOP_TIME, 0.0, 1.0)
		feet = _hop_from.lerp(feet, t) + Vector2(0.0, -sin(t * PI) * HOP_HEIGHT)
	MapIcons.person(ci, feet, PERSON_SCALE)
	var box := StyleBoxFlat.new()
	box.bg_color = Geo.WHITE
	box.border_color = Geo.SAFETY
	box.set_border_width_all(8)
	box.set_corner_radius_all(28)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.18)
	box.shadow_size = 8
	ci.draw_style_box(box, Rect2(BUBBLE_CENTER - Vector2.ONE * BUBBLE_SIZE * 0.5, Vector2.ONE * BUBBLE_SIZE))
	MapIcons.icon(ci, str(route_map.stations[target]["icon"]), BUBBLE_CENTER, BUBBLE_SIZE * 0.72)


func _draw_build(ci: CanvasItem) -> void:
	if run_train != null:
		_draw_train(ci, board_map, run_train, 1.0)
	var color := pen_colors[builder.pen()]
	var box := StyleBoxFlat.new()
	box.bg_color = Geo.WHITE
	box.set_corner_radius_all(28)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.18)
	box.shadow_size = 8
	ci.draw_style_box(box, Rect2(BUBBLE_CENTER - Vector2.ONE * BUBBLE_SIZE * 0.5, Vector2.ONE * BUBBLE_SIZE))
	var a := BUBBLE_CENTER + Vector2(-40.0, 30.0)
	var b := BUBBLE_CENTER + Vector2(40.0, -30.0)
	ci.draw_line(a, b, color, LINE_WIDTH, true)
	for p: Vector2 in [a, b]:
		MapIcons.stop(ci, p, color, false, DOT_RADIUS * 0.8, TRANSFER_RADIUS)


func _draw_train(ci: CanvasItem, map: LineMap, train: MapTrain, scale: float) -> void:
	MapIcons.train(ci, map.point_on(train.line, train.pos), map.direction_on(train.line, train.pos), float(train.heading), map.colors[train.line], scale)


func _draw_line(ci: CanvasItem, pts: PackedVector2Array, color: Color) -> void:
	for i: int in pts.size() - 1:
		ci.draw_line(pts[i], pts[i + 1], color, LINE_WIDTH, true)
	for p: Vector2 in pts:
		ci.draw_circle(p, LINE_WIDTH * 0.5, color)


func _pulse_on() -> bool:
	return fmod(_clock, 0.8) < 0.5


# ---------- 声音 ----------

## 播一串语音：第一句马上播（打断旧语音），后面的按前一句的长度接着播。
func _say(ids: Array[String]) -> void:
	_queue = ids.duplicate()
	_voice_left = 0.0
	_play_next()


func _tick_voice(delta: float) -> void:
	if _voice_left > 0.0:
		_voice_left -= delta
		if _voice_left <= 0.0:
			_play_next()


func _play_next() -> void:
	if _queue.is_empty():
		return
	VoiceQueue.play(ContentDB.voice(_queue.pop_front()))
	var stream := VoiceQueue.current_stream()
	_voice_left = (stream.get_length() if stream != null else 1.0) + VOICE_GAP


func _name_voice(id: String) -> String:
	return "linemap_name_" + id


func _ask_voice() -> String:
	return "linemap_ask_" + target


func _show_hint(id: String, seconds := HINT_TIME) -> void:
	_hint = id
	_hint_left = seconds


func _set_route_phase(next: RoutePhase) -> void:
	route_phase = next
	_phase_time = 0.0


func _set_build_phase(next: BuildPhase) -> void:
	build_phase = next
	_phase_time = 0.0


func _line_index(key: String) -> int:
	var lines: Array = route_row.get("lines", [])
	for i: int in lines.size():
		if str((lines[i] as Dictionary)["id"]) == key:
			return i
	return 0


func _play_sfx(key: String) -> void:
	var path := ContentDB.scene_sfx(SCENE_ID, key)
	if not path.is_empty():
		SfxPool.play(path)


func _preload_audio() -> void:
	var voices: PackedStringArray = []
	for id: String in ContentDB.voice_lines:
		if id.begins_with("linemap_"):
			voices.append(ContentDB.voice(id))
	VoiceQueue.preload_paths(voices)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))
