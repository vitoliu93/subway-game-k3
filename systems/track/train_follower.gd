class_name TrainFollower
extends Node
## 让 TrainBuilder 建出的列车沿 TrackPath 跑。车头进度为 s，第 i 节车厢在 s - i * spacing。
## 每节车厢有自己的 PathFollow3D（挂在轨道下）。车厢节点留在 Train/CarN 原处，每步抄 PathFollow3D 的变换，
## 这样热点表和动画认的节点路径不变。speed 积分成 s；环线 s 取模，直线 s 夹在两端。
## 自带 _process 积分；场景要自己控制节奏时 set_process(false)，改调 step(delta)。

signal arrived

const MIN_STOP_SPEED := 0.5
## PathFollow3D 前向是 -Z，车厢前向是 +X。
const FRONT_FIX := Basis(Vector3.UP, PI * 0.5)

var track: TrackPath
var spacing := 4.0
var speed := 0.0
var s := 0.0: set = set_s

var _cars: Array[Node3D] = []
var _follows: Array[PathFollow3D] = []
var _wheels: Array[Node3D] = []
var _wheel_radius := 0.3
var _stopping := false
var _stop_from := 0.0
var _stop_dist := 0.0
var _stop_time := 1.0
var _stop_elapsed := 0.0
var _target_speed := 0.0
var _accel := 0.0


## 列车 train 的每个子节点算一节车厢。跟随器节点和 PathFollow3D 都挂在 track 下，车放在最靠后的合法位置。
static func attach(track_path: TrackPath, train: Node3D, car_spacing: float, wheel_radius: float) -> TrainFollower:
	var follower := TrainFollower.new()
	follower.name = "Follower_" + train.name
	follower.track = track_path
	follower.spacing = car_spacing
	follower._wheel_radius = wheel_radius
	for child: Node in train.get_children():
		var car := child as Node3D
		if car == null:
			continue
		follower._cars.append(car)
		var follow := PathFollow3D.new()
		follow.name = "Follow_%s_%s" % [train.name, car.name]
		follow.rotation_mode = PathFollow3D.ROTATION_Y
		follow.loop = track_path.closed
		follow.cubic_interp = true
		track_path.add_child(follow)
		follower._follows.append(follow)
		var wheels := car.get_node_or_null("Wheels")
		if wheels != null:
			for wheel: Node in wheels.get_children():
				follower._wheels.append(wheel as Node3D)
	track_path.add_child(follower)
	follower.s = follower.min_s()
	return follower


func _exit_tree() -> void:
	for follow: PathFollow3D in _follows:
		if is_instance_valid(follow):
			follow.queue_free()
	_follows.clear()


func _process(delta: float) -> void:
	step(delta)


func car_count() -> int:
	return _cars.size()


## 直线上 s 的下限：最后一节车厢刚好在起点。环线为 0。
func min_s() -> float:
	if track.closed:
		return 0.0
	return minf(float(_cars.size() - 1) * spacing, track.length())


func max_s() -> float:
	return track.length()


func car_progress(index: int) -> float:
	var p := s - float(index) * spacing
	return fposmod(p, track.length()) if track.closed else clampf(p, 0.0, track.length())


func set_s(value: float) -> void:
	if track == null:
		s = value
		return
	s = fposmod(value, track.length()) if track.closed else clampf(value, min_s(), max_s())
	_apply()


func is_stopping() -> bool:
	return _stopping


## 缓动停车：二次缓出，停在 target。duration 不给时按当前速度算，刹车起点速度不跳。
## 环线上只往前停，目标在后面就绕一圈。
func stop_at(target: float, duration := -1.0) -> void:
	var dist := target - s
	if track.closed:
		dist = fposmod(dist, track.length())
	else:
		dist = clampf(target, min_s(), max_s()) - s
	_accel = 0.0
	if is_zero_approx(dist):
		_stopping = false
		speed = 0.0
		arrived.emit()
		return
	_stopping = true
	_stop_from = s
	_stop_dist = dist
	_stop_elapsed = 0.0
	_stop_time = duration if duration > 0.0 else 2.0 * absf(dist) / maxf(absf(speed), MIN_STOP_SPEED)


## 匀加速到 target_speed，之后保持。
func accelerate_to(target_speed: float, accel: float) -> void:
	_stopping = false
	_target_speed = target_speed
	_accel = absf(accel)


func step(delta: float) -> void:
	if track == null or delta <= 0.0:
		return
	if _stopping:
		_step_stop(delta)
		return
	if _accel > 0.0:
		speed = move_toward(speed, _target_speed, _accel * delta)
		if is_equal_approx(speed, _target_speed):
			_accel = 0.0
	if is_zero_approx(speed):
		return
	var before := s
	var want := speed * delta
	s = s + want
	var moved := want if track.closed else s - before
	_spin_wheels(moved)
	if not is_equal_approx(moved, want):
		speed = 0.0
		_accel = 0.0


func _step_stop(delta: float) -> void:
	var u0 := minf(_stop_elapsed / _stop_time, 1.0)
	_stop_elapsed += delta
	var u := minf(_stop_elapsed / _stop_time, 1.0)
	var e0 := 1.0 - (1.0 - u0) * (1.0 - u0)
	var e := 1.0 - (1.0 - u) * (1.0 - u)
	speed = 2.0 * _stop_dist * (1.0 - u) / _stop_time
	s = _stop_from + _stop_dist * e
	_spin_wheels(_stop_dist * (e - e0))
	if u >= 1.0:
		_stopping = false
		speed = 0.0
		arrived.emit()


func _spin_wheels(distance: float) -> void:
	if is_zero_approx(distance):
		return
	var angle := distance / _wheel_radius
	for wheel: Node3D in _wheels:
		if is_instance_valid(wheel):
			wheel.rotation.z = wrapf(wheel.rotation.z - angle, -PI, PI)


func _apply() -> void:
	if not is_inside_tree():
		return
	for i: int in _cars.size():
		var follow := _follows[i]
		follow.progress = car_progress(i)
		var car := _cars[i]
		if is_instance_valid(car):
			car.global_transform = Transform3D(follow.global_transform.basis * FRONT_FIX, follow.global_transform.origin)


func _ready() -> void:
	_apply()
