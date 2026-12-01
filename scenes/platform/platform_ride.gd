class_name PlatformRide
extends Node
## 站台坐地铁小任务里的人：乘客走到闸机外、刷卡进站、站到黄线后、先下后上。
## 乘客节点（Platform/Passenger）是热点，始终留在站台上：上车那一刻车窗里出现半身乘客，乘客节点藏起来，
## 跟在下车那个人（粉衣服，没有热点）身上，点他就是点乘客。任务结束后下车的人坐扶梯上去离开，
## 乘客从扶梯上走下来回到原位。车怎么走由站台管，这里只管人。设计见 docs/plans/ride.md。

signal boarded

const WALK_SPEED := 1.6
const BOB_HEIGHT := 0.05
const BOB_RATE := 14.0
## 闸机开到一半才走。
const GATE_DELAY := 0.4
## 等车的人站在车门一侧，离门中心这么远；下车的人走出来再往另一侧让开。
const WAIT_ASIDE := 0.9
const STEP_ASIDE := 1.2
const STEP_OUT := 0.5
## 下车的人起步前等一下，让孩子先看到车门里有人。
const ALIGHT_DELAY := 0.5
## 走进屏蔽门这么远就换到车窗里。
const INSIDE_DEPTH := 0.35
const RIDER_Y := 1.5
const ALIGHT_SHIRT := Color("#FF8AD8")
## 上下扶梯的两个人分走扶梯两边。
const STAIR_LANE := 0.22
const ARRIVED := 0.02

class Walker:
	var node: Node3D
	var points: Array[Vector3] = []
	var delay := 0.0
	var travelled := 0.0
	## 走完接着走这一段。
	var next: Walker
	## 走完把节点删掉（下车的人坐扶梯离开）。
	var drop_at_end := false
	var bob := 0.0

	func _init(target: Node3D) -> void:
		node = target

	func busy() -> bool:
		return delay > 0.0 or not points.is_empty() or next != null

var passenger: Node3D
var alighter: Node3D
var rider: Node3D
var home := Vector3.ZERO
var outside := Vector3.ZERO
var inside := Vector3.ZERO
var line_x := 0.0
var line_z := 0.0
var floor_y := 0.0
var psd_z := 0.0

var _walkers: Array[Walker] = []
var _door := Vector3.ZERO
var _car: Node3D
var _boarding := false
## 乘客上了车：乘客节点藏着，跟在下车的人身上。
var _covered := false
## 坐扶梯离开的下车的人，走到顶才删。
var _leaving: Node3D
var stair_foot := Vector3.ZERO
var stair_top := Vector3.ZERO
## 乘客没被点按时的缩放；复制时用它，不带点按弹跳。
var _person_scale := Vector3.ONE


## 位置都是站台坐标（Platform 节点下）；y 是站台面高度。
## stair_bottom、stair_upper 是扶梯脚下和顶上站人的位置。
func setup(person: Node3D, gate_outside: Vector3, gate_inside: Vector3, line_spot: Vector3, screen_door_z: float, stair_bottom: Vector3, stair_upper: Vector3) -> void:
	stair_foot = stair_bottom
	stair_top = stair_upper
	passenger = person
	_person_scale = person.scale
	home = person.position
	floor_y = home.y
	outside = gate_outside
	inside = gate_inside
	line_x = line_spot.x
	line_z = line_spot.z
	psd_z = screen_door_z


## 进模式：乘客绕过闸机走到闸机外。
func begin() -> void:
	clear()
	var side := Vector3(minf(outside.x, inside.x) - 1.0, floor_y, inside.z)
	_walk(passenger, _off_stairs([side, Vector3(side.x, floor_y, outside.z), outside]))


## 退出或做完。乘客已上车：下车的人坐扶梯上去离开，乘客从扶梯上走下来回到原位。
## 还没上车：删掉下车的人，乘客走回原位。
func end() -> void:
	_boarding = false
	_walkers.clear()
	if _covered and is_instance_valid(alighter):
		_covered = false
		var lane := Vector3(0.0, 0.0, -STAIR_LANE)
		var leave := _walk(alighter, [stair_foot + lane, stair_top + lane])
		leave.drop_at_end = true
		_leaving = alighter
		alighter = null
		passenger.position = stair_top - lane
		passenger.visible = true
		_walk(passenger, [stair_foot - lane, home])
		return
	clear()
	_walk(passenger, _off_stairs([home]))


func clear() -> void:
	_walkers.clear()
	_boarding = false
	_covered = false
	passenger.visible = true
	_discard(alighter)
	alighter = null
	_discard(_leaving)
	_leaving = null


## 乘客还在扶梯上时，先走到扶梯脚下再去别处，不从半空斜着走。
func _off_stairs(points: Array[Vector3]) -> Array[Vector3]:
	if passenger.position.y > floor_y + BOB_HEIGHT * 2.0:
		var path: Array[Vector3] = [Vector3(stair_foot.x, floor_y, passenger.position.z)]
		path.append_array(points)
		return path
	return points


## 乘客站在闸机外、不在走。
func at_gate() -> bool:
	return not busy() and passenger.position.distance_to(outside) <= ARRIVED


func busy() -> bool:
	return _walkers.any(func(w: Walker) -> bool: return w.busy())


func pass_gate() -> void:
	_walk(passenger, [inside], GATE_DELAY)


func wait_line() -> void:
	_walk(passenger, [Vector3(line_x, floor_y, line_z)])


## 先下后上：乘客让到离他最近的车门一侧；门里走出一个人，直走出来再往另一侧让开；乘客再走进去。
## car 是有屏蔽门的车厢。
func board(car: Node3D) -> void:
	_car = car
	_door = _nearest_door(car)
	var side := signf(passenger.position.x - _door.x)
	if side == 0.0:
		side = 1.0
	alighter = _copy_of(passenger)
	alighter.position = Vector3(_door.x, floor_y, psd_z - INSIDE_DEPTH * 2.0)
	var out_z := line_z + STEP_OUT
	_walk(alighter, [Vector3(_door.x, floor_y, out_z), Vector3(_door.x - side * STEP_ASIDE, floor_y, out_z)], ALIGHT_DELAY)
	var wait := _walk(passenger, [Vector3(_door.x + side * WAIT_ASIDE, floor_y, line_z)])
	var path := Vector3(_door.x, floor_y, out_z).distance_to(alighter.position) + STEP_ASIDE
	wait.next = Walker.new(passenger)
	wait.next.delay = ALIGHT_DELAY + path / WALK_SPEED - WAIT_ASIDE / WALK_SPEED
	wait.next.points = [Vector3(_door.x, floor_y, line_z), Vector3(_door.x, floor_y, psd_z - INSIDE_DEPTH)]
	_boarding = true


## 乘客的复制品：去掉热点和点按高亮，换成粉衣服。
func _copy_of(person: Node3D) -> Node3D:
	var copy := person.duplicate() as Node3D
	var tag := copy.get_node_or_null("Hotspot")
	if tag != null:
		copy.remove_child(tag)
		tag.free()
	copy.name = "Alighter"
	copy.scale = _person_scale
	person.get_parent().add_child(copy)
	for mesh: Node in copy.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = null
	var shirt := Geo.material(ALIGHT_SHIRT)
	for path: String in ["Body", "Arm/Sleeve"]:
		var part := copy.get_node_or_null(path) as MeshInstance3D
		if part != null:
			part.material_override = shirt
	return copy


func advance(delta: float) -> void:
	for w: Walker in _walkers:
		_step(w, delta)
	var follow: Array[Walker] = []
	for w: Walker in _walkers:
		if w.next != null and w.delay <= 0.0 and w.points.is_empty():
			follow.append(w.next)
			w.next = null
	_walkers.append_array(follow)
	for w: Walker in _walkers:
		if w.drop_at_end and not w.busy():
			_discard(w.node)
	_walkers = _walkers.filter(func(w: Walker) -> bool: return w.busy() and is_instance_valid(w.node))
	if _boarding and passenger.position.z <= psd_z - INSIDE_DEPTH + ARRIVED:
		_swap()
	if _covered and is_instance_valid(alighter):
		passenger.position = alighter.position


## 乘客进了车：车窗里出现半身乘客；乘客节点藏起来，跟在下车的人身上。
func _swap() -> void:
	_boarding = false
	rider = PassengerKit.rider(_car, "RideRider", Geo.SHIRT, _window_spot(_car))
	rider.rotation.y = PI
	_walkers = _walkers.filter(func(w: Walker) -> bool: return w.node != passenger)
	if is_instance_valid(alighter):
		_covered = true
		passenger.visible = false
		passenger.position = alighter.position
	boarded.emit()


func _walk(node: Node3D, points: Array[Vector3], delay := 0.0) -> Walker:
	var w := Walker.new(node)
	w.points = points
	w.delay = delay
	_walkers.append(w)
	return w


func _step(w: Walker, delta: float) -> void:
	if not is_instance_valid(w.node):
		w.points.clear()
		return
	if w.delay > 0.0:
		w.delay -= delta
		return
	if w.points.is_empty():
		return
	var at := w.node.position - Vector3.UP * w.bob
	var to := w.points[0] - at
	var move := WALK_SPEED * delta
	w.travelled += move
	if to.length() <= move:
		at = w.points.pop_front()
	else:
		at += to.normalized() * move
	w.bob = 0.0 if w.points.is_empty() else absf(sin(w.travelled * BOB_RATE)) * BOB_HEIGHT
	w.node.position = at + Vector3.UP * w.bob


func _nearest_door(car: Node3D) -> Vector3:
	var platform := passenger.get_parent() as Node3D
	var best := Vector3.INF
	for child: Node in car.get_children():
		var door := child as Node3D
		if door == null or not door.name.begins_with("Door"):
			continue
		var p := platform.to_local(door.global_position)
		if best == Vector3.INF or absf(p.x - line_x) < absf(best.x - line_x):
			best = p
	return best


## 车窗里离车门最近的那扇窗，车厢坐标。
func _window_spot(car: Node3D) -> Vector3:
	var door_local := car.to_local((passenger.get_parent() as Node3D).to_global(_door))
	var x := door_local.x
	var windows := car.get_node_or_null("Windows")
	if windows != null:
		var best := INF
		for w: Node in windows.get_children():
			var wx := (w as Node3D).position.x
			if absf(wx - door_local.x) < best:
				best = absf(wx - door_local.x)
				x = wx
	return Vector3(x, RIDER_Y, -(TrainBuilder.BODY_WIDTH * 0.5 + 0.12))


## 先摘下再释放，同一帧里就找不到它了。
func _discard(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()
