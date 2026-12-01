extends Node3D
## 数一数：列车进站开门，站台上一排乘客。点一个乘客（或把他拖到车门），他走进车厢，同时数「1」「2」「3」，
## 屏幕上方的大数字跟着变。全部上车后问「上车了几个人？」，下方出 3 个数字按钮。点对庆祝；点错说「我们再数一数」，
## 车窗里的乘客依次闪一下重数，问题保留。然后关门出站，下一班进站。难度表里有下车的轮次，车上的人先下车，也数。
## 计数只在 TapRouter 的 hotspot_tapped 里加，拖动只挪已经数过的乘客。时间全部走 advance(delta)。

enum Phase { ARRIVING, BRAKING, OPENING, ALIGHTING, BOARDING, ASKING, RECOUNT, CHEER, CLOSING, DEPARTING, GAP }

const SCENE_ID := "count"
const CAMERA_TARGET := Vector3(0.0, 2.9, 2.6)
const CAMERA_SIZE := 9.6
const CAMERA_PITCH := -24.0
const CAMERA_YAW := 0.0
const CARS := 2
## 车往 -X 开，车门开在列车左侧（+Z），朝向站台和相机。
const DOOR_SIDE := -1.0
const TRACK_FROM := Vector3(34.0, 0.0, 0.0)
const TRACK_TO := Vector3(-34.0, 0.0, 0.0)
const PLATFORM_TOP := 0.95
const PLATFORM_X := Vector2(-16.0, 16.0)
const PLATFORM_Z := Vector2(1.0, 8.0)
const SAFETY_Z := 1.45
const QUEUE_Z := 3.5
## 一排乘客的最大间距；人多时收紧，整排不超过 QUEUE_SPAN。
const QUEUE_GAP := 1.5
const QUEUE_SPAN := 9.9
const PEOPLE_SCALE := 1.2
## 乘客点击区外扩少一点、最小边长大一点：人多时一排也不重叠，单个不小于 110 像素。
const PASSENGER_HIT_MARGIN := 0.15
const PASSENGER_HIT_MIN := 0.92
const WALK_SPEED := 4.5
const DOOR_FRONT := 0.75
const DOOR_INSIDE := 0.5
const EXIT_POINT := Vector3(9.5, PLATFORM_TOP, 5.0)
const RIDERS_PER_CAR := 5
const RIDER_GAP := 0.72
const RIDER_Y := 1.5
const CRUISE_SPEED := 9.0
const BRAKE_DISTANCE := 12.0
const DEPART_SPEED := 11.0
const DEPART_ACCEL := 2.4
const DOOR_MOVE_TIME := 0.6
const ALIGHT_START := 1.5
const ALIGHT_STEP := 1.0
const ASK_DELAY := 1.0
const RECOUNT_START := 1.6
const RECOUNT_STEP := 0.9
const CHEER_TIME := 2.6
const CLOSE_TIME := 1.4
const NEXT_DELAY := 0.8
const IDLE_REPEAT := 8.0
const DROP_SNAP_PX := 220.0
const PULSE_SCALE := 1.35
const PULSE_TIME := 0.45
const HIGHLIGHT := Color(1.0, 1.0, 0.6, 0.6)
const VOICE_COUNT := "count_%d"
const VOICE_RIGHT := "count_right_%d"
const VOICE_ASK := "count_ask"
const VOICE_AGAIN := "count_again"
const VOICE_BOARD := "count_board"
const VOICE_OFF := "count_off"

var phase := Phase.ARRIVING
var round_index := 0
var board_target := 0
var alight_target := 0
## 本轮已经上车（点过）的人数，和已经下车的人数。
var boarded := 0
var alighted := 0
## 车窗里的乘客，按上车顺序。点错重数时按这个顺序闪。
var riders: Array[Node3D] = []
var rounds: CountRounds
var vehicle: Dictionary = {}
var hud: CountHud

var _vehicle_ids: PackedStringArray = []
var _vehicle_index := -1
var _track: TrackPath
var _follower: TrainFollower
var _train: Node3D
var _layout: TrainBuilder.Layout
var _router: TapRouter
var _celebration: Celebration
var _queue_root: Node3D
var _queue: Array[Node3D] = []
## 正在走的乘客：{ node, path: Array[Vector3], board: bool }。
var _walkers: Array[Dictionary] = []
## 被手指拖着的乘客。同时只跟一根手指，别的手指点乘客照样上车，但不跟手。
var _drag := DragHold.new()
## 本轮按了几次数字按钮，事件日志记首次答对用。
var _answers := 0
var _fingers: Dictionary[int, Vector2] = {}
var _last_finger := -1
var _serial := 0
var _stop_s := 0.0
var _phase_time := 0.0
var _doors := 0.0
var _step_time := 0.0
var _recount_index := 0
var _idle := 0.0
var _choices: Array[int] = []
var _door_node: Node3D
var _board_mark: Node3D
var _highlight: StandardMaterial3D


func _ready() -> void:
	Stage.add_environment(self)
	Stage.add_camera(self, CAMERA_TARGET, CAMERA_SIZE, CAMERA_PITCH, CAMERA_YAW)
	Geo.box(self, "Ground", Vector3(120.0, 0.1, 60.0), Vector3(0.0, -0.05, 0.0), Geo.GROUND)
	_track = TrackPath.create(self, "Track", PackedVector3Array([TRACK_FROM, TRACK_TO]))
	_build_platform()
	_queue_root = Geo.group(self, "Queue")
	_highlight = StandardMaterial3D.new()
	_highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.albedo_color = HIGHLIGHT
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	_vehicle_ids = PackedStringArray(scene_row.get("vehicles", []))
	rounds = CountRounds.from_scene(SCENE_ID)
	rounds.rng.randomize()
	_preload_audio()
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	var no_rows: Array[Dictionary] = []
	_router.setup(self, no_rows, ContentDB.miss_sfx(SCENE_ID))
	_router.quiet = true
	_router.hotspot_tapped.connect(_on_passenger_tapped)
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	_celebration = Celebration.attach(self, ContentDB.scene_sfx(SCENE_ID, "cheer"))
	hud = CountHud.attach(self)
	hud.answered.connect(_on_answered)
	HomeButton.attach(self)
	start_round(0)


func _process(delta: float) -> void:
	advance(delta)


func router() -> TapRouter:
	return _router


func follower() -> TrainFollower:
	return _follower


func queue() -> Array[Node3D]:
	return _queue


func choices() -> Array[int]:
	return _choices


func walking() -> int:
	return _walkers.size()


## 热点 id 对应的排队乘客；不在队里时为 null。
func passenger(id: String) -> Node3D:
	for p: Node3D in _queue:
		if str(p.get_meta("id")) == id:
			return p
	return null


## 车门外的上车点（世界坐标），拖放的目标。
func door_point() -> Vector3:
	return _door_world() + Vector3(0.0, 0.0, DOOR_FRONT)


func door_screen() -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(door_point() + Vector3.UP * 0.9)


## 开始第 index 轮：换下一辆车，车上带着本轮要下车的人，从画面外进站。
func start_round(index: int) -> void:
	round_index = index
	_answers = 0
	board_target = rounds.board_count(index)
	alight_target = rounds.alight_count(index)
	boarded = 0
	alighted = 0
	_clear_queue()
	_drag.clear()
	hud.show_number(0)
	hud.hide_choices()
	_choices = []
	_load_next_vehicle()
	for i: int in alight_target:
		_add_rider()
	_follower.s = _follower.min_s()
	_follower.speed = CRUISE_SPEED
	_set_phase(Phase.ARRIVING)
	_play_sfx("arrive")
	_play_sfx("run")


## 直接停站开门，跳过下车，开始上车（测试和截图用）。
func skip_to_boarding() -> void:
	_follower.s = _stop_s
	_follower.stop_at(_stop_s)
	_doors = 1.0
	TrainBuilder.set_doors_open(_train, _layout, 1.0)
	for r: Node3D in riders:
		_drop(r)
	riders.clear()
	_start_boarding()


## 直接停站开门，从下车开始（测试用）。
func skip_to_alighting() -> void:
	_follower.s = _stop_s
	_follower.stop_at(_stop_s)
	_doors = 1.0
	TrainBuilder.set_doors_open(_train, _layout, 1.0)
	_start_alighting()


func advance(delta: float) -> void:
	_phase_time += delta
	_follower.step(delta)
	_step_walkers(delta)
	match phase:
		Phase.ARRIVING:
			if _stop_s - _follower.s <= BRAKE_DISTANCE:
				_follower.stop_at(_stop_s)
				_play_sfx("brake")
				_set_phase(Phase.BRAKING)
		Phase.BRAKING:
			if not _follower.is_stopping():
				_play_sfx("doors")
				_set_phase(Phase.OPENING)
		Phase.OPENING:
			_set_doors(_doors + delta / DOOR_MOVE_TIME)
			if _doors >= 1.0:
				if alight_target > 0:
					_start_alighting()
				else:
					_start_boarding()
		Phase.ALIGHTING:
			_advance_alighting(delta)
		Phase.BOARDING:
			_advance_boarding(delta)
		Phase.ASKING:
			_idle += delta
			if _idle >= IDLE_REPEAT and not VoiceQueue.is_playing():
				_idle = 0.0
				_voice(VOICE_ASK)
		Phase.RECOUNT:
			_advance_recount(delta)
		Phase.CHEER:
			if _phase_time >= CHEER_TIME:
				hud.hide_choices()
				hud.show_number(0)
				_choices = []
				_play_sfx("doors")
				_set_phase(Phase.CLOSING)
		Phase.CLOSING:
			_set_doors(_doors - delta / DOOR_MOVE_TIME)
			if _phase_time >= CLOSE_TIME:
				_follower.accelerate_to(DEPART_SPEED, DEPART_ACCEL)
				_play_sfx("run")
				_set_phase(Phase.DEPARTING)
		Phase.DEPARTING:
			if _follower.s >= _follower.max_s() - 0.01:
				_set_phase(Phase.GAP)
		Phase.GAP:
			if _phase_time >= NEXT_DELAY:
				start_round(rounds.next_round(round_index, _answers == 1))


## 手指按下、拖动、松开。_input 转进来，测试直接调。
func touch_down(finger: int, screen_pos: Vector2) -> void:
	_fingers[finger] = screen_pos
	_last_finger = finger


func touch_move(finger: int, screen_pos: Vector2) -> void:
	if _fingers.has(finger):
		_fingers[finger] = screen_pos
	if not _drag.owns(finger):
		return
	if not is_instance_valid(_drag.item):
		_drag.clear()
		return
	var node := _drag.item as Node3D
	if not _drag.move(finger, screen_pos):
		return
	_stop_walking(node)
	var ground: Variant = _ground_under(screen_pos)
	if ground != null:
		node.position = ground


func touch_up(finger: int, screen_pos: Vector2) -> void:
	_fingers.erase(finger)
	if not _drag.owns(finger):
		return
	var valid := is_instance_valid(_drag.item)
	var node := _drag.item as Node3D if valid else null
	var dragging := _drag.dragging
	_drag.clear()
	if not dragging or not valid:
		return
	if DragHold.nearest(screen_pos, [door_screen()], DROP_SNAP_PX) == 0:
		node.position = door_point()
		_walk(node, [_inside_point()], true)
	else:
		_walk(node, [door_point(), _inside_point()], true)


func is_holding() -> bool:
	return _drag.is_dragging()


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			touch_down(touch.index, touch.position)
		else:
			touch_up(touch.index, touch.position)
		return
	var drag := event as InputEventScreenDrag
	if drag != null:
		touch_move(drag.index, drag.position)


func _on_passenger_tapped(id: String, _layer: int) -> void:
	var p := passenger(id)
	if p == null or phase != Phase.BOARDING or boarded >= board_target:
		return
	_idle = 0.0
	boarded += 1
	_count(boarded, false)
	_queue.erase(p)
	_rebind_queue()
	_hop(p)
	_walk(p, [door_point(), _inside_point()], true)
	if _drag.is_empty() and _fingers.has(_last_finger):
		_drag.grab(p, _last_finger, _fingers[_last_finger])


func _on_answered(value: int) -> void:
	if phase != Phase.ASKING:
		return
	_idle = 0.0
	_answers += 1
	PlayLog.event(SCENE_ID, "count_answer", {"value": value, "answer": boarded, "right": int(value == boarded), "first": int(_answers == 1)})
	if value == boarded:
		hud.mark_correct(value)
		var index := _choices.find(value)
		_celebration.play(hud.button_center(index))
		_voice(VOICE_RIGHT % value)
		_set_phase(Phase.CHEER)
		return
	_voice(VOICE_AGAIN)
	hud.locked = true
	_recount_index = 0
	_step_time = RECOUNT_START
	_set_phase(Phase.RECOUNT)


func _start_alighting() -> void:
	alighted = 0
	_step_time = ALIGHT_START
	_voice(VOICE_OFF)
	_set_phase(Phase.ALIGHTING)


func _advance_alighting(delta: float) -> void:
	_step_time -= delta
	if _step_time > 0.0:
		return
	if riders.is_empty():
		if _walkers.is_empty():
			_start_boarding()
		return
	_step_time = ALIGHT_STEP
	var rider: Node3D = riders.pop_back()
	var shirt: Color = rider.get_meta("shirt")
	_drop(rider)
	alighted += 1
	_count(alighted, true)
	var person := _spawn_person(_inside_point(), shirt)
	_walk(person, [door_point(), Vector3(door_point().x + 1.5, PLATFORM_TOP, EXIT_POINT.z), EXIT_POINT], false)


func _start_boarding() -> void:
	boarded = 0
	_idle = 0.0
	hud.show_number(0)
	var gap := minf(QUEUE_GAP, QUEUE_SPAN / float(board_target))
	for i: int in board_target:
		var x := (float(i) - float(board_target - 1) * 0.5) * gap
		var p := _spawn_person(Vector3(x, PLATFORM_TOP, QUEUE_Z), PassengerKit.shirt(_serial))
		p.set_meta("hit_margin", PASSENGER_HIT_MARGIN)
		p.set_meta("hit_min_size", PASSENGER_HIT_MIN)
		_queue.append(p)
	_rebind_queue()
	_board_mark.global_position = door_point() + Vector3(0.0, 0.008, 0.1)
	_board_mark.visible = true
	_voice(VOICE_BOARD)
	_set_phase(Phase.BOARDING)


func _advance_boarding(delta: float) -> void:
	if boarded < board_target:
		_idle += delta
		if _idle >= IDLE_REPEAT and not VoiceQueue.is_playing() and not _queue.is_empty():
			_idle = 0.0
			_voice(VOICE_BOARD)
			var first := _router.hotspot(str(_queue[0].get_meta("id")))
			if first != null:
				first.play_feedback(PULSE_SCALE)
		return
	if not _walkers.is_empty() or not _drag.is_empty():
		_phase_time = 0.0
		return
	if _phase_time < ASK_DELAY:
		return
	_board_mark.visible = false
	_ask()


func _ask() -> void:
	_idle = 0.0
	_choices = rounds.choices(boarded)
	hud.show_choices(_choices)
	hud.show_number(0)
	_voice(VOICE_ASK)
	_set_phase(Phase.ASKING)


func _advance_recount(delta: float) -> void:
	_step_time -= delta
	if _step_time > 0.0:
		return
	if _recount_index < riders.size():
		_pulse(riders[_recount_index])
		_recount_index += 1
		_count(_recount_index, false)
		_step_time = RECOUNT_STEP
		return
	hud.locked = false
	if not rounds.show_after_recount:
		hud.show_number(0)
	_idle = 0.0
	_voice(VOICE_ASK)
	_set_phase(Phase.ASKING)


func _count(n: int, alight: bool) -> void:
	hud.show_number(n, alight)
	_play_sfx("count")
	_voice(VOICE_COUNT % n)


func _walk(node: Node3D, path: Array[Vector3], board: bool) -> void:
	_stop_walking(node)
	_walkers.append({"node": node, "path": path, "board": board})


func _stop_walking(node: Node3D) -> void:
	for i: int in range(_walkers.size() - 1, -1, -1):
		if _walkers[i]["node"] == node:
			_walkers.remove_at(i)


func _step_walkers(delta: float) -> void:
	var done: Array[Dictionary] = []
	for w: Dictionary in _walkers:
		var node: Node3D = w["node"]
		var path: Array[Vector3] = w["path"]
		if not is_instance_valid(node):
			done.append(w)
			continue
		if _drag.is_dragging() and _drag.item == node:
			continue
		var budget := WALK_SPEED * delta
		while budget > 0.0 and not path.is_empty():
			var to := path[0]
			var dist := node.position.distance_to(to)
			if dist <= budget:
				node.position = to
				budget -= dist
				path.pop_front()
			else:
				node.position = node.position.move_toward(to, budget)
				budget = 0.0
		if path.is_empty():
			done.append(w)
	for w: Dictionary in done:
		_walkers.erase(w)
		var node: Node3D = w["node"]
		if not is_instance_valid(node):
			continue
		if bool(w["board"]):
			_add_rider(node.get_meta("shirt"))
		if _drag.item == node:
			_drag.clear()
		_drop(node)


## 车窗里多一个乘客。位置按屏幕从左到右排：车头车在左。
func _add_rider(shirt: Variant = null) -> Node3D:
	var slot := riders.size()
	var car_index := mini(floori(float(slot) / RIDERS_PER_CAR), CARS - 1)
	var car := _train.get_node("Car%d" % (car_index + 1)) as Node3D
	var k := slot % RIDERS_PER_CAR
	var x := (float(RIDERS_PER_CAR - 1) * 0.5 - float(k)) * RIDER_GAP
	var z := DOOR_SIDE * (TrainBuilder.BODY_WIDTH * 0.5 + 0.12)
	var color: Color = shirt if shirt != null else PassengerKit.shirt(_serial)
	_serial += 1
	var rider := PassengerKit.rider(car, "Rider%d" % _serial, color, Vector3(x, RIDER_Y, z))
	rider.rotation.y = PI
	rider.set_meta("shirt", color)
	riders.append(rider)
	return rider


func _spawn_person(pos: Vector3, shirt: Color) -> Node3D:
	_serial += 1
	var id := "passenger_%d" % _serial
	var p := PassengerKit.standing(_queue_root, "P%d" % _serial, shirt, pos, PEOPLE_SCALE)
	p.set_meta("id", id)
	p.set_meta("shirt", shirt)
	return p


func _rebind_queue() -> void:
	var rows: Array[Dictionary] = []
	for p: Node3D in _queue:
		rows.append({"id": str(p.get_meta("id")), "node": "Queue/" + p.name, "layers": []})
	_router.rebind(rows)


func _clear_queue() -> void:
	for p: Node3D in _queue:
		_drop(p)
	_queue.clear()
	for w: Dictionary in _walkers:
		_drop(w["node"])
	_walkers.clear()
	_rebind_queue()


func _load_next_vehicle() -> void:
	_vehicle_index = posmod(_vehicle_index + 1, maxi(_vehicle_ids.size(), 1))
	vehicle = ContentDB.vehicles[_vehicle_ids[_vehicle_index]]
	var line: Dictionary = ContentDB.lines[str(vehicle["line_id"])]
	_layout = TrainBuilder.layout(vehicle)
	_drop(_follower)
	_drop(_train)
	riders.clear()
	_train = TrainBuilder.build(self, vehicle, line, CARS, DOOR_SIDE)
	var wheel_radius := TrainBuilder.TIRE_RADIUS if _layout.rubber_tires else TrainBuilder.WHEEL_RADIUS
	_follower = TrainFollower.attach(_track, _train, _layout.car_length + TrainBuilder.CAR_GAP, wheel_radius)
	_follower.set_process(false)
	var stop_point := Vector3(-(_layout.car_length + TrainBuilder.CAR_GAP) * 0.5 * float(CARS - 1), 0.0, 0.0)
	_stop_s = _track.curve.get_closest_offset(_track.to_local(stop_point))
	_door_node = _pick_door()
	_doors = 0.0
	TrainBuilder.set_doors_open(_train, _layout, 0.0)


## 停站时离画面正中最近的车门。停站时车头车在左（-X），车厢局部 +X 朝 -X。
func _pick_door() -> Node3D:
	var best: Node3D = null
	var best_x := INF
	for car_index: int in CARS:
		var center := -(_layout.car_length + TrainBuilder.CAR_GAP) * 0.5 * float(CARS - 1) + float(car_index) * (_layout.car_length + TrainBuilder.CAR_GAP)
		for door: int in _layout.door_offsets.size():
			var x := center - _layout.door_offsets[door]
			if absf(x) < best_x:
				best_x = absf(x)
				best = _train.get_node("Car%d/Door%d" % [car_index + 1, door + 1]) as Node3D
	return best


func _door_world() -> Vector3:
	var p := _door_node.global_position
	return Vector3(p.x, PLATFORM_TOP, p.z)


func _inside_point() -> Vector3:
	var p := _door_world()
	return Vector3(p.x, PLATFORM_TOP, p.z - DOOR_INSIDE)


func _ground_under(screen_pos: Vector2) -> Variant:
	var camera := get_viewport().get_camera_3d()
	var plane := Plane(Vector3.UP, PLATFORM_TOP)
	var hit: Variant = plane.intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	if hit == null:
		return null
	var p: Vector3 = hit
	return Vector3(clampf(p.x, PLATFORM_X.x, PLATFORM_X.y), PLATFORM_TOP, clampf(p.z, PLATFORM_Z.x + 0.2, PLATFORM_Z.y))


func _set_doors(amount: float) -> void:
	_doors = clampf(amount, 0.0, 1.0)
	TrainBuilder.set_doors_open(_train, _layout, smoothstep(0.0, 1.0, _doors))


func _set_phase(next: Phase) -> void:
	phase = next
	_phase_time = 0.0


## 点中的乘客弹一下。热点随 rebind 释放，它自带的弹跳会停在半路，所以由场景自己做。
func _hop(node: Node3D) -> void:
	for m: Node in node.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = null
	node.scale = Vector3.ONE * PEOPLE_SCALE
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * PEOPLE_SCALE * 1.15, 0.08)
	tween.tween_property(node, "scale", Vector3.ONE * PEOPLE_SCALE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _pulse(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	for m: Node in meshes:
		(m as MeshInstance3D).material_overlay = _highlight
	var tween := create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * PULSE_SCALE, PULSE_TIME * 0.3)
	tween.tween_property(node, "scale", Vector3.ONE, PULSE_TIME * 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		for m: Node in meshes:
			if is_instance_valid(m):
				(m as MeshInstance3D).material_overlay = null)


func _voice(id: String) -> void:
	VoiceQueue.play(ContentDB.voice(id))


func _play_sfx(key: String) -> void:
	var path := ContentDB.scene_sfx(SCENE_ID, key)
	if not path.is_empty():
		SfxPool.play(path)


func _preload_audio() -> void:
	var voices: PackedStringArray = []
	for n: int in range(1, CountRounds.MAX_COUNT + 1):
		voices.append(ContentDB.voice(VOICE_COUNT % n))
		voices.append(ContentDB.voice(VOICE_RIGHT % n))
	for id: String in [VOICE_ASK, VOICE_AGAIN, VOICE_BOARD, VOICE_OFF]:
		voices.append(ContentDB.voice(id))
	VoiceQueue.preload_paths(voices)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))


func _drop(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()


func _build_platform() -> void:
	var platform := Geo.group(self, "Platform")
	var size := Vector3(PLATFORM_X.y - PLATFORM_X.x, PLATFORM_TOP, PLATFORM_Z.y - PLATFORM_Z.x)
	Geo.box(platform, "Floor", size, Vector3(0.0, PLATFORM_TOP * 0.5, (PLATFORM_Z.x + PLATFORM_Z.y) * 0.5), Geo.PLATFORM)
	Geo.box(platform, "SafetyLine", Vector3(size.x, 0.01, 0.14), Vector3(0.0, PLATFORM_TOP + 0.005, SAFETY_Z), Geo.SAFETY)
	_board_mark = Geo.group(platform, "BoardMark")
	_board_mark.visible = false
	Geo.box(_board_mark, "Mat", Vector3(1.4, 0.012, 0.9), Vector3.ZERO, Geo.LAMP_GREEN)

