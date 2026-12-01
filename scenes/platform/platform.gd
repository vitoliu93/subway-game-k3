extends Node3D
## 点读站台：列车从画面右侧外进站，减速停稳，车门和屏蔽门一起开；停一会儿关门出站，下一班换一条线路的车。
## 站台上有屏蔽门、安全线、信号灯、站牌、闸机、自动扶梯、乘客、站务员。车上的热点跟着车走。

enum Phase { ARRIVING, BRAKING, DWELL, CLOSING, DEPARTING, GAP }

const SCENE_ID := "platform"
const CAMERA_TARGET := Vector3(0.56, 2.55, 1.69)
const CAMERA_SIZE := 12.7
const CAMERA_PITCH := -40.0
const CAMERA_YAW := -45.0
const PLATFORM_TOP := 0.95
const PLATFORM_X := Vector2(-0.1, 14.0)
const PLATFORM_Z := Vector2(1.0, 7.4)
const PSD_Z := 1.12
const PSD_HEIGHT := StationKit.PSD_HEIGHT
## 黄色警戒带宽 0.3 米，靠屏蔽门的边离屏蔽门 0.4 米。宽带子孩子容易点中，也像真站台。
## 点击区朝站台多伸一些：往屏蔽门那边点到的是屏蔽门玻璃，只能往站台这边借地方。
const SAFETY_WIDTH := 0.3
const SAFETY_Z := PSD_Z + 0.4 + SAFETY_WIDTH * 0.5
const SAFETY_HIT_MARGIN := Vector3(0.3, 0.3, 0.5)
const SAFETY_X := Vector2(1.0, 3.55)
## 屏蔽门的点击区朝站台（+z）只伸一点，不盖住前面 0.35 米的安全线。
const PSD_HIT_MARGIN := Vector3(0.3, 0.3, 0.1)
## 站务员和乘客站在安全线后面，点击区外扩小一些，不盖住安全线。
const STAFF_HIT_MARGIN := 0.1
## 车往 -X 开，车门开在列车左侧（+Z），朝向站台和相机。
const DOOR_SIDE := -1.0
const TRACK_FROM := Vector3(44.0, 0.0, 0.0)
const TRACK_TO := Vector3(-44.0, 0.0, 0.0)
## 找一找只在停站剩下这么久以上时问车上的部件，免得刚问完车就开走。
const QUIZ_DWELL_LEFT := 4.0
## 停站时车头车中心的位置，车头车停在站台外，不被屏蔽门挡住。
const STOP_POINT := Vector3(-2.3, 0.0, 0.0)
const CRUISE_SPEED := 9.0
const BRAKE_DISTANCE := 14.0
const DEPART_SPEED := 11.0
const DEPART_ACCEL := 2.2
const DOOR_MOVE_TIME := 0.6
const OPEN_DELAY := 0.5
const DWELL_TIME := 10.0
## 孩子点过车上的部件后，至少再停这么久才关门。
const DWELL_EXTEND := 4.0
const CLOSE_TIME := 1.6
const NEXT_DELAY := 1.2
const ARRIVE_VOICE_DELAY := 1.4
const SIGNAL_POS := Vector3(-5.1, 0.0, -2.0)
const SIGN_POS := Vector3(1.9, 0.0, PSD_Z + 0.12)
const GATE_POS := Vector3(3.2, 0.0, 5.45)
const ESCALATOR_POS := Vector3(4.6, 0.0, 3.1)
const PASSENGER_POS := Vector3(3.4, 0.0, 2.1)
const STAFF_POS := Vector3(0.3, 0.0, 4.5)
## 坐地铁小任务：闸机外（闸机和站台前沿之间）、闸机里、黄线后面等车的位置。
const RIDE_TASK := "ride"
const GATE_OUTSIDE := Vector3(3.2, 0.0, 6.9)
const GATE_INSIDE := Vector3(3.2, 0.0, 4.6)
const LINE_SPOT := Vector3(2.6, 0.0, SAFETY_Z + 0.6)
## 第一个模式按钮的圆心。左下角被停站的车头车占着，三个按钮从车头右边排起，底下点不中任何热点。
const MODE_ANCHOR := Vector2(515.0, 925.0)
## 人和信号灯比真实比例放大，孩子好点。
const PEOPLE_SCALE := 1.35
const SIGNAL_SCALE := 1.3
const ESCALATOR_IDLE_SPEED := 0.5
const ESCALATOR_FAST_SPEED := 2.4
const ESCALATOR_RUN := 2.8
const ESCALATOR_RISE := 1.8
const ESCALATOR_WIDTH := 1.0
const ESCALATOR_STEPS := 10
## 站牌第二层只放音效和动画，台词按当前线路由场景播。
const SIGN_HOTSPOT := "station_sign"
const SIGN_LINE_LAYER := 1
const ARRIVE_VOICE_PREFIX := "arrive_"
const SIGN_VOICE_PREFIX := "sign_"

## 点按动画写这几个属性，场景每帧统一摆门和扶梯。
var train_door_tap := 0.0
var psd_tap := 0.0
var escalator_speed := ESCALATOR_IDLE_SPEED
## 停站开关门的开度，0..1。
var station_doors := 0.0
## 为 true 时停站不结束（测试和截图用）。
var hold_dwell := false
## 小任务期间为 true：停站不自动关门；孩子关门后不自动出站，孩子发车后不自动来下一班，都等孩子点。
## 进任务时车正在出站，下一班照常进站开门，任务从那时开始。
var task_holding := false

var phase := Phase.ARRIVING
var vehicle: Dictionary = {}
var line: Dictionary = {}

var _vehicles: Array[Dictionary] = []
var _vehicle_index := 0
var _track: TrackPath
var _follower: TrainFollower
var _train: Node3D
var _layout: TrainBuilder.Layout
var _train_players: Array[AnimationPlayer] = []
var _platform: Node3D
var _screen_doors: Node3D
var _screen_doors_far: Node3D
var _router: TapRouter
var _stop_s := 0.0
var _phase_time := 0.0
var _dwell_until := 0.0
var _arrive_voice_played := false
var _escalator_phase := 0.0
var _steps: Array[Node3D] = []
var _shown_doors := Vector2(-1.0, -1.0)
## 停站时门往这个开度走。平时是 1；小任务关门、任务叫来的车进站时是 0，等孩子点开门。
var _door_target := 1.0
var _task_action := ""
var _modes: QuizModes
## 坐地铁小任务在跑。站里的车照常走，但不自动来下一班；孩子叫来的车停着等孩子上车。
var _riding := false
var _ride_called := false
var _ride: PlatformRide


func _ready() -> void:
	Stage.add_environment(self)
	Stage.add_camera(self, CAMERA_TARGET, CAMERA_SIZE, CAMERA_PITCH, CAMERA_YAW)
	Geo.box(self, "Ground", Vector3(120.0, 0.1, 60.0), Vector3(0.0, -0.05, 0.0), Geo.GROUND)
	_track = TrackPath.create(self, "Track", PackedVector3Array([TRACK_FROM, TRACK_TO]))
	_stop_s = _track.curve.get_closest_offset(_track.to_local(STOP_POINT))
	_platform = Geo.group(self, "Platform")
	_build_platform_floor()
	_build_signal()
	_build_station_sign()
	_build_gate()
	_build_escalator()
	_build_passenger()
	_build_staff()
	_add_platform_animations()
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	_vehicles = ContentDB.vehicles_in_release(str(scene_row["release"]))
	var first := str(scene_row["vehicle_id"])
	for i: int in _vehicles.size():
		if str(_vehicles[i]["id"]) == first:
			_vehicle_index = i
	_preload_audio()
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	var no_rows: Array[Dictionary] = []
	_router.setup(self, no_rows, ContentDB.miss_sfx(SCENE_ID))
	_router.hotspot_tapped.connect(_on_hotspot_tapped)
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	HomeButton.attach(self)
	_ride = PlatformRide.new()
	_ride.name = "Ride"
	add_child(_ride)
	_ride.setup(_platform.get_node("Passenger") as Node3D, GATE_OUTSIDE + Vector3.UP * PLATFORM_TOP, GATE_INSIDE + Vector3.UP * PLATFORM_TOP, LINE_SPOT + Vector3.UP * PLATFORM_TOP, PSD_Z, ESCALATOR_POS + Vector3(-0.4, PLATFORM_TOP, 0.0), ESCALATOR_POS + Vector3(ESCALATOR_RUN + 0.3, PLATFORM_TOP + ESCALATOR_RISE, 0.0))
	_ride.boarded.connect(_on_boarded)
	_modes = QuizModes.attach(self, _router, SCENE_ID, MODE_ANCHOR, self)
	_modes.quiz.can_ask = can_ask
	load_vehicle(_vehicle_index)


func _process(delta: float) -> void:
	advance(delta)


func router() -> TapRouter:
	return _router


func modes() -> QuizModes:
	return _modes


func follower() -> TrainFollower:
	return _follower


func stop_s() -> float:
	return _stop_s


func vehicle_count() -> int:
	return _vehicles.size()


func is_dwelling() -> bool:
	return phase == Phase.DWELL


## 找一找：车上的部件只在停站、还要停一会儿时问。
func can_ask(id: String) -> bool:
	if not (ContentDB.hotspots.get(id, {}) as Dictionary).has("set"):
		return true
	if phase != Phase.DWELL:
		return false
	return hold_dwell or task_holding or _dwell_until - _phase_time >= QUIZ_DWELL_LEFT


func ride() -> PlatformRide:
	return _ride


func task_hold(on: bool, task_id := "") -> void:
	task_holding = on
	_task_action = ""
	var was_riding := _riding
	_riding = on and task_id == RIDE_TASK
	_ride_called = false
	if _riding:
		_door_target = 0.0
		_ride.begin()
		return
	if was_riding:
		_ride.end()
	if on:
		return
	_door_target = 1.0
	if phase == Phase.DWELL:
		_dwell_until = maxf(_dwell_until, _phase_time + DWELL_EXTEND)


## 旗子任务：停站、门全开时能开始。坐地铁：站里没车、乘客站在闸机外时能开始。
func task_ready(task_id := "") -> bool:
	if task_id == RIDE_TASK:
		return phase == Phase.GAP and _ride.at_gate()
	return phase == Phase.DWELL and station_doors >= 1.0


func task_do(action: String) -> void:
	_task_action = action
	match action:
		"close_doors":
			_door_target = 0.0
			_play_sfx("doors")
		"depart":
			_depart()
		"arrive":
			load_vehicle(_vehicle_index + 1)
		"open_doors":
			_door_target = 1.0
			_play_sfx("doors")
		"pass_gate":
			_play_sfx("gate")
			LayerPlayer.play(self, {"anim": "gate_open"})
			_ride.pass_gate()
		"wait_line":
			_ride_called = true
			_ride.wait_line()
			load_vehicle(_vehicle_index + 1)
			_door_target = 0.0
		"board":
			_ride.board(_train.get_node("Car2") as Node3D)


func task_busy() -> bool:
	match _task_action:
		"close_doors":
			return station_doors > 0.0
		"depart":
			return phase != Phase.GAP
		"arrive":
			return phase != Phase.DWELL
		"open_doors":
			return station_doors < 1.0
		"pass_gate":
			return _ride.busy()
		"wait_line":
			return _ride.busy() or phase != Phase.DWELL
		"board":
			return phase != Phase.GAP
	return false


## 乘客上了车：关门出站。
func _on_boarded() -> void:
	_play_sfx("doors")
	_set_phase(Phase.CLOSING)


## 换成第 index 辆车，从画面外开始进站。
func load_vehicle(index: int) -> void:
	_vehicle_index = posmod(index, _vehicles.size())
	vehicle = _vehicles[_vehicle_index]
	line = ContentDB.lines[str(vehicle["line_id"])]
	_layout = TrainBuilder.layout(vehicle)
	_drop(_follower)
	_drop(_train)
	for player: AnimationPlayer in _train_players:
		_drop(player)
	_train = TrainBuilder.build(self, vehicle, line, -1, DOOR_SIDE)
	_train_players = TrainBuilder.add_animations(self, _train, vehicle, PackedStringArray(["doors_open"]))
	var wheel_radius := TrainBuilder.TIRE_RADIUS if _layout.rubber_tires else TrainBuilder.WHEEL_RADIUS
	_follower = TrainFollower.attach(_track, _train, _layout.car_length + TrainBuilder.CAR_GAP, wheel_radius)
	_follower.set_process(false)
	_build_screen_doors()
	_paint_station_sign()
	station_doors = 0.0
	_shown_doors = Vector2(-1.0, -1.0)
	_update_doors()
	_router.rebind(ContentDB.hotspots_for(SCENE_ID, str(vehicle["hotspot_set"])))
	_start_arrival()


## 直接停站、开门，并一直停着（测试和截图用）。
func skip_to_dwell() -> void:
	hold_dwell = true
	_follower.s = _stop_s
	_follower.stop_at(_stop_s)
	_set_phase(Phase.DWELL)
	_phase_time = OPEN_DELAY + DOOR_MOVE_TIME
	station_doors = 1.0
	_update_doors()


func advance(delta: float) -> void:
	_phase_time += delta
	_follower.step(delta)
	match phase:
		Phase.ARRIVING:
			if not _arrive_voice_played and _phase_time >= ARRIVE_VOICE_DELAY:
				_play_arrive_voice()
			if _stop_s - _follower.s <= BRAKE_DISTANCE:
				_follower.stop_at(_stop_s)
				_play_sfx("brake")
				_set_phase(Phase.BRAKING)
		Phase.BRAKING:
			if not _arrive_voice_played and _phase_time >= ARRIVE_VOICE_DELAY:
				_play_arrive_voice()
			if not _follower.is_stopping():
				_play_sfx("doors")
				_set_phase(Phase.DWELL)
				_dwell_until = DWELL_TIME
		Phase.DWELL:
			if _phase_time >= OPEN_DELAY:
				station_doors = move_toward(station_doors, _door_target, delta / DOOR_MOVE_TIME)
			var taps_closed := is_zero_approx(train_door_tap) and is_zero_approx(psd_tap)
			var clearing := _riding and not _ride_called
			if clearing and _phase_time >= OPEN_DELAY + DOOR_MOVE_TIME:
				_play_sfx("doors")
				_set_phase(Phase.CLOSING)
			elif not hold_dwell and not task_holding and _phase_time >= _dwell_until and taps_closed:
				_play_sfx("doors")
				_set_phase(Phase.CLOSING)
		Phase.CLOSING:
			station_doors = move_toward(station_doors, 0.0, delta / DOOR_MOVE_TIME)
			if _phase_time >= CLOSE_TIME:
				_depart()
		Phase.DEPARTING:
			if _follower.s >= _follower.max_s() - 0.01:
				_set_phase(Phase.GAP)
		Phase.GAP:
			if _phase_time >= NEXT_DELAY and not _riding and not (task_holding and _task_action == "depart"):
				load_vehicle(_vehicle_index + 1)
	_update_doors()
	_update_escalator(delta)
	_ride.advance(delta)


func _start_arrival() -> void:
	hold_dwell = false
	_arrive_voice_played = false
	_follower.s = _follower.min_s()
	_follower.speed = CRUISE_SPEED
	_set_phase(Phase.ARRIVING)
	_play_sfx("arrive")
	_play_sfx("run")


func _depart() -> void:
	_follower.accelerate_to(DEPART_SPEED, DEPART_ACCEL)
	LayerPlayer.play(self, {"anim": "signal_green"})
	_play_sfx("run")
	_set_phase(Phase.DEPARTING)


func _set_phase(next: Phase) -> void:
	phase = next
	_phase_time = 0.0


func _play_sfx(key: String) -> void:
	var path := ContentDB.scene_sfx(SCENE_ID, key)
	if not path.is_empty():
		SfxPool.play(path)


## 进站播报不打断孩子刚点出来的语音。
func _play_arrive_voice() -> void:
	_arrive_voice_played = true
	if not VoiceQueue.is_playing():
		VoiceQueue.play(ContentDB.voice(ARRIVE_VOICE_PREFIX + str(line["id"])))


func _on_hotspot_tapped(id: String, layer: int) -> void:
	if id == SIGN_HOTSPOT and layer == SIGN_LINE_LAYER:
		VoiceQueue.play(ContentDB.voice(SIGN_VOICE_PREFIX + str(line["id"])))
	var row: Dictionary = ContentDB.hotspots.get(id, {})
	if row.has("set") and phase == Phase.DWELL:
		_dwell_until = maxf(_dwell_until, _phase_time + DWELL_EXTEND)


func _preload_audio() -> void:
	var voices: PackedStringArray = []
	for v: Dictionary in _vehicles:
		for prefix: String in [ARRIVE_VOICE_PREFIX, SIGN_VOICE_PREFIX]:
			voices.append(ContentDB.voice(prefix + str(v["line_id"])))
	VoiceQueue.preload_paths(voices)
	var scene_row: Dictionary = ContentDB.scenes[SCENE_ID]
	SfxPool.preload_paths(PackedStringArray((scene_row.get("sfx", {}) as Dictionary).values()))


## 先摘下再释放，新节点才能用回同一个名字。
func _drop(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()


## 只有停站时点按才能开门：车在跑、没车、正在关门时点门只出声。
func _update_doors() -> void:
	var tap_ok := phase == Phase.DWELL
	var train_tap := train_door_tap if tap_ok else 0.0
	var screen_tap := psd_tap if tap_ok else 0.0
	var shown := Vector2(_ease(maxf(station_doors, train_tap)), _ease(maxf(station_doors, screen_tap)))
	if shown == _shown_doors:
		return
	_shown_doors = shown
	TrainBuilder.set_doors_open(_train, _layout, shown.x)
	StationKit.set_screen_doors([_screen_doors, _screen_doors_far], _layout, shown.y)


func _ease(t: float) -> float:
	return smoothstep(0.0, 1.0, t)


func _update_escalator(delta: float) -> void:
	_escalator_phase += escalator_speed * delta
	var angle := atan2(ESCALATOR_RISE, ESCALATOR_RUN)
	var length := Vector2(ESCALATOR_RUN, ESCALATOR_RISE).length()
	var dir := Vector3(cos(angle), sin(angle), 0.0)
	var gap := length / float(_steps.size())
	for k: int in _steps.size():
		var along := fposmod(float(k) * gap + _escalator_phase, length)
		_steps[k].position = dir * along + Vector3(0.0, 0.08, 0.0)


func _build_platform_floor() -> void:
	var size := Vector3(PLATFORM_X.y - PLATFORM_X.x, PLATFORM_TOP, PLATFORM_Z.y - PLATFORM_Z.x)
	var center := Vector3((PLATFORM_X.x + PLATFORM_X.y) * 0.5, PLATFORM_TOP * 0.5, (PLATFORM_Z.x + PLATFORM_Z.y) * 0.5)
	Geo.box(_platform, "Floor", size, center, Geo.PLATFORM)
	var safety := Geo.box(_platform, "SafetyLine", Vector3(SAFETY_X.y - SAFETY_X.x, 0.01, SAFETY_WIDTH), Vector3((SAFETY_X.x + SAFETY_X.y) * 0.5, PLATFORM_TOP + 0.005, SAFETY_Z), Geo.SAFETY)
	safety.set_meta("hit_margin", SAFETY_HIT_MARGIN)
	var glow := Geo.box(safety, "Glow", Vector3(SAFETY_X.y - SAFETY_X.x, 0.012, SAFETY_WIDTH + 0.06), Vector3(0.0, 0.004, 0.0), Geo.HEADLIGHT, true)
	glow.visible = false
	Geo.box(_platform, "SafetyLineFar", Vector3(PLATFORM_X.y - SAFETY_X.y, 0.01, SAFETY_WIDTH), Vector3((SAFETY_X.y + PLATFORM_X.y) * 0.5, PLATFORM_TOP + 0.005, SAFETY_Z), Geo.SAFETY)


## 屏蔽门对准停站时的车门：车头车停在站台外，其余每节每个门一组。门数、门宽跟车型走，每班重建。
## 第二节车厢前的一段（ScreenDoors）是热点；再往后的（ScreenDoorsFar）伸出画面，只做样子。
func _build_screen_doors() -> void:
	_drop(_screen_doors)
	_drop(_screen_doors_far)
	_screen_doors = Geo.group(_platform, "ScreenDoors", Vector3(0.0, PLATFORM_TOP, PSD_Z))
	_screen_doors.set_meta("hit_margin", PSD_HIT_MARGIN)
	_screen_doors_far = Geo.group(_platform, "ScreenDoorsFar", Vector3(0.0, PLATFORM_TOP, PSD_Z))
	var spacing := _layout.car_length + TrainBuilder.CAR_GAP
	for car: int in range(1, int(vehicle["game_cars"])):
		var p := _stop_s - float(car) * spacing
		var xs: Array[float] = []
		for offset: float in _layout.door_offsets:
			xs.append((_track.position_at(p) + _track.forward_at(p) * offset).x)
		StationKit.add_screen_doors(_screen_doors if car == 1 else _screen_doors_far, car, xs, _layout, spacing - 0.02)


func _build_signal() -> void:
	var post := Geo.group(_platform, "Signal", SIGNAL_POS)
	post.scale = Vector3.ONE * SIGNAL_SCALE
	Geo.cylinder(post, "Pole", 0.06, 2.6, Vector3(0.0, 1.3, 0.0), Geo.METAL_DARK)
	var lamp := Geo.group(post, "Lamp", Vector3(0.0, 2.7, 0.0))
	Geo.box(lamp, "Housing", Vector3(0.36, 0.8, 0.3), Vector3.ZERO, Geo.INK)
	Geo.sphere(lamp, "Red", 0.12, Vector3(0.0, 0.18, 0.14), Geo.LAMP_RED, true)
	var green := Geo.sphere(lamp, "Green", 0.12, Vector3(0.0, -0.18, 0.14), Geo.LAMP_GREEN, true)
	green.visible = false


## 站牌挂在屏蔽门顶上，前面没有东西挡。只建一次；换车时 _paint_station_sign 换颜色和字。
func _build_station_sign() -> void:
	StationKit.build_sign(_platform, SIGN_POS + Vector3.UP * (PLATFORM_TOP + PSD_HEIGHT + 0.22))


func _paint_station_sign() -> void:
	StationKit.paint_sign(_platform.get_node("StationSign"), line, str(line["name_zh"]))


func _build_gate() -> void:
	var gate := Geo.group(_platform, "Gate", GATE_POS + Vector3.UP * PLATFORM_TOP)
	for x: float in [-0.55, 0.55]:
		Geo.box(gate, "Cabinet%d" % (1 if x < 0.0 else 2), Vector3(0.3, 0.9, 1.0), Vector3(x, 0.45, 0.0), Geo.METAL)
	Geo.box(gate, "Reader", Vector3(0.2, 0.04, 0.25), Vector3(0.55, 0.92, 0.3), Geo.LAMP_GREEN, true)
	for side: int in 2:
		var sign := -1.0 if side == 0 else 1.0
		var flap := Geo.group(gate, "FlapL" if side == 0 else "FlapR", Vector3(sign * 0.4, 0.6, 0.0))
		Geo.box(flap, "Panel", Vector3(0.36, 0.34, 0.04), Vector3(-sign * 0.18, 0.0, 0.0), Geo.LAMP_RED)


## 自动扶梯：沿 +X 往上走，台阶沿斜面循环滚动，速度由 escalator_speed 决定。
func _build_escalator() -> void:
	var esc := Geo.group(_platform, "Escalator", ESCALATOR_POS + Vector3.UP * PLATFORM_TOP)
	var angle := atan2(ESCALATOR_RISE, ESCALATOR_RUN)
	var length := Vector2(ESCALATOR_RUN, ESCALATOR_RISE).length()
	var mid := Vector3(ESCALATOR_RUN * 0.5, ESCALATOR_RISE * 0.5, 0.0)
	var normal := Vector3(-sin(angle), cos(angle), 0.0)
	var truss := Geo.box(esc, "Truss", Vector3(length + 0.5, 0.36, ESCALATOR_WIDTH + 0.16), mid - normal * 0.2, Geo.METAL)
	truss.rotation.z = angle
	Geo.box(esc, "Landing", Vector3(0.8, 0.2, ESCALATOR_WIDTH + 0.6), Vector3(ESCALATOR_RUN + 0.5, ESCALATOR_RISE - 0.1, 0.0), Geo.PLATFORM)
	Geo.box(esc, "Wall", Vector3(0.2, ESCALATOR_RISE - 0.2, ESCALATOR_WIDTH + 0.6), Vector3(ESCALATOR_RUN + 0.8, (ESCALATOR_RISE - 0.2) * 0.5, 0.0), Geo.METAL_DARK)
	for side: int in 2:
		var z := (ESCALATOR_WIDTH * 0.5 + 0.04) * (-1.0 if side == 0 else 1.0)
		var glass := Geo.box(esc, "Glass%d" % (side + 1), Vector3(length, 0.7, 0.04), mid + normal * 0.45 + Vector3(0.0, 0.0, z), Geo.GLASS)
		glass.rotation.z = angle
		var rail := Geo.box(esc, "Handrail%d" % (side + 1), Vector3(length + 0.3, 0.08, 0.1), mid + normal * 0.82 + Vector3(0.0, 0.0, z), Geo.INK)
		rail.rotation.z = angle
	var steps := Geo.group(esc, "Steps")
	_steps.clear()
	for k: int in ESCALATOR_STEPS:
		_steps.append(Geo.box(steps, "Step%d" % (k + 1), Vector3(0.3, 0.12, ESCALATOR_WIDTH), Vector3.ZERO, Geo.DOOR))
	_update_escalator(0.0)


func _build_passenger() -> void:
	var person := Geo.group(_platform, "Passenger", PASSENGER_POS + Vector3.UP * PLATFORM_TOP)
	person.scale = Vector3.ONE * PEOPLE_SCALE
	person.set_meta("hit_margin", STAFF_HIT_MARGIN)
	Geo.box(person, "Legs", Vector3(0.3, 0.42, 0.2), Vector3(0.0, 0.21, 0.0), Geo.PANTS)
	Geo.capsule(person, "Body", 0.22, 0.7, Vector3(0.0, 0.72, 0.0), Geo.SHIRT)
	Geo.sphere(person, "Face", 0.2, Vector3(0.0, 1.27, 0.0), Geo.SKIN)
	var arm := Geo.group(person, "Arm", Vector3(0.24, 0.98, 0.0))
	arm.rotation.z = 0.2
	Geo.box(arm, "Sleeve", Vector3(0.1, 0.45, 0.1), Vector3(0.0, -0.22, 0.0), Geo.SHIRT)


## 站务员：深色制服、黄色背心、帽子，手里拿一面小旗。
func _build_staff() -> void:
	var staff := Geo.group(_platform, "Staff", STAFF_POS + Vector3.UP * PLATFORM_TOP)
	staff.scale = Vector3.ONE * PEOPLE_SCALE
	staff.set_meta("hit_margin", STAFF_HIT_MARGIN)
	Geo.box(staff, "Legs", Vector3(0.3, 0.42, 0.2), Vector3(0.0, 0.21, 0.0), Geo.PANTS)
	Geo.capsule(staff, "Body", 0.22, 0.7, Vector3(0.0, 0.72, 0.0), Geo.PANTS)
	Geo.box(staff, "Vest", Vector3(0.46, 0.3, 0.46), Vector3(0.0, 0.8, 0.0), Geo.SAFETY)
	Geo.sphere(staff, "Face", 0.2, Vector3(0.0, 1.27, 0.0), Geo.SKIN)
	Geo.cylinder(staff, "Cap", 0.2, 0.1, Vector3(0.0, 1.44, 0.0), Geo.PANTS, Vector3.ZERO, 12)
	Geo.box(staff, "Brim", Vector3(0.18, 0.03, 0.3), Vector3(-0.18, 1.4, 0.0), Geo.INK)
	var arm := Geo.group(staff, "Arm", Vector3(0.24, 0.98, 0.0))
	arm.rotation.z = 0.3
	Geo.box(arm, "Sleeve", Vector3(0.1, 0.45, 0.1), Vector3(0.0, -0.22, 0.0), Geo.PANTS)
	Geo.cylinder(arm, "Stick", 0.02, 0.6, Vector3(0.0, -0.5, 0.0), Geo.INK, Vector3.ZERO, 6)
	Geo.box(arm, "Flag", Vector3(0.3, 0.2, 0.02), Vector3(0.16, -0.72, 0.0), Geo.LAMP_RED)


func _add_platform_animations() -> void:
	var tap := [[0.0, 0.0], [0.5, 1.0], [2.5, 1.0], [3.0, 0.0]]
	AnimKit.add(self, "doors_open", 3.0, {".:train_door_tap": tap})
	AnimKit.add(self, "psd_open", 3.0, {".:psd_tap": tap})
	AnimKit.add(self, "escalator_fast", 3.0, {
		".:escalator_speed": [[0.0, ESCALATOR_IDLE_SPEED], [0.3, ESCALATOR_FAST_SPEED], [2.5, ESCALATOR_FAST_SPEED], [3.0, ESCALATOR_IDLE_SPEED]],
	})
	AnimKit.add(self, "signal_green", 3.0, {
		"Platform/Signal/Lamp/Red:visible": [[0.0, true], [0.1, false], [2.9, true]],
		"Platform/Signal/Lamp/Green:visible": [[0.0, false], [0.1, true], [2.9, false]],
	})
	AnimKit.add(self, "gate_open", 2.4, {
		"Platform/Gate/FlapL:rotation:y": [[0.0, 0.0], [0.4, -1.45], [1.9, -1.45], [2.4, 0.0]],
		"Platform/Gate/FlapR:rotation:y": [[0.0, 0.0], [0.4, 1.45], [1.9, 1.45], [2.4, 0.0]],
	})
	AnimKit.add(self, "passenger_wave", 1.8, {
		"Platform/Passenger/Arm:rotation:z": [[0.0, 0.2], [0.3, 2.7], [0.6, 2.2], [0.9, 2.7], [1.2, 2.2], [1.8, 0.2]],
	})
	AnimKit.add(self, "staff_wave", 2.0, {
		"Platform/Staff/Arm:rotation:z": [[0.0, 0.3], [0.3, 2.6], [0.6, 1.9], [0.9, 2.6], [1.2, 1.9], [1.5, 2.6], [2.0, 0.3]],
	})
	AnimKit.add(self, "safety_flash", 1.6, {
		"Platform/SafetyLine/Glow:visible": [[0.0, true], [0.3, false], [0.6, true], [0.9, false], [1.2, true], [1.6, false]],
	})
	var pulse := [[0.0, Vector3.ONE], [0.2, Vector3.ONE * 1.35], [0.4, Vector3.ONE], [0.6, Vector3.ONE * 1.35], [0.8, Vector3.ONE]]
	AnimKit.add(self, "sign_flash", 0.8, {
		"Platform/StationSign/Disc:scale": pulse,
		"Platform/StationSign/Number:scale": pulse,
	})
