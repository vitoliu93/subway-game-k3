class_name BogieFollower
extends RefCounted
## 按转向架跟随曲线的列车跟随器。每节车有前后两个转向架点，各自沿路径取位置：
## 第 i 节车中心在 s - i × 车距，前转向架在中心加 bogie_x，后转向架减 bogie_x（都按弧长）。
## 车体位置取两个转向架点的中点，朝向取后转向架指向前转向架的连线。弯道上车体中心落在弦上，
## 车头车尾往弯外甩，和真车一样。
## 车厢节点留在 Train/CarN 原处，每次 apply 写它的局部变换，所以路径坐标就是车厢父节点（Train）的坐标。
## 掉头（reverse）后车厢顺序倒过来，每节车朝向翻转：原来的尾车变成领头车。

var path: PolyPath
## 领头那节车的中心进度。
var s := 0.0
var spacing := 4.15
var bogie_x := 1.25
var car_length := 4.0
## 按领头顺序排的车厢；flipped 为 true 的车厢车头朝后。
var cars: Array[Node3D] = []
var flipped: Array[bool] = []

var _wheels: Array[Array] = []
var _wheel_radius := 0.3


static func attach(train: Node3D, info: TrainBuilder.Layout, wheel_radius: float) -> BogieFollower:
	var follower := BogieFollower.new()
	follower.spacing = info.car_length + TrainBuilder.CAR_GAP
	follower.bogie_x = info.bogie_x
	follower.car_length = info.car_length
	follower._wheel_radius = wheel_radius
	for child: Node in train.get_children():
		var car := child as Node3D
		if car == null:
			continue
		follower.cars.append(car)
		follower.flipped.append(false)
		var list: Array[Node3D] = []
		var wheels := car.get_node_or_null("Wheels")
		if wheels != null:
			for wheel: Node in wheels.get_children():
				list.append(wheel as Node3D)
		follower._wheels.append(list)
	return follower


func car_count() -> int:
	return cars.size()


func car_s(index: int) -> float:
	return s - float(index) * spacing


## 第 index 节车的转向架进度：front 为 true 时取沿路径靠前的那个。
func bogie_s(index: int, front: bool) -> float:
	return car_s(index) + (bogie_x if front else -bogie_x)


## 车头最前端的进度。
func nose_s() -> float:
	return s + car_length * 0.5


## 车尾最后端的进度。
func tail_s() -> float:
	return car_s(cars.size() - 1) - car_length * 0.5


## 往前走 ds（路径单位），车轮跟着转。
func move(ds: float) -> void:
	s += ds
	_spin(ds)
	apply()


## 路径的起点挪了（前面的旧段裁掉）：s 跟着平移，车不动。
func shift(ds: float) -> void:
	s += ds


## 掉头。new_s 是掉头后领头车（原来的尾车）在新路径上的中心进度。
func reverse(new_s: float) -> void:
	cars.reverse()
	_wheels.reverse()
	flipped.reverse()
	for i: int in flipped.size():
		flipped[i] = not flipped[i]
	s = new_s
	apply()


func apply() -> void:
	if path == null:
		return
	for i: int in cars.size():
		var car := cars[i]
		if not is_instance_valid(car):
			continue
		var front := path.position_at(bogie_s(i, true))
		var rear := path.position_at(bogie_s(i, false))
		var dir := front - rear
		dir.y = 0.0
		if dir.length_squared() < 1e-8:
			dir = path.forward_at(car_s(i))
		dir = dir.normalized()
		if flipped[i]:
			dir = -dir
		car.transform = Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), (front + rear) * 0.5)


func _spin(distance: float) -> void:
	if is_zero_approx(distance):
		return
	for i: int in cars.size():
		var angle := distance / _wheel_radius * (-1.0 if flipped[i] else 1.0)
		for wheel: Node3D in _wheels[i]:
			if is_instance_valid(wheel):
				wheel.rotation.z = wrapf(wheel.rotation.z - angle, -PI, PI)
