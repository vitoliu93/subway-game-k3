class_name HubIcons
extends RefCounted
## 首页入口和占位场景用的小模型。按 scenes.json 的 hub_icon 选搭法，底面在 y = 0，占地约 3.2 × 2.4。

const MUD := Color("#8A6A45")
const WATER := Color("#7CC6F2")
const KINDS: PackedStringArray = ["platform", "train", "museum", "drive", "count", "match", "puzzle", "linemap", "sandbox", "wash"]


static func has_kind(kind: String) -> bool:
	return KINDS.has(kind)


static func build(parent: Node3D, kind: String) -> Node3D:
	var icon := Geo.group(parent, "Icon")
	match kind:
		"platform":
			_platform(icon)
		"train":
			_train(icon)
		"museum":
			_museum(icon)
		"drive":
			_drive(icon)
		"count":
			_count(icon)
		"match":
			_match(icon)
		"puzzle":
			_puzzle(icon)
		"linemap":
			_linemap(icon)
		"sandbox":
			_sandbox(icon)
		"wash":
			_wash(icon)
		_:
			_blocks(icon)
	return icon


static func _platform(icon: Node3D) -> void:
	for z: float in [-0.95, -0.55]:
		Geo.box(icon, "Rail%d" % (1 if z < -0.7 else 2), Vector3(3.2, 0.08, 0.08), Vector3(0.0, 0.04, z), Geo.RAIL)
	Geo.box(icon, "Floor", Vector3(3.2, 0.5, 1.5), Vector3(0.0, 0.25, 0.45), Geo.PLATFORM)
	Geo.box(icon, "SafetyLine", Vector3(3.2, 0.02, 0.14), Vector3(0.0, 0.51, 0.0), Geo.SAFETY)
	var doors := Geo.group(icon, "ScreenDoors", Vector3(0.0, 0.5, -0.25))
	for i: int in 3:
		var x := -1.2 + 1.2 * i
		Geo.box(doors, "Post%d" % i, Vector3(0.12, 1.4, 0.12), Vector3(x, 0.7, 0.0), Geo.METAL)
	for i: int in 2:
		Geo.box(doors, "Glass%d" % i, Vector3(1.04, 1.25, 0.04), Vector3(-0.6 + 1.2 * i, 0.63, 0.0), Geo.GLASS)
	Geo.box(doors, "Header", Vector3(2.6, 0.22, 0.16), Vector3(0.0, 1.5, 0.0), Geo.METAL_DARK)
	var person := Geo.group(icon, "Passenger", Vector3(0.9, 0.5, 0.65))
	Geo.box(person, "Legs", Vector3(0.3, 0.4, 0.2), Vector3(0.0, 0.2, 0.0), Geo.PANTS)
	Geo.capsule(person, "Body", 0.22, 0.65, Vector3(0.0, 0.68, 0.0), Geo.SHIRT)
	Geo.sphere(person, "Face", 0.2, Vector3(0.0, 1.2, 0.0), Geo.SKIN)


static func _train(icon: Node3D) -> void:
	var car := Geo.group(icon, "Car")
	car.rotation_degrees.y = -25.0
	Geo.box(car, "Body", Vector3(3.0, 1.1, 1.2), Vector3(0.0, 0.95, 0.0), Geo.BODY)
	Geo.box(car, "Band", Vector3(3.02, 0.18, 1.22), Vector3(0.0, 0.7, 0.0), Geo.SHIRT)
	Geo.box(car, "Windshield", Vector3(0.04, 0.5, 0.9), Vector3(1.51, 1.15, 0.0), Geo.DARK_GLASS)
	for z: float in [-0.4, 0.4]:
		Geo.sphere(car, "Headlight", 0.09, Vector3(1.5, 0.62, z), Geo.HEADLIGHT, true)
	for i: int in 3:
		Geo.box(car, "Window%d" % i, Vector3(0.5, 0.36, 0.04), Vector3(-1.0 + 0.85 * i, 1.15, 0.61), Geo.DARK_GLASS)
	for x: float in [-1.0, -0.6, 0.6, 1.0]:
		Geo.cylinder(car, "Wheel", 0.22, 0.12, Vector3(x, 0.22, 0.52), Geo.INK, Vector3(90.0, 0.0, 0.0))
	var panto := Geo.group(car, "Pantograph", Vector3(0.0, 1.5, 0.0))
	for side: int in 2:
		var arm := Geo.box(panto, "Arm%d" % side, Vector3(0.6, 0.06, 0.06), Vector3(-0.2 + 0.4 * side, 0.2, 0.0), Geo.METAL_DARK)
		arm.rotation_degrees.z = 40.0 if side == 0 else -40.0
	Geo.box(panto, "Shoe", Vector3(0.12, 0.06, 0.9), Vector3(0.0, 0.42, 0.0), Geo.METAL_DARK)


## 图鉴：展台上并排三辆小车，腰带取 V1 前三条线路的颜色。
static func _museum(icon: Node3D) -> void:
	Geo.box(icon, "Stand", Vector3(3.4, 0.3, 2.0), Vector3(0.0, 0.15, 0.0), Geo.WHITE)
	var lines := ContentDB.lines_in_release("v1")
	for i: int in 3:
		var band := Color.html(str(lines[i]["color"])) if i < lines.size() else Geo.SHIRT
		var car := Geo.group(icon, "Car%d" % (i + 1), Vector3(-1.1 + 1.1 * i, 0.3, -0.25 + 0.25 * absf(i - 1.0)))
		Geo.box(car, "Body", Vector3(0.9, 1.0, 1.6), Vector3(0.0, 0.65, 0.0), Geo.BODY)
		Geo.box(car, "Band", Vector3(0.92, 0.18, 1.62), Vector3(0.0, 0.45, 0.0), band)
		Geo.box(car, "Windshield", Vector3(0.7, 0.42, 0.04), Vector3(0.0, 0.88, 0.81), Geo.DARK_GLASS)
		for x: float in [-0.25, 0.25]:
			Geo.sphere(car, "Headlight", 0.07, Vector3(x, 0.32, 0.8), Geo.HEADLIGHT, true)


static func _drive(icon: Node3D) -> void:
	Geo.box(icon, "Console", Vector3(3.0, 0.8, 1.6), Vector3(0.0, 0.4, 0.0), Geo.METAL)
	Geo.box(icon, "Screen", Vector3(2.4, 0.9, 0.12), Vector3(0.0, 1.25, -0.7), Geo.DARK_GLASS)
	Geo.cylinder(icon, "Dial", 0.32, 0.04, Vector3(-0.6, 1.25, -0.62), Geo.WHITE, Vector3(90.0, 0.0, 0.0))
	Geo.box(icon, "Needle", Vector3(0.04, 0.26, 0.02), Vector3(-0.55, 1.3, -0.59), Geo.LAMP_RED)
	Geo.sphere(icon, "Go", 0.16, Vector3(0.55, 1.25, -0.6), Geo.LAMP_GREEN, true)
	Geo.box(icon, "Slot", Vector3(0.2, 0.04, 0.9), Vector3(0.6, 0.81, 0.25), Geo.INK)
	var lever := Geo.group(icon, "Lever", Vector3(0.6, 0.8, 0.25))
	lever.rotation_degrees.x = -20.0
	Geo.cylinder(lever, "Stick", 0.07, 0.8, Vector3(0.0, 0.4, 0.0), Geo.METAL_DARK)
	Geo.sphere(lever, "Knob", 0.26, Vector3(0.0, 0.85, 0.0), Geo.LAMP_RED)
	Geo.sphere(icon, "Horn", 0.18, Vector3(-0.7, 0.82, 0.35), Geo.SAFETY)


## 数一数：两个小人站在一块写着数字的大积木旁边。
static func _count(icon: Node3D) -> void:
	Geo.box(icon, "Block", Vector3(1.3, 1.3, 1.3), Vector3(0.75, 0.65, -0.1), Geo.SAFETY)
	Geo.label(icon, "Number", "3", Vector3(0.75, 0.7, 0.56), Geo.INK, 260)
	var shirts: Array[Color] = [Geo.SHIRT, Geo.LAMP_RED]
	for i: int in 2:
		var person := Geo.group(icon, "Person%d" % (i + 1), Vector3(-1.2 + 0.75 * i, 0.0, 0.3 - 0.35 * i))
		Geo.box(person, "Legs", Vector3(0.3, 0.4, 0.2), Vector3(0.0, 0.2, 0.0), Geo.PANTS)
		Geo.capsule(person, "Body", 0.22, 0.65, Vector3(0.0, 0.68, 0.0), shirts[i])
		Geo.sphere(person, "Face", 0.2, Vector3(0.0, 1.2, 0.0), Geo.SKIN)


## 配对：一块线路牌（V1 第一条线路的颜色和号码）旁边停着一个小车头，车头腰带同色。
static func _match(icon: Node3D) -> void:
	var lines := ContentDB.lines_in_release("v1")
	var line: Dictionary = lines[0] if not lines.is_empty() else {"color": Geo.SHIRT.to_html(), "number": 1}
	var color := Color.html(str(line["color"]))
	Geo.box(icon, "Pole", Vector3(0.12, 0.5, 0.12), Vector3(-0.9, 0.25, 0.3), Geo.METAL_DARK)
	var sign := Geo.group(icon, "Sign", Vector3(-0.9, 1.05, 0.3))
	sign.rotation_degrees.x = -50.0
	Geo.cylinder(sign, "Rim", 0.7, 0.1, Vector3(0.0, 0.0, -0.02), Geo.WHITE, Vector3(90.0, 0.0, 0.0), 32)
	Geo.cylinder(sign, "Disc", 0.6, 0.1, Vector3(0.0, 0.0, 0.01), color, Vector3(90.0, 0.0, 0.0), 32)
	Geo.label(sign, "Number", str(int(line["number"])), Vector3(0.0, 0.0, 0.08), Geo.ink_on(color), 180)
	var car := Geo.group(icon, "Head", Vector3(0.7, 0.0, 0.1))
	car.rotation_degrees.y = 215.0
	Geo.box(car, "Body", Vector3(1.8, 1.1, 1.1), Vector3(0.0, 0.75, 0.0), Geo.BODY)
	Geo.box(car, "Band", Vector3(1.82, 0.18, 1.12), Vector3(0.0, 0.5, 0.0), color)
	Geo.box(car, "Windshield", Vector3(0.04, 0.45, 0.85), Vector3(0.91, 0.95, 0.0), Geo.DARK_GLASS)
	for z: float in [-0.35, 0.35]:
		Geo.sphere(car, "Headlight%d" % (1 if z < 0.0 else 2), 0.09, Vector3(0.9, 0.45, z), Geo.HEADLIGHT, true)
	for x: float in [-0.5, 0.5]:
		Geo.cylinder(car, "Wheel%d" % (1 if x < 0.0 else 2), 0.2, 0.1, Vector3(x, 0.2, 0.5), Geo.INK, Vector3(90.0, 0.0, 0.0))


## 拼轨：一段弯轨弯成半圈，弯口开出一个小车头（腰带取 V1 第一条线路的颜色），旁边还有一块没拼上的直轨。
static func _puzzle(icon: Node3D) -> void:
	const SEGMENTS := 7
	const RADIUS := 1.0
	var arc := Geo.group(icon, "Arc", Vector3(-0.3, 0.0, 0.1))
	for i: int in SEGMENTS:
		var a := PI * (float(i) + 0.5) / SEGMENTS
		var piece := Geo.group(arc, "Piece%d" % i, Vector3(cos(a) * RADIUS, 0.0, -sin(a) * RADIUS))
		piece.rotation.y = a
		Geo.box(piece, "Bed", Vector3(0.62, 0.16, 0.5), Vector3(0.0, 0.08, 0.0), Geo.SLEEPER)
		for z: float in [-0.18, 0.18]:
			Geo.box(piece, "Rail%d" % (1 if z < 0.0 else 2), Vector3(0.08, 0.08, 0.5), Vector3(z, 0.2, 0.0), Geo.RAIL)
	var loose := Geo.group(icon, "Loose", Vector3(1.25, 0.0, 0.75))
	loose.rotation_degrees.y = 20.0
	Geo.box(loose, "Bed", Vector3(0.62, 0.16, 1.1), Vector3(0.0, 0.08, 0.0), Geo.SAFETY)
	for x: float in [-0.18, 0.18]:
		Geo.box(loose, "Rail%d" % (1 if x < 0.0 else 2), Vector3(0.08, 0.08, 1.1), Vector3(x, 0.2, 0.0), Geo.RAIL)
	var car := Geo.group(icon, "Car", Vector3(-1.3, 0.24, 0.55))
	car.rotation_degrees.y = -90.0
	var lines := ContentDB.lines_in_release("v1")
	var band := Color.html(str(lines[0]["color"])) if not lines.is_empty() else Geo.SHIRT
	Geo.box(car, "Body", Vector3(1.3, 0.8, 0.8), Vector3(0.0, 0.45, 0.0), Geo.BODY)
	Geo.box(car, "Band", Vector3(1.32, 0.14, 0.82), Vector3(0.0, 0.3, 0.0), band)
	Geo.box(car, "Windshield", Vector3(0.04, 0.32, 0.6), Vector3(0.66, 0.6, 0.0), Geo.DARK_GLASS)
	for z: float in [-0.25, 0.25]:
		Geo.sphere(car, "Headlight%d" % (1 if z < 0.0 else 2), 0.07, Vector3(0.65, 0.25, z), Geo.HEADLIGHT, true)


## 线路图：白底板上一横一竖两条线（V1 前两条线路的颜色），交叉处是白色换乘圆环，各线两头有站点。
static func _linemap(icon: Node3D) -> void:
	Geo.box(icon, "Board", Vector3(3.4, 0.2, 2.6), Vector3(0.0, 0.1, 0.0), Geo.WHITE)
	var lines := ContentDB.lines_in_release("v1")
	var colors: Array[Color] = [Geo.LAMP_RED, Geo.LAMP_GREEN]
	for i: int in mini(2, lines.size()):
		colors[i] = Color.html(str(lines[i]["color"]))
	Geo.box(icon, "LineA", Vector3(2.8, 0.1, 0.24), Vector3(0.0, 0.25, 0.2), colors[0])
	Geo.box(icon, "LineB", Vector3(0.24, 0.1, 2.0), Vector3(0.4, 0.26, 0.0), colors[1])
	for x: float in [-1.3, 1.3]:
		Geo.cylinder(icon, "StopA%d" % (1 if x < 0.0 else 2), 0.2, 0.14, Vector3(x, 0.3, 0.2), Geo.WHITE)
	for z: float in [-0.9, 0.9]:
		Geo.cylinder(icon, "StopB%d" % (1 if z < 0.0 else 2), 0.2, 0.14, Vector3(0.4, 0.3, z), Geo.WHITE)
	Geo.cylinder(icon, "TransferRim", 0.34, 0.16, Vector3(0.4, 0.31, 0.2), Geo.INK, Vector3.ZERO, 24)
	Geo.cylinder(icon, "Transfer", 0.24, 0.18, Vector3(0.4, 0.32, 0.2), Geo.WHITE, Vector3.ZERO, 24)
	var pin := Geo.group(icon, "Pin", Vector3(-1.3, 0.3, 0.2))
	Geo.capsule(pin, "Body", 0.18, 0.55, Vector3(0.0, 0.45, 0.0), Geo.SHIRT)
	Geo.sphere(pin, "Face", 0.17, Vector3(0.0, 0.88, 0.0), Geo.SKIN)


## 沙盒：一组 Y 形道岔（岔尖在中间，往右分成直路和弯路），岔尖旁一根红头拨杆，左边路上开来一个小车头。
static func _sandbox(icon: Node3D) -> void:
	const SEGMENTS := 5
	const RADIUS := 1.6
	var stem := Geo.group(icon, "Stem", Vector3(-1.6, 0.0, 0.5))
	_rail_piece(stem, Vector3(1.6, 0.0, 0.0), 1.6, 0.0, Geo.SLEEPER)
	var straight := Geo.group(icon, "Straight", Vector3(0.0, 0.0, 0.5))
	_rail_piece(straight, Vector3(1.6, 0.0, 0.0), 1.6, 0.0, Geo.SLEEPER)
	var branch := Geo.group(icon, "Branch", Vector3(0.0, 0.0, 0.5))
	for i: int in SEGMENTS:
		var a := 0.5 * PI * (float(i) + 0.5) / SEGMENTS
		var piece := Geo.group(branch, "Piece%d" % i, Vector3(sin(a) * RADIUS, 0.0, -(1.0 - cos(a)) * RADIUS))
		_rail_piece(piece, Vector3.ZERO, 0.56, a, Geo.SAFETY)
	Geo.box(icon, "LeverBase", Vector3(0.35, 0.2, 0.35), Vector3(-0.6, 0.1, 1.1), Geo.METAL_DARK)
	var lever := Geo.group(icon, "Lever", Vector3(-0.6, 0.2, 1.1))
	lever.rotation_degrees.x = -30.0
	Geo.cylinder(lever, "Stick", 0.06, 0.8, Vector3(0.0, 0.4, 0.0), Geo.METAL)
	Geo.sphere(lever, "Knob", 0.18, Vector3(0.0, 0.82, 0.0), Geo.LAMP_RED)
	var lines := ContentDB.lines_in_release("v1")
	var band := Color.html(str(lines[0]["color"])) if not lines.is_empty() else Geo.SHIRT
	var car := Geo.group(icon, "Car", Vector3(-1.0, 0.24, 0.5))
	Geo.box(car, "Body", Vector3(1.2, 0.75, 0.75), Vector3(0.0, 0.42, 0.0), Geo.BODY)
	Geo.box(car, "Band", Vector3(1.22, 0.14, 0.77), Vector3(0.0, 0.28, 0.0), band)
	Geo.box(car, "Windshield", Vector3(0.04, 0.3, 0.56), Vector3(0.61, 0.56, 0.0), Geo.DARK_GLASS)
	for z: float in [-0.24, 0.24]:
		Geo.sphere(car, "Headlight%d" % (1 if z < 0.0 else 2), 0.07, Vector3(0.6, 0.24, z), Geo.HEADLIGHT, true)


## 洗车：一个小车头，车身上几块泥点，上方喷头往下落水珠，旁边一块黄海绵。
static func _wash(icon: Node3D) -> void:
	var lines := ContentDB.lines_in_release("v1")
	var band := Color.html(str(lines[0]["color"])) if not lines.is_empty() else Geo.SHIRT
	var car := Geo.group(icon, "Car", Vector3(-0.2, 0.0, 0.2))
	Geo.box(car, "Body", Vector3(2.2, 0.9, 0.9), Vector3(0.0, 0.55, 0.0), Geo.BODY)
	Geo.box(car, "Band", Vector3(2.22, 0.16, 0.92), Vector3(0.0, 0.38, 0.0), band)
	Geo.box(car, "Windshield", Vector3(0.04, 0.34, 0.66), Vector3(1.11, 0.72, 0.0), Geo.DARK_GLASS)
	for i: int in 3:
		Geo.cylinder(car, "Mud%d" % (i + 1), 0.13, 0.02, Vector3(-0.6 + 0.55 * i, 0.55 + 0.12 * (i % 2), 0.46), MUD, Vector3(90.0, 0.0, 0.0))
	var spray := Geo.group(icon, "Spray", Vector3(-0.2, 1.9, 0.2))
	Geo.box(spray, "Pipe", Vector3(2.4, 0.12, 0.12), Vector3.ZERO, Geo.METAL)
	for i: int in 4:
		Geo.sphere(spray, "Drop%d" % (i + 1), 0.09, Vector3(-0.9 + 0.6 * i, -0.3 - 0.15 * (i % 2), 0.0), WATER)
	Geo.box(icon, "Sponge", Vector3(0.6, 0.35, 0.45), Vector3(1.4, 0.18, 0.8), Geo.SAFETY)


## 一小段轨道：路基加两根钢轨，长 length，沿局部 +X，绕 Y 转 yaw（弧度，+X 转向 -Z）。中心在 parent 原点加 offset 的一半。
static func _rail_piece(parent: Node3D, offset: Vector3, length: float, yaw: float, bed: Color) -> void:
	var holder := Geo.group(parent, "Rail", offset * 0.5)
	holder.rotation.y = yaw
	Geo.box(holder, "Bed", Vector3(length, 0.16, 0.6), Vector3(0.0, 0.08, 0.0), bed)
	for z: float in [-0.18, 0.18]:
		Geo.box(holder, "Rail%d" % (1 if z < 0.0 else 2), Vector3(length, 0.08, 0.08), Vector3(0.0, 0.2, z), Geo.RAIL)


static func _blocks(icon: Node3D) -> void:
	Geo.box(icon, "Block1", Vector3(1.2, 1.2, 1.2), Vector3(-0.5, 0.6, 0.0), Geo.DOOR)
	Geo.box(icon, "Block2", Vector3(0.9, 0.9, 0.9), Vector3(0.7, 0.45, 0.2), Geo.SHIRT)
	Geo.box(icon, "Block3", Vector3(0.7, 0.7, 0.7), Vector3(-0.4, 1.55, 0.0), Geo.SAFETY)
