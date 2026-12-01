extends Node3D
## 单推杆驾驶：三角形环线，每条边中间一个车站。右下角推杆只改速度，速度积分成进度，列车不会脱轨。
## 接近车站播「前方到站」，停车位上方亮箭头。车在站台区域里慢下来，就缓动吸附到停车位，车门和屏蔽门一起开。
## 停几秒关门，播「可以开车了」。冲过站台不管，到下一站再停。相机从列车左前方斜看，平滑跟随。

enum Phase { RUNNING, DOCKING, DWELL, CLOSING }

const SCENE_ID := "drive"
const VEHICLE_SETTING := "drive_vehicle"
## 存档里的辅助停站开关，默认开。
const ASSIST_SETTING := "drive_assist"
## 环线是一个圆角等边三角形，按顶点顺序开。车站在前进方向左侧，也就是三角形内侧。
## 相机也在左侧，列车在画面上从右往左开，前方的路在左边，不被右下角的推杆挡住。
const LOOP_CORNERS: Array[Vector3] = [Vector3(-48.0, 0.0, 27.71), Vector3(48.0, 0.0, 27.71), Vector3(0.0, 0.0, -55.43)]
## 拐角是半径 18 米的圆弧，满速时车头每秒转三十度左右。
const CORNER_RADIUS := 18.0
const ARC_STEP_DEG := 10.0
const STRAIGHT_STEP := 4.0
const DOOR_SIDE := -1.0
const PLATFORM_TOP := 0.95
const PLATFORM_EDGE := 1.0
const PLATFORM_DEPTH := 3.6
const PSD_Z := 1.12
const SAFETY_Z := PSD_Z + 0.35
## 吸附窗口：车头车中心在停车位前 DOCK_BEFORE 米到后 DOCK_AFTER 米之间，速度不高于 DOCK_SPEED。
const DOCK_BEFORE := 12.0
## 满速拉满刹车要 7 米才停住，后沿多留 2 米反应余量。
const DOCK_AFTER := 9.0
const DOCK_SPEED := 0.8
const DOCK_PEAK_SPEED := 4.0
const DOCK_MIN_TIME := 0.8
const DOCK_MAX_TIME := 4.0
const ANNOUNCE_DIST := 30.0
const BRAKE_SFX_NOTCH := -0.5
const BRAKE_SFX_SPEED := 1.5
const OPEN_DELAY := 0.3
const DOOR_MOVE_TIME := 0.6
const DWELL_TIME := 5.0
const CLOSE_TIME := 1.2
const CAMERA_SIZE := 19.0
const CAMERA_PITCH := -38.0
## 相机从列车左侧再往车头方向转一点，看得到车头。
const CAMERA_YAW_AHEAD := 12.0
const CAMERA_LIFT := 1.0
## 画面往下挪，列车落在推杆上方，不被推杆挡住。
const CAMERA_RAISE := -1.6
## 接近车站时相机往停车位那边多看：离停车位 d 米时多看 d × (1 - d / ANNOUNCE_DIST) 米，两头都是 0。
const CAMERA_APPROACH := 1.0
const CAMERA_POS_FOLLOW := 4.0
const CAMERA_YAW_FOLLOW := 1.5
## 车身按加速度前后点头，按车速轻微抖动。
const SWAY_PER_ACCEL := 0.012
const SWAY_FOLLOW := 3.0
const RUMBLE := 0.006
const RUMBLE_FREQ := 17.0
const RUN_MIN_DB := -22.0
const RUN_MAX_DB := -4.0
const RUN_MIN_PITCH := 0.7
const RUN_MAX_PITCH := 1.3
const RUN_SILENT_SPEED := 0.05
const MARKER_AHEAD := 1.0
const MARKER_HEIGHT := 4.6
const MARKER_BOB := 0.35
const MARKER_BOB_FREQ := 4.0
const TREE_INSET := 6.0
const TREE_STEP := 0.12

var phase := Phase.RUNNING
var vehicle: Dictionary = {}
var line: Dictionary = {}
## 为 true 时停站不结束（测试和截图用）。
var hold_dwell := false
## 辅助停站：离停车位 zone 米内松手或下拉，由辅助把车停到停车位。参数来自 drive 行的 assist，空表示不辅助。
var assist: Dictionary = {}
var assist_on := false

var _track: TrackPath
var _follower: TrainFollower
var _train: Node3D
var _layout: TrainBuilder.Layout
var _throttle: Throttle
var _router: TapRouter
var _stations: Array[Dictionary] = []
var _stop_s: Array[float] = []
var _station_nodes: Array[Node3D] = []
var _screen_doors: Array[Node3D] = []
var _marker: Node3D
var _pivot: Node3D
var _camera: Camera3D
var _run_sound: AudioStreamPlayer
var _phase_time := 0.0
var _time := 0.0
var _target := -1
var _served := -1
var _announced := -1
var _doors := 0.0
var _shown_doors := -1.0
var _pitch := 0.0
var _last_notch := 0.0
var _dock_from := 0.0
var _dock_dist := 0.0
var _dock_speed := 0.0
var _dock_time := 1.0
var _idle := 0.0
var _passes := 0
## 等当前语音播完再播的一句（「前方到站」后面接「松手，车就停」）。
var _after_voice := ""


func _ready() -> void:
	Stage.add_environment(self)
	_camera = Stage.add_camera(self, Vector3.ZERO, CAMERA_SIZE, CAMERA_PITCH, 0.0)
	_camera.v_offset = CAMERA_RAISE
	_pivot = _camera.get_parent() as Node3D
	Geo.box(self, "Ground", Vector3(160.0, 0.1, 160.0), Vector3(0.0, -0.05, 0.0), Geo.GROUND)
	_track = TrackPath.create(self, "Track", _loop_points(), true)
	_build_trees()
	var row: Dictionary = ContentDB.scenes[SCENE_ID]
	assist = row.get("assist", {})
	assist_on = not assist.is_empty() and bool(SaveStore.get_setting(ASSIST_SETTING, true))
	vehicle = _pick_vehicle(row)
	line = ContentDB.lines[str(vehicle["line_id"])]
	_layout = TrainBuilder.layout(vehicle)
	_train = TrainBuilder.build(self, vehicle, line, -1, DOOR_SIDE)
	TrainBuilder.add_animations(self, _train, vehicle, PackedStringArray(["doors_open", "wheels_spin"]))
	var wheel_radius := TrainBuilder.TIRE_RADIUS if _layout.rubber_tires else TrainBuilder.WHEEL_RADIUS
	_follower = TrainFollower.attach(_track, _train, _layout.car_length + TrainBuilder.CAR_GAP, wheel_radius)
	_follower.set_process(false)
	_stations = ContentDB.stations(SCENE_ID)
	for i: int in mini(_stations.size(), LOOP_CORNERS.size()):
		_build_station(i)
	_build_marker()
	_preload_audio(row)
	_router = TapRouter.new()
	_router.name = "TapRouter"
	add_child(_router)
	_router.setup(self, ContentDB.hotspots_for(SCENE_ID, str(vehicle["hotspot_set"])), ContentDB.miss_sfx(SCENE_ID))
	TapRipple.attach(_router)
	TouchLog.add_to(self, _router)
	HomeButton.attach(self)
	_throttle = Throttle.attach(self, ContentDB.scene_sfx(SCENE_ID, "lever"))
	_throttle.grabbed.connect(func() -> void: PlayLog.event(SCENE_ID, "throttle_first", {"secs": "%.1f" % _time}), CONNECT_ONE_SHOT)
	_run_sound = AudioStreamPlayer.new()
	_run_sound.name = "RunSound"
	_run_sound.bus = Volume.SFX_BUS
	_run_sound.stream = _loop_stream(ContentDB.scene_sfx(SCENE_ID, "run"))
	add_child(_run_sound)
	start_at(0)
	VoiceQueue.play(ContentDB.voice("drive_go"))


func _process(delta: float) -> void:
	advance(delta)


func throttle() -> Throttle:
	return _throttle


func router() -> TapRouter:
	return _router


func follower() -> TrainFollower:
	return _follower


func station_count() -> int:
	return _stop_s.size()


func stop_s(index: int) -> float:
	return _stop_s[index]


func target_station() -> int:
	return _target


func marker() -> Node3D:
	return _marker


func doors_open_amount() -> float:
	return _doors


func screen_doors(index: int) -> Node3D:
	return _screen_doors[index]


## 带符号的进度差：停车位在车头前方为正，已经开过为负。
func signed_distance(index: int) -> float:
	var total := _track.length()
	return wrapf(_stop_s[index] - _follower.s, -total * 0.5, total * 0.5)


## 车停在第 index 站，门关着，可以开车。
func start_at(index: int) -> void:
	_follower.s = _stop_s[index]
	_follower.speed = 0.0
	_served = index
	_announced = index
	_doors = 0.0
	_set_phase(Phase.RUNNING)
	_update_target()
	_snap_camera()
	advance(0.0)


## 直接停到第 index 站并开门，一直停着（测试和截图用）。
func skip_to_dwell(index: int) -> void:
	hold_dwell = true
	_follower.s = _stop_s[index]
	_follower.speed = 0.0
	_target = index
	_served = index
	_doors = 1.0
	_set_phase(Phase.DWELL)
	_phase_time = OPEN_DELAY + DOOR_MOVE_TIME
	_snap_camera()
	advance(0.0)


func advance(delta: float) -> void:
	_time += delta
	_phase_time += delta
	var before := _follower.speed
	match phase:
		Phase.RUNNING:
			_run(delta)
		Phase.DOCKING:
			_dock(delta)
		Phase.DWELL:
			if _phase_time >= OPEN_DELAY:
				_doors = move_toward(_doors, 1.0, delta / DOOR_MOVE_TIME)
			if not hold_dwell and _phase_time >= DWELL_TIME:
				_play_sfx("doors")
				_set_phase(Phase.CLOSING)
		Phase.CLOSING:
			_doors = move_toward(_doors, 0.0, delta / DOOR_MOVE_TIME)
			if _phase_time >= CLOSE_TIME:
				_doors = 0.0
				_set_phase(Phase.RUNNING)
				VoiceQueue.play(ContentDB.voice("drive_go"))
	_throttle.dimmed = phase != Phase.RUNNING
	_update_hints(delta)
	var accel := (_follower.speed - before) / delta if delta > 0.0 else 0.0
	_update_sway(accel, delta)
	_update_doors()
	_update_marker()
	_update_run_sound()
	_update_camera(delta)


func _run(delta: float) -> void:
	var notch := _throttle.notch
	if notch <= BRAKE_SFX_NOTCH and _last_notch > BRAKE_SFX_NOTCH and _follower.speed >= BRAKE_SFX_SPEED:
		_play_sfx("brake")
	_last_notch = notch
	if is_assisting():
		_follower.speed = DrivePhysics.assist_speed(_follower.speed, signed_distance(_target), delta)
	else:
		_follower.speed = DrivePhysics.next_speed(_follower.speed, notch, delta)
	_follower.step(delta)
	var was := _target
	_update_target()
	if was >= 0 and _target != was and was != _served:
		_passes += 1
		PlayLog.event(SCENE_ID, "overshoot", {"station": _stations[was]["id"]})
	if _target < 0:
		return
	var d := signed_distance(_target)
	if _announced != _target and d > 0.0 and d <= ANNOUNCE_DIST:
		_announced = _target
		VoiceQueue.play(ContentDB.voice("drive_next_" + str(_stations[_target]["id"])))
		if assist_on and _passes >= int(assist["hint_after_pass"]):
			_after_voice = "drive_hint_release"
	if d <= DOCK_BEFORE and d >= -DOCK_AFTER and _follower.speed <= DOCK_SPEED:
		_start_docking(d)


## 辅助接管：开着辅助，离目标站的停车位 zone 米内（开过了不到 DOCK_AFTER 也算），推杆松开或往下拉。
func is_assisting() -> bool:
	if not assist_on or phase != Phase.RUNNING or _target < 0 or _throttle.notch >= DrivePhysics.DEAD_ZONE:
		return false
	var d := signed_distance(_target)
	return d <= float(assist["zone"]) and d >= -DOCK_AFTER


## 提示：车停着、没人碰推杆时箭头闪；停够 idle_hint 秒播「往上推，开车啦」。排着的语音等前一句播完再播。
func _update_hints(delta: float) -> void:
	var waiting := assist_on and phase == Phase.RUNNING and _follower.speed < 0.05 and not _throttle.is_held()
	_throttle.hint = waiting
	_idle = _idle + delta if waiting and not VoiceQueue.is_playing() else 0.0
	if waiting and _idle >= float(assist["idle_hint"]):
		_idle = 0.0
		VoiceQueue.play(ContentDB.voice("drive_hint_push"))
	if not _after_voice.is_empty() and not VoiceQueue.is_playing():
		VoiceQueue.play(ContentDB.voice(_after_voice))
		_after_voice = ""


## 目标站：前方最近的站（开过不到 DOCK_AFTER 也算），刚停过的那站除外。开出窗口后不再除外。
func _update_target() -> void:
	if _served >= 0:
		var d := signed_distance(_served)
		if d < -DOCK_AFTER or d > DOCK_BEFORE:
			_served = -1
	var best := -1
	var best_d := INF
	for i: int in _stop_s.size():
		if i == _served:
			continue
		var d := signed_distance(i)
		if d < -DOCK_AFTER:
			d += _track.length()
		if d < best_d:
			best = i
			best_d = d
	_target = best


## 三次埃尔米特缓动：起点速度接上当前车速，终点速度为 0。开过了也能退回来。
func _start_docking(d: float) -> void:
	_dock_from = _follower.s
	_dock_dist = d
	_dock_speed = _follower.speed
	_dock_time = clampf(1.5 * absf(d) / DOCK_PEAK_SPEED, DOCK_MIN_TIME, DOCK_MAX_TIME)
	_set_phase(Phase.DOCKING)


## 按缓动曲线算这一步要走的距离，交给跟随器走，车轮跟着转（退回时倒着转）。
func _dock(delta: float) -> void:
	var u := minf(_phase_time / _dock_time, 1.0)
	var v0 := _dock_speed * _dock_time
	var h := _dock_dist * (3.0 * u * u - 2.0 * u * u * u) + v0 * (u - 2.0 * u * u + u * u * u)
	var dh := _dock_dist * (6.0 * u - 6.0 * u * u) + v0 * (1.0 - 4.0 * u + 3.0 * u * u)
	var total := _track.length()
	var ds := wrapf(_dock_from + h - _follower.s, -total * 0.5, total * 0.5)
	if delta > 0.0:
		_follower.speed = ds / delta
		_follower.step(delta)
	_follower.speed = dh / _dock_time if u < 1.0 else 0.0
	if u >= 1.0:
		_follower.s = _stop_s[_target]
		_served = _target
		_announced = _target
		_passes = 0
		_set_phase(Phase.DWELL)
		_play_sfx("doors")
		PlayLog.event(SCENE_ID, "dock_open", {"station": _stations[_target]["id"]})
		VoiceQueue.play(ContentDB.voice("drive_arrive_" + str(_stations[_target]["id"])))


func _set_phase(next: Phase) -> void:
	phase = next
	_phase_time = 0.0


func _pick_vehicle(row: Dictionary) -> Dictionary:
	var fallback: Dictionary = ContentDB.vehicles[str(row["vehicle_id"])]
	var wanted := str(SaveStore.get_setting(VEHICLE_SETTING, ""))
	for candidate: Dictionary in ContentDB.swappable_vehicles(SCENE_ID):
		if candidate["id"] == wanted:
			return candidate
	return fallback


## 每条边：一段直线（等距取点，共线所以是直的），再接一段圆弧拐到下一条边。
func _loop_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	var n := LOOP_CORNERS.size()
	for i: int in n:
		var a := LOOP_CORNERS[i]
		var b := LOOP_CORNERS[(i + 1) % n]
		var c := LOOP_CORNERS[(i + 2) % n]
		var d_in := (b - a).normalized()
		var d_out := (c - b).normalized()
		var from := a + d_in * _corner_cut()
		var to := b - d_in * _corner_cut()
		var count := maxi(ceili(from.distance_to(to) / STRAIGHT_STEP), 1)
		for k: int in count:
			points.append(from.lerp(to, float(k) / float(count)))
		var turn := d_in.signed_angle_to(d_out, Vector3.UP)
		var center := to + d_in.rotated(Vector3.UP, signf(turn) * PI * 0.5) * CORNER_RADIUS
		var arm := to - center
		var steps := maxi(ceili(absf(rad_to_deg(turn)) / ARC_STEP_DEG), 1)
		for k: int in steps:
			points.append(center + arm.rotated(Vector3.UP, turn * float(k) / float(steps)))
	return points


## 圆弧和两条边相切，切点离顶点的距离。
func _corner_cut() -> float:
	var a := LOOP_CORNERS[0]
	var b := LOOP_CORNERS[1]
	var c := LOOP_CORNERS[2]
	var inner := (a - b).angle_to(c - b)
	return CORNER_RADIUS / tan(inner * 0.5)


## 停车位：车头车中心。整列车和站台落在这条边的直线段正中。
func _station_point(index: int) -> Vector3:
	var a := LOOP_CORNERS[index]
	var b := LOOP_CORNERS[(index + 1) % LOOP_CORNERS.size()]
	var spacing := _layout.car_length + TrainBuilder.CAR_GAP
	var back := float(int(vehicle["game_cars"]) - 1) * spacing + _layout.car_length * 0.5
	return a.lerp(b, 0.5) + (b - a).normalized() * (back * 0.5)


func _side_point(index: int, t: float) -> Vector3:
	return LOOP_CORNERS[index].lerp(LOOP_CORNERS[(index + 1) % LOOP_CORNERS.size()], t)


## 一座车站：站台、安全线、对准停站车门的屏蔽门、站牌。站根节点 X 朝后（列车往 -X 开），Z 指向站台，和站台场景一致。
func _build_station(index: int) -> void:
	var s := _track.curve.get_closest_offset(_track.to_local(_station_point(index)))
	_stop_s.append(s)
	var forward := _track.forward_at(s)
	var side := Vector3.UP.cross(forward).normalized()
	var station := Geo.group(self, "Station%d" % (index + 1))
	station.global_transform = Transform3D(Basis(-forward, Vector3.UP, side), _track.position_at(s))
	_station_nodes.append(station)
	var spacing := _layout.car_length + TrainBuilder.CAR_GAP
	var cars := int(vehicle["game_cars"])
	var back := float(cars - 1) * spacing + _layout.car_length * 0.5 + 1.2
	var front := -(_layout.car_length * 0.5 + 1.6)
	var length := back - front
	var mid := (front + back) * 0.5
	Geo.box(station, "Floor", Vector3(length, PLATFORM_TOP, PLATFORM_DEPTH), Vector3(mid, PLATFORM_TOP * 0.5, PLATFORM_EDGE + PLATFORM_DEPTH * 0.5), Geo.PLATFORM)
	Geo.box(station, "SafetyLine", Vector3(length, 0.01, 0.14), Vector3(mid, PLATFORM_TOP + 0.005, SAFETY_Z), Geo.SAFETY)
	var doors := Geo.group(station, "ScreenDoors", Vector3(0.0, PLATFORM_TOP, PSD_Z))
	for car: int in cars:
		var p := s - float(car) * spacing
		var xs: Array[float] = []
		for offset: float in _layout.door_offsets:
			xs.append(station.to_local(_track.position_at(p) + _track.forward_at(p) * offset).x)
		StationKit.add_screen_doors(doors, car + 1, xs, _layout, spacing - 0.02)
	_screen_doors.append(doors)
	var sign := StationKit.build_sign(station, Vector3(spacing, PLATFORM_TOP + StationKit.PSD_HEIGHT + 0.22, PSD_Z + 0.12))
	var title := str(_stations[index]["name_zh"])
	StationKit.paint_sign(sign, line, title)
	if title.length() > 4:
		(sign.get_node("Name") as Label3D).font_size = 76


## 停车标记：停车位上方一个上下浮动、慢慢转的大红箭头，轨道上一条发光的黄色停车线。
func _build_marker() -> void:
	_marker = Geo.group(self, "StopMarker")
	var arrow := Geo.group(_marker, "Arrow", Vector3(0.0, MARKER_HEIGHT, 0.0))
	Geo.box(arrow, "Shaft", Vector3(0.6, 1.3, 0.6), Vector3(0.0, 1.2, 0.0), Geo.LAMP_RED, true)
	var tip := CylinderMesh.new()
	tip.top_radius = 1.1
	tip.bottom_radius = 0.0
	tip.height = 1.1
	tip.radial_segments = 4
	tip.rings = 0
	var head := MeshInstance3D.new()
	head.name = "Tip"
	head.mesh = tip
	head.material_override = Geo.material(Geo.LAMP_RED, true)
	arrow.add_child(head)
	Geo.box(_marker, "Line", Vector3(0.6, 0.04, 3.2), Vector3(0.0, 0.16, 0.0), Geo.SAFETY, true)
	_marker.visible = false


func _update_marker() -> void:
	var showing := _target >= 0 and (phase == Phase.DOCKING or phase == Phase.RUNNING and signed_distance(_target) <= ANNOUNCE_DIST)
	_marker.visible = showing
	if not showing:
		return
	var s := _stop_s[_target] + MARKER_AHEAD
	var forward := _track.forward_at(s)
	_marker.global_transform = Transform3D(Basis(forward, Vector3.UP, forward.cross(Vector3.UP).normalized()), _track.position_at(s))
	var arrow := _marker.get_node("Arrow") as Node3D
	arrow.position.y = MARKER_HEIGHT + MARKER_BOB * sin(_time * MARKER_BOB_FREQ)
	arrow.rotation.y = _time * 1.5


func _build_trees() -> void:
	var trees := Geo.group(self, "Trees")
	var center := Vector3.ZERO
	for corner: Vector3 in LOOP_CORNERS:
		center += corner / float(LOOP_CORNERS.size())
	var k := 0
	for i: int in LOOP_CORNERS.size():
		var t := 0.15
		while t < 0.9:
			var p := _side_point(i, t)
			var outward := p - center
			outward.y = 0.0
			var spot := p + outward.normalized() * (TREE_INSET + float(k % 3) * 1.5)
			var tree := Geo.group(trees, "Tree%d" % (k + 1), spot)
			Geo.cylinder(tree, "Trunk", 0.18, 1.2, Vector3(0.0, 0.6, 0.0), Geo.SLEEPER, Vector3.ZERO, 8)
			Geo.sphere(tree, "Crown", 0.7 + float(k % 2) * 0.2, Vector3(0.0, 1.8, 0.0), Geo.LAMP_GREEN, false, 10, 6)
			k += 1
			t += TREE_STEP


## 车身每帧回到跟随器摆好的位置，再按加速度点头、按车速轻抖。
func _update_sway(accel: float, delta: float) -> void:
	if delta > 0.0:
		_pitch = lerpf(_pitch, accel * SWAY_PER_ACCEL, 1.0 - exp(-SWAY_FOLLOW * delta))
	var roll := RUMBLE * _follower.speed / DrivePhysics.MAX_SPEED * sin(_time * RUMBLE_FREQ)
	_follower.s = _follower.s
	for car: Node in _train.get_children():
		var node := car as Node3D
		node.rotate_object_local(Vector3.BACK, _pitch)
		node.rotate_object_local(Vector3.RIGHT, roll)


func _update_doors() -> void:
	var shown := smoothstep(0.0, 1.0, _doors)
	if is_equal_approx(shown, _shown_doors):
		return
	_shown_doors = shown
	TrainBuilder.set_doors_open(_train, _layout, shown)
	var groups: Array[Node3D] = []
	if _target >= 0:
		groups.append(_screen_doors[_target])
	StationKit.set_screen_doors(groups, _layout, shown)


func _update_run_sound() -> void:
	var v := _follower.speed
	if v <= RUN_SILENT_SPEED:
		if _run_sound.playing:
			_run_sound.stop()
		return
	var k := clampf(v / DrivePhysics.MAX_SPEED, 0.0, 1.0)
	_run_sound.volume_db = lerpf(RUN_MIN_DB, RUN_MAX_DB, sqrt(k))
	_run_sound.pitch_scale = lerpf(RUN_MIN_PITCH, RUN_MAX_PITCH, k)
	if not _run_sound.playing and _run_sound.stream != null:
		_run_sound.play()


func _middle_s() -> float:
	return _follower.car_progress(mini(1, _follower.car_count() - 1))


func _camera_target() -> Vector3:
	return _track.position_at(_middle_s() + _approach_lead()) + Vector3.UP * CAMERA_LIFT


## 朝向只跟中间车厢走，不跟前看点走，弯道上转得慢。
func _camera_yaw() -> float:
	var side := Vector3.UP.cross(_track.forward_at(_middle_s())).normalized()
	return atan2(side.x, side.z) - deg_to_rad(CAMERA_YAW_AHEAD)


func _approach_lead() -> float:
	if _target < 0 or phase == Phase.DWELL or phase == Phase.CLOSING:
		return 0.0
	var d := clampf(signed_distance(_target), 0.0, ANNOUNCE_DIST)
	return CAMERA_APPROACH * d * (1.0 - d / ANNOUNCE_DIST)


func _snap_camera() -> void:
	_pivot.position = _camera_target()
	_pivot.rotation.y = _camera_yaw()


func _update_camera(delta: float) -> void:
	if delta <= 0.0:
		return
	_pivot.position = _pivot.position.lerp(_camera_target(), 1.0 - exp(-CAMERA_POS_FOLLOW * delta))
	_pivot.rotation.y = lerp_angle(_pivot.rotation.y, _camera_yaw(), 1.0 - exp(-CAMERA_YAW_FOLLOW * delta))


func _play_sfx(key: String) -> void:
	var path := ContentDB.scene_sfx(SCENE_ID, key)
	if not path.is_empty():
		SfxPool.play(path)


func _preload_audio(row: Dictionary) -> void:
	var voices: PackedStringArray = [ContentDB.voice("drive_go")]
	if assist_on:
		voices.append_array([ContentDB.voice("drive_hint_push"), ContentDB.voice("drive_hint_release")])
	for station: Dictionary in _stations:
		for prefix: String in ["drive_next_", "drive_arrive_"]:
			voices.append(ContentDB.voice(prefix + str(station["id"])))
	VoiceQueue.preload_paths(voices)
	SfxPool.preload_paths(PackedStringArray((row.get("sfx", {}) as Dictionary).values()))


## 运行声循环播放。Ogg 资源是共享的，复制一份再开循环。
func _loop_stream(path: String) -> AudioStream:
	var full := "res://assets/" + path
	if path.is_empty() or not ResourceLoader.exists(full):
		return null
	var stream := (load(full) as AudioStream).duplicate() as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	return stream
