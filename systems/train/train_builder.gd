class_name TrainBuilder
extends RefCounted
## 按车型和线路数据搭卡通列车。Car1 是车头车，往 -X 方向依次排开。
## 保留三个识别特征：车头造型（head_style）、线路色腰带、车门数量（doors_per_side）。

const CAR_LENGTH := 4.0
const APM_CAR_LENGTH := 2.8
const CAR_GAP := 0.15
const CAR_END_MARGIN := 0.25
const BODY_WIDTH := 1.6
const BODY_HEIGHT := 1.6
const BODY_BOTTOM := 0.6
const STRIPE_HEIGHT := 0.26
const DOOR_HEIGHT := 1.25
const DOOR_MAX_WIDTH := 0.72
const DOOR_SHARE := 0.42
const DOOR_SEAM := 0.012
const DOOR_SLIDE_SHARE := 0.85
const WINDOW_GAP := 0.1
const WINDOW_HEIGHT := 0.5
const WINDOW_Y := BODY_BOTTOM + 1.1
const BOGIE_Y := 0.42
## 转向架中心离车厢端头的距离。
const BOGIE_INSET := 0.75
const ROOF_Y := BODY_BOTTOM + BODY_HEIGHT + 0.12
const AIRCON_X := -1.0
const AIRCON_SIZE := Vector3(1.1, 0.22, 1.0)
const WIND_SHEETS := 3
const COUPLER_Y := BODY_BOTTOM + 0.18
const COUPLER_LENGTH := 0.3
const COUPLER_PUSH := 0.18
## 腰带和车窗上下挨着，点击区只外扩一点，免得互相盖住。
const BELT_HIT_MARGIN := 0.1
const WINDOW_HIT_MARGIN := 0.08
## 驾驶台藏在车头壳里，拆开时才露出来。
const CAB_POS := Vector3(0.3, BODY_BOTTOM + 0.15, 0.0)
const CAB_SCREEN := Color("#7FD8FF")
const GLINT := Color(1.0, 1.0, 1.0, 0.8)
const WIND := Color(0.55, 0.82, 1.0, 0.85)
const WHEEL_RADIUS := 0.28
const WHEEL_WIDTH := 0.12
const WHEEL_SEGMENTS := 10
const WHEEL_X: Array[float] = [-1.55, -0.95, 0.95, 1.55]
const TIRE_RADIUS := 0.3
const TIRE_WIDTH := 0.2
const TIRE_X: Array[float] = [-0.85, 0.85]
const HEAD_SCALE := 1.3
const HEAD_HEIGHT := 1.3
const HEAD_HALF_WIDTH := 0.625
const LAMP_Y := 0.32
## 车头侧面腰带的高度范围（头部局部坐标），和车厢腰带对齐。
const BELT_Y := Vector2((BODY_BOTTOM + 0.45 - STRIPE_HEIGHT * 0.5 - (BODY_BOTTOM - 0.1)) / HEAD_SCALE, (BODY_BOTTOM + 0.45 + STRIPE_HEIGHT * 0.5 - (BODY_BOTTOM - 0.1)) / HEAD_SCALE)
## 司机头像和车灯长在车头上，点击区外扩小一点，不盖住车头。
const DRIVER_HIT_MARGIN := 0.1
const DRIVER_HIT_MIN_SIZE := 0.645
const HEADLIGHT_HIT_MARGIN := 0.15
const HEADLIGHT_HIT_MIN_SIZE := 0.5
## 车门很窄，点击区至少按这个边长算。
const DOOR_HIT_MIN_SIZE := 1.0
const PANTO_DOWN := 0.25
const PANTO_UP := 0.85


## 一节车厢的尺寸和门窗位置，由车型算出。build、动画、站台屏蔽门共用。
class Layout:
	var car_length := CAR_LENGTH
	var door_offsets: Array[float] = []
	var door_panel := 0.0
	var door_slide := 0.0
	var window_offsets: Array[float] = []
	var window_width := 0.0
	var wheel_x: Array[float] = []
	var rubber_tires := false
	var pantograph := true
	## 转向架中心离车厢中心的距离（前后各一个）。
	var bogie_x := CAR_LENGTH * 0.5 - BOGIE_INSET

	func car_center_x(index: int) -> float:
		return -float(index) * (car_length + CAR_GAP)

	func door_x(car_index: int, door_index: int) -> float:
		return car_center_x(car_index) + door_offsets[door_index]


static func layout(vehicle: Dictionary) -> Layout:
	var result := Layout.new()
	var apm := str(vehicle["car_type"]) == "APM"
	result.car_length = APM_CAR_LENGTH if apm else CAR_LENGTH
	result.bogie_x = result.car_length * 0.5 - BOGIE_INSET
	result.rubber_tires = apm
	result.pantograph = not apm
	result.wheel_x = TIRE_X if apm else WHEEL_X
	var count := int(vehicle["doors_per_side"])
	var usable := result.car_length - CAR_END_MARGIN * 2.0
	var spacing := usable / float(count)
	var door_width := minf(DOOR_MAX_WIDTH, spacing * DOOR_SHARE)
	result.door_panel = door_width * 0.5
	result.door_slide = result.door_panel * DOOR_SLIDE_SHARE
	for i: int in count:
		result.door_offsets.append(-usable * 0.5 + spacing * (float(i) + 0.5))
	for i: int in count - 1:
		result.window_offsets.append((result.door_offsets[i] + result.door_offsets[i + 1]) * 0.5)
	result.window_width = spacing - door_width - WINDOW_GAP
	return result


## door_side 为 1 时车门在车厢局部 +Z 一侧（前进方向的右侧），为 -1 时在 -Z 一侧（左侧）。
static func build(parent: Node3D, vehicle: Dictionary, line: Dictionary, car_count := -1, door_side := 1.0) -> Node3D:
	var line_color := Color.html(str(line["color"]))
	var info := layout(vehicle)
	var cars := int(vehicle["game_cars"]) if car_count < 0 else car_count
	var train := Geo.group(parent, "Train")
	for i: int in cars:
		var car := Geo.group(train, "Car%d" % (i + 1), Vector3(info.car_center_x(i), 0.0, 0.0))
		_build_car(car, info, line_color, signf(door_side))
	var car1 := train.get_node("Car1") as Node3D
	_build_head(car1, info, vehicle, line, line_color, signf(door_side))
	if info.pantograph:
		_build_pantograph(car1)
	_build_head_car_parts(car1, info, line_color)
	return train


## 图鉴展台用：只搭车头车。
static func build_single_car(parent: Node3D, vehicle: Dictionary, line: Dictionary) -> Node3D:
	return build(parent, vehicle, line, 1)


## 门板离门中心的距离。amount 为 0 关门，1 全开。
static func door_leaf_x(info: Layout, amount: float) -> float:
	return info.door_panel * 0.5 + info.door_slide * clampf(amount, 0.0, 1.0)


## 直接摆门：所有车厢的门按 amount 打开。场景自己管开关门时用它，不走动画。
static func set_doors_open(train: Node3D, info: Layout, amount: float) -> void:
	var x := door_leaf_x(info, amount)
	for car: Node in train.get_children():
		for door: int in info.door_offsets.size():
			var node := car.get_node_or_null("Door%d" % (door + 1))
			if node != null:
				(node.get_node("Left") as Node3D).position.x = -x
				(node.get_node("Right") as Node3D).position.x = x


## skip 里的动画不建（场景自己实现同名动画时用）。返回建出的 AnimationPlayer，换车时一起删。
static func add_animations(scene_root: Node, train: Node3D, vehicle: Dictionary, skip := PackedStringArray()) -> Array[AnimationPlayer]:
	var info := layout(vehicle)
	var prefix := String(scene_root.get_path_to(train))
	var players: Array[AnimationPlayer] = []
	if train.has_node("Car1/Pantograph") and not skip.has("panto_up"):
		var panto := prefix + "/Car1/Pantograph/Arm:rotation:z"
		players.append(AnimKit.add(scene_root, "panto_up", 3.0, {
			panto: [[0.0, PANTO_DOWN], [0.6, PANTO_UP], [2.4, PANTO_UP], [3.0, PANTO_DOWN]],
		}))
	if not skip.has("doors_open"):
		var doors := {}
		var half := door_leaf_x(info, 0.0)
		var open := door_leaf_x(info, 1.0)
		for car: int in train.get_child_count():
			for door: int in info.door_offsets.size():
				var base := "%s/Car%d/Door%d/" % [prefix, car + 1, door + 1]
				doors[base + "Left:position:x"] = [[0.0, -half], [0.5, -open], [2.5, -open], [3.0, -half]]
				doors[base + "Right:position:x"] = [[0.0, half], [0.5, open], [2.5, open], [3.0, half]]
		players.append(AnimKit.add(scene_root, "doors_open", 3.0, doors))
	if not skip.has("wheels_spin"):
		var wheels := {}
		for wheel: Node in train.get_node("Car1/Wheels").get_children():
			wheels["%s/Car1/Wheels/%s:rotation:z" % [prefix, wheel.name]] = [[0.0, 0.0], [2.0, -TAU * 3.0]]
		players.append(AnimKit.add(scene_root, "wheels_spin", 2.0, wheels))
	if not skip.has("lights_blink"):
		var light := prefix + "/Car1/Head/Headlight:visible"
		players.append(AnimKit.add(scene_root, "lights_blink", 1.6, {
			light: [[0.0, false], [0.2, true], [0.4, false], [0.6, true], [0.8, false], [1.0, true]],
		}))
	if train.has_node("Car1/Head/Driver") and not skip.has("driver_wave"):
		var driver := prefix + "/Car1/Head/Driver:position:y"
		var y := (train.get_node("Car1/Head/Driver") as Node3D).position.y
		var up := y + 0.05
		players.append(AnimKit.add(scene_root, "driver_wave", 1.2, {
			driver: [[0.0, y], [0.15, up], [0.3, y], [0.45, up], [0.6, y], [0.75, up], [0.9, y]],
		}))
	players.append_array(_add_part_animations(scene_root, train, prefix, info, skip))
	return players


## 拆解图部件的第二层动画：空调吹风、车钩伸缩、转向架晃动、腰带闪光、车窗反光、驾驶台屏幕亮。
static func _add_part_animations(scene_root: Node, train: Node3D, prefix: String, info: Layout, skip: PackedStringArray) -> Array[AnimationPlayer]:
	var players: Array[AnimationPlayer] = []
	if train.has_node("Car1/AirCon/Wind") and not skip.has("aircon_blow"):
		var tracks := {}
		var base := AIRCON_SIZE.y + 0.1
		for k: int in WIND_SHEETS:
			var path := "%s/Car1/AirCon/Wind/Sheet%d" % [prefix, k + 1]
			var t0 := 0.3 * float(k)
			tracks[path + ":visible"] = [[0.0, false], [t0, true], [t0 + 1.2, false]]
			tracks[path + ":position:y"] = [[0.0, base], [t0, base], [t0 + 1.2, base + 0.7]]
		players.append(AnimKit.add(scene_root, "aircon_blow", 2.0, tracks))
	if train.has_node("Car1/Coupler") and not skip.has("coupler_push"):
		var rod := prefix + "/Car1/Coupler/Rod:scale:x"
		var knuckle := prefix + "/Car1/Coupler/Knuckle:position:x"
		var long := (COUPLER_LENGTH + COUPLER_PUSH) / COUPLER_LENGTH
		players.append(AnimKit.add(scene_root, "coupler_push", 1.6, {
			rod: [[0.0, 1.0], [0.3, long], [0.6, 1.0], [0.9, long], [1.2, 1.0]],
			knuckle: [[0.0, -COUPLER_LENGTH], [0.3, -COUPLER_LENGTH - COUPLER_PUSH], [0.6, -COUPLER_LENGTH], [0.9, -COUPLER_LENGTH - COUPLER_PUSH], [1.2, -COUPLER_LENGTH]],
		}))
	if train.has_node("Car1/Bogies") and not skip.has("bogie_shake"):
		var tracks := {}
		for bogie: Node in train.get_node("Car1/Bogies").get_children():
			tracks["%s/Car1/Bogies/%s:rotation:x" % [prefix, bogie.name]] = [[0.0, 0.0], [0.15, 0.12], [0.3, -0.12], [0.45, 0.09], [0.6, -0.09], [0.75, 0.05], [0.9, 0.0]]
		players.append(AnimKit.add(scene_root, "bogie_shake", 1.0, tracks))
	if train.has_node("Car1/Stripe/Glow") and not skip.has("belt_flash"):
		players.append(AnimKit.add(scene_root, "belt_flash", 1.6, {
			prefix + "/Car1/Stripe/Glow:visible": [[0.0, true], [0.3, false], [0.5, true], [0.8, false], [1.0, true], [1.6, false]],
		}))
	if train.has_node("Car1/Windows") and not skip.has("window_shine"):
		var tracks := {}
		var from := -info.window_width * 0.35
		for window: Node in train.get_node("Car1/Windows").get_children():
			var path := "%s/Car1/Windows/%s/Glint" % [prefix, window.name]
			tracks[path + ":visible"] = [[0.0, true], [1.2, false]]
			tracks[path + ":position:x"] = [[0.0, from], [0.6, -from], [0.61, from], [1.2, -from]]
		players.append(AnimKit.add(scene_root, "window_shine", 1.2, tracks))
	if train.has_node("Car1/Cab/Light") and not skip.has("cab_light"):
		players.append(AnimKit.add(scene_root, "cab_light", 2.4, {
			prefix + "/Car1/Cab/Light:visible": [[0.0, true], [0.1, false], [0.2, true], [2.4, false]],
		}))
	return players


static func _build_car(car: Node3D, info: Layout, line_color: Color, door_side: float) -> void:
	var length := info.car_length
	var side_z := BODY_WIDTH * 0.5
	Geo.box(car, "Body", Vector3(length, BODY_HEIGHT, BODY_WIDTH), Vector3(0.0, BODY_BOTTOM + BODY_HEIGHT * 0.5, 0.0), Geo.BODY)
	Geo.box(car, "Roof", Vector3(length - 0.1, 0.12, BODY_WIDTH - 0.3), Vector3(0.0, BODY_BOTTOM + BODY_HEIGHT + 0.06, 0.0), Geo.METAL)
	Geo.box(car, "Stripe", Vector3(length + 0.01, STRIPE_HEIGHT, BODY_WIDTH + 0.02), Vector3(0.0, BODY_BOTTOM + 0.45, 0.0), line_color)
	var windows := Geo.group(car, "Windows")
	for i: int in info.window_offsets.size():
		Geo.box(windows, "Window%d" % (i + 1), Vector3(info.window_width, WINDOW_HEIGHT, BODY_WIDTH + 0.02), Vector3(info.window_offsets[i], WINDOW_Y, 0.0), Geo.DARK_GLASS)
	var panel := Vector3(info.door_panel - DOOR_SEAM, DOOR_HEIGHT, 0.02)
	var door_y := BODY_BOTTOM + 0.05 + DOOR_HEIGHT * 0.5
	for i: int in info.door_offsets.size():
		var door := Geo.group(car, "Door%d" % (i + 1), Vector3(info.door_offsets[i], door_y, door_side * (side_z + 0.035)))
		door.set_meta("hit_min_size", DOOR_HIT_MIN_SIZE)
		Geo.box(door, "Opening", Vector3(info.door_panel * 2.0, DOOR_HEIGHT, 0.01), Vector3(0.0, 0.0, -0.02 * door_side), Geo.DARK_GLASS)
		for side: int in 2:
			var sign := -1.0 if side == 0 else 1.0
			var leaf := Geo.box(door, "Left" if side == 0 else "Right", panel, Vector3(sign * info.door_panel * 0.5, 0.0, 0.0), Geo.DOOR)
			Geo.box(leaf, "Stripe", Vector3(panel.x, STRIPE_HEIGHT, 0.01), Vector3(0.0, BODY_BOTTOM + 0.45 - door_y, 0.011 * door_side), line_color)
	var bogies := Geo.group(car, "Bogies")
	for x: float in [-info.bogie_x, info.bogie_x]:
		var bogie := Geo.group(bogies, "Bogie%d" % (1 if x < 0.0 else 2), Vector3(x, BOGIE_Y, 0.0))
		Geo.box(bogie, "Frame", Vector3(1.1, 0.22, BODY_WIDTH - 0.3), Vector3.ZERO, Geo.METAL_DARK)
	var wheels := Geo.group(car, "Wheels")
	var radius := TIRE_RADIUS if info.rubber_tires else WHEEL_RADIUS
	var width := TIRE_WIDTH if info.rubber_tires else WHEEL_WIDTH
	var index := 0
	for x: float in info.wheel_x:
		for z: float in [-1.0, 1.0]:
			var pivot := Geo.group(wheels, "W%d" % index, Vector3(x, radius, z * (side_z - 0.05)))
			Geo.cylinder(pivot, "Tire", radius, width, Vector3.ZERO, Geo.INK if info.rubber_tires else Geo.METAL_DARK, Vector3(90.0, 0.0, 0.0), WHEEL_SEGMENTS)
			Geo.box(pivot, "Spoke", Vector3(radius * 1.7, 0.07, width + 0.02), Vector3.ZERO, Geo.METAL)
			index += 1


static func _build_head(car1: Node3D, info: Layout, vehicle: Dictionary, line: Dictionary, line_color: Color, door_side: float) -> void:
	var style := str(vehicle["head_style"])
	var line_head := str(vehicle["head_color"]) == "line"
	var head := Geo.group(car1, "Head", Vector3(info.car_length * 0.5, BODY_BOTTOM - 0.1, 0.0))
	head.scale = Vector3.ONE * HEAD_SCALE
	var profile := _profile(style)
	_mesh(head, "Nose", _extrude(style, profile), line_color if line_head else Geo.BODY)
	if not line_head:
		_mesh(head, "Face", _front_strip(style, profile, 0.18, 0.54, 1.0, 0.012), line_color)
		_mesh(head, "Belt", _side_band(style, profile, BELT_Y.x, BELT_Y.y, 0.012), line_color)
	var glass_low := 0.4 if style == "apm" else 0.62
	_mesh(head, "Cab", _front_strip(style, profile, glass_low, 1.12, 0.82, 0.02), Geo.DARK_GLASS)
	var lamp := _front_point(profile, LAMP_Y)
	var lights := Geo.group(head, "Headlight", Vector3(lamp.x + 0.03, LAMP_Y, 0.0))
	lights.set_meta("hit_margin", HEADLIGHT_HIT_MARGIN)
	lights.set_meta("hit_min_size", HEADLIGHT_HIT_MIN_SIZE)
	lights.rotation.z = lamp.z
	var lamp_z := _half_width(style, lamp.x, LAMP_Y) - 0.11
	for z: float in [-lamp_z, lamp_z]:
		Geo.box(lights, "Lamp%d" % (1 if z < 0.0 else 2), Vector3(0.04, 0.14, 0.13), Vector3(0.0, 0.0, z), Geo.HEADLIGHT, true)
	var plate := Geo.group(head, "Number", Vector3(lamp.x + 0.07, LAMP_Y, 0.0))
	plate.rotation.z = lamp.z
	if line["number"] != null:
		var ink := Geo.ink_on(line_color)
		var label := Geo.label(plate, "Digits", str(int(line["number"])), Vector3.ZERO, ink, 80)
		label.rotation_degrees.y = 90.0
	_build_cab_side(head, style, bool(vehicle["driverless"]), door_side)


## 车头两侧的司机室侧窗。有司机的车，开门一侧的窗里露出司机的头；无人驾驶车只有空窗。
static func _build_cab_side(head: Node3D, style: String, driverless: bool, door_side: float) -> void:
	const X := 0.17
	const Y := 0.86
	var z := _half_width(style, X, Y)
	for side: int in 2:
		var sign := -1.0 if side == 0 else 1.0
		Geo.box(head, "SideWindow%d" % (side + 1), Vector3(0.22, 0.32, 0.02), Vector3(X, Y, sign * (z + 0.01)), Geo.DARK_GLASS)
	if driverless:
		return
	var driver := Geo.group(head, "Driver", Vector3(X, Y, door_side * (z - 0.01)))
	driver.set_meta("hit_margin", DRIVER_HIT_MARGIN)
	driver.set_meta("hit_min_size", DRIVER_HIT_MIN_SIZE)
	Geo.sphere(driver, "Face", 0.075, Vector3(0.0, -0.04, 0.0), Geo.SKIN, false, 8, 4)
	Geo.box(driver, "Cap", Vector3(0.17, 0.05, 0.12), Vector3(0.0, 0.05, -door_side * 0.01), Geo.PANTS)


## 车头侧面轮廓（头部局部坐标，x 向前，y 向上），从后下角起逆时针走到后上角。
static func _profile(style: String) -> PackedVector2Array:
	match style:
		"round":
			return PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.64, 0.08), Vector2(0.73, 0.28), Vector2(0.76, 0.52), Vector2(0.72, 0.78), Vector2(0.6, 1.02), Vector2(0.42, 1.2), Vector2(0.2, 1.29), Vector2(0.0, 1.3)])
		"wedge":
			return PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.98, 0.0), Vector2(1.05, 0.16), Vector2(1.0, 0.36), Vector2(0.3, 1.24), Vector2(0.15, 1.3), Vector2(0.0, 1.3)])
		"trapezoid":
			return PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.56, 0.0), Vector2(0.62, 0.1), Vector2(0.6, 0.55), Vector2(0.42, 1.24), Vector2(0.34, 1.3), Vector2(0.0, 1.3)])
		"apm":
			return PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.52, 0.0), Vector2(0.62, 0.14), Vector2(0.64, 0.38), Vector2(0.54, 0.86), Vector2(0.36, 1.18), Vector2(0.16, 1.3), Vector2(0.0, 1.3)])
		_:
			return PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.42, 0.0), Vector2(0.46, 0.06), Vector2(0.46, 1.12), Vector2(0.36, 1.3), Vector2(0.0, 1.3)])


## 车头在 (x, y) 处的半宽。不同造型从上往下看、从前往后看收得不一样。
static func _half_width(style: String, x: float, y: float) -> float:
	var t := clampf(x / 0.8, 0.0, 1.0)
	var h := y / HEAD_HEIGHT
	match style:
		"round":
			return HEAD_HALF_WIDTH * (1.0 - 0.45 * t * t)
		"wedge":
			return HEAD_HALF_WIDTH * (1.0 - 0.32 * t)
		"trapezoid":
			return HEAD_HALF_WIDTH * (1.0 - 0.08 * t - 0.55 * h * t)
		"apm":
			return HEAD_HALF_WIDTH * (1.0 - 0.3 * t * t)
		_:
			return HEAD_HALF_WIDTH * (1.0 - 0.05 * t)


## 轮廓前沿在高度 y 处的点和倾角：返回 (x, y, 绕 z 轴的倾角)。
static func _front_point(profile: PackedVector2Array, y: float) -> Vector3:
	for i: int in range(1, profile.size() - 2):
		var p := profile[i]
		var q := profile[i + 1]
		if q.y > p.y and y >= p.y and y <= q.y:
			var point := p.lerp(q, (y - p.y) / (q.y - p.y))
			var d := q - p
			return Vector3(point.x, point.y, -atan2(d.x, d.y))
	return Vector3(profile[1].x, y, 0.0)


## 沿轮廓拉伸出车头实体。两侧面从轮廓中心扇形封口，背面藏在车厢里不封。
static func _extrude(style: String, profile: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i: int in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		_quad(st, a, b, _half_width(style, a.x, a.y), _half_width(style, b.x, b.y), Vector2.ZERO)
	var center := Vector2(0.0, HEAD_HEIGHT * 0.5)
	var wc := _half_width(style, center.x, center.y)
	for i: int in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var wa := _half_width(style, a.x, a.y)
		var wb := _half_width(style, b.x, b.y)
		_tri(st, Vector3(center.x, center.y, wc), Vector3(b.x, b.y, wb), Vector3(a.x, a.y, wa))
		_tri(st, Vector3(center.x, center.y, -wc), Vector3(a.x, a.y, -wa), Vector3(b.x, b.y, -wb))
	st.generate_normals()
	return st.commit()


## 贴在车头前沿 y0..y1 段上的一条薄片，用来做车窗和线路色面罩。
static func _front_strip(style: String, profile: PackedVector2Array, y0: float, y1: float, width_ratio: float, offset: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i: int in range(1, profile.size() - 2):
		var p := profile[i]
		var q := profile[i + 1]
		if q.y <= p.y or q.y < y0 or p.y > y1:
			continue
		var a := p if p.y >= y0 else p.lerp(q, (y0 - p.y) / (q.y - p.y))
		var b := q if q.y <= y1 else p.lerp(q, (y1 - p.y) / (q.y - p.y))
		var d := (b - a).normalized()
		var normal := Vector2(d.y, -d.x) * offset
		_quad(st, a, b, _half_width(style, a.x, a.y) * width_ratio, _half_width(style, b.x, b.y) * width_ratio, normal)
	st.generate_normals()
	return st.commit()


## 车头两侧 y0..y1 的一条腰带，从车头根部贴到前沿。
static func _side_band(style: String, profile: PackedVector2Array, y0: float, y1: float, offset: float) -> ArrayMesh:
	const STEPS := 4
	var front0 := _front_point(profile, y0).x
	var front1 := _front_point(profile, y1).x
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for k: int in STEPS:
		var t0 := float(k) / STEPS
		var t1 := float(k + 1) / STEPS
		var a := Vector2(front0 * t0, y0)
		var b := Vector2(front0 * t1, y0)
		var c := Vector2(front1 * t1, y1)
		var d := Vector2(front1 * t0, y1)
		for sign: float in [1.0, -1.0]:
			var va := Vector3(a.x, a.y, sign * (_half_width(style, a.x, a.y) + offset))
			var vb := Vector3(b.x, b.y, sign * (_half_width(style, b.x, b.y) + offset))
			var vc := Vector3(c.x, c.y, sign * (_half_width(style, c.x, c.y) + offset))
			var vd := Vector3(d.x, d.y, sign * (_half_width(style, d.x, d.y) + offset))
			if sign > 0.0:
				_tri(st, va, vc, vb)
				_tri(st, va, vd, vc)
			else:
				_tri(st, va, vb, vc)
				_tri(st, va, vc, vd)
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector2, b: Vector2, wa: float, wb: float, shift: Vector2) -> void:
	var a0 := Vector3(a.x + shift.x, a.y + shift.y, -wa)
	var a1 := Vector3(a.x + shift.x, a.y + shift.y, wa)
	var b0 := Vector3(b.x + shift.x, b.y + shift.y, -wb)
	var b1 := Vector3(b.x + shift.x, b.y + shift.y, wb)
	_tri(st, a0, a1, b0)
	_tri(st, a1, b1, b0)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _mesh(parent: Node3D, node_name: String, mesh: ArrayMesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = Geo.material(color)
	parent.add_child(node)
	return node


## 车头车专有的小部件：藏在车头壳里的驾驶台、车顶空调（带吹风片）、车尾车钩、腰带高光、车窗反光条。效果网格默认隐藏，由动画打开。
static func _build_head_car_parts(car1: Node3D, info: Layout, line_color: Color) -> void:
	var cab := Geo.group(car1, "Cab", Vector3(info.car_length * 0.5, 0.0, 0.0) + CAB_POS)
	Geo.box(cab, "Floor", Vector3(0.6, 0.04, 0.8), Vector3(0.0, 0.02, 0.0), Geo.METAL)
	Geo.box(cab, "Desk", Vector3(0.22, 0.34, 0.8), Vector3(0.19, 0.21, 0.0), Geo.METAL_DARK)
	Geo.box(cab, "Screen", Vector3(0.03, 0.16, 0.4), Vector3(0.1, 0.46, 0.0), Geo.DARK_GLASS)
	var light := Geo.box(cab, "Light", Vector3(0.24, 0.36, 0.82), Vector3(0.19, 0.21, 0.0), CAB_SCREEN, true)
	light.visible = false
	Geo.box(cab, "Seat", Vector3(0.24, 0.2, 0.32), Vector3(-0.12, 0.14, 0.0), Geo.SHIRT)
	Geo.box(cab, "Back", Vector3(0.05, 0.34, 0.32), Vector3(-0.24, 0.39, 0.0), Geo.SHIRT)
	var aircon := Geo.group(car1, "AirCon", Vector3(AIRCON_X, ROOF_Y, 0.0))
	Geo.box(aircon, "Unit", AIRCON_SIZE, Vector3(0.0, AIRCON_SIZE.y * 0.5, 0.0), Geo.DOOR)
	Geo.box(aircon, "Grille", Vector3(AIRCON_SIZE.x * 0.6, 0.02, AIRCON_SIZE.z * 0.6), Vector3(0.0, AIRCON_SIZE.y + 0.01, 0.0), Geo.METAL_DARK)
	var wind := Geo.group(aircon, "Wind")
	for k: int in WIND_SHEETS:
		var sheet := Geo.box(wind, "Sheet%d" % (k + 1), Vector3(0.7, 0.03, 0.7), Vector3(0.0, AIRCON_SIZE.y + 0.1, 0.0), WIND)
		sheet.visible = false
	var coupler := Geo.group(car1, "Coupler", Vector3(-info.car_length * 0.5, COUPLER_Y, 0.0))
	var rod := Geo.group(coupler, "Rod")
	Geo.box(rod, "Bar", Vector3(COUPLER_LENGTH, 0.12, 0.12), Vector3(-COUPLER_LENGTH * 0.5, 0.0, 0.0), Geo.METAL_DARK)
	var knuckle := Geo.group(coupler, "Knuckle", Vector3(-COUPLER_LENGTH, 0.0, 0.0))
	Geo.box(knuckle, "Block", Vector3(0.16, 0.3, 0.4), Vector3(-0.08, 0.0, 0.0), Geo.METAL)
	var stripe := car1.get_node("Stripe") as Node3D
	stripe.set_meta("hit_margin", BELT_HIT_MARGIN)
	car1.get_node("Windows").set_meta("hit_margin", WINDOW_HIT_MARGIN)
	var glow := Geo.box(stripe, "Glow", Vector3(info.car_length + 0.03, STRIPE_HEIGHT + 0.02, BODY_WIDTH + 0.04), Vector3.ZERO, line_color.lightened(0.45), true)
	glow.visible = false
	for window: Node in car1.get_node("Windows").get_children():
		var glint := Geo.box(window, "Glint", Vector3(0.07, WINDOW_HEIGHT * 0.8, BODY_WIDTH + 0.04), Vector3(-info.window_width * 0.35, 0.0, 0.0), GLINT, true)
		glint.rotation.z = 0.35
		glint.visible = false


static func _build_pantograph(car1: Node3D) -> void:
	var panto := Geo.group(car1, "Pantograph", Vector3(0.4, ROOF_Y, 0.0))
	Geo.box(panto, "Base", Vector3(0.7, 0.08, 0.7), Vector3(0.0, 0.04, 0.0), Geo.METAL_DARK)
	var arm := Geo.group(panto, "Arm", Vector3(-0.3, 0.08, 0.0))
	arm.rotation.z = PANTO_DOWN
	Geo.box(arm, "Rod", Vector3(0.9, 0.05, 0.05), Vector3(0.45, 0.0, 0.0), Geo.METAL_DARK)
	Geo.box(arm, "Bow", Vector3(0.08, 0.05, 1.0), Vector3(0.9, 0.0, 0.0), Geo.METAL_DARK)
