class_name BlockBuilder
extends RefCounted
## 搭轨道块和空槽轮廓。节点原点在块未旋转时格子外接框的中心，绕 Y 转 -90° × rot 就是摆放后的样子。
## 块：彩色底板 + 深色路基 + 钢轨和轨枕（TrackPath，开放）+ 藏起来的发光带（闭合时闪）。
## 一格的弯道半径只有半格，标准大小的车放上去太挤。轨道节点整体缩小 TRACK_SCALE：钢轨和跟着它跑的车一起变小，
## 跟随器的进度、车距都按轨道自己的（未缩放）单位算。
## 空槽：浅色底板 + 浅色凹槽，不接输入。
## 道岔另有亮路带（当前走的那条 route 中间一条亮黄带）和一根小拨杆（扳到弯路时倒向岔出的一边）。

const PLATE_MARGIN := 0.5
const PLATE_HEIGHT := 0.4
const TRACK_SCALE := 0.6
const BED_WIDTH := 1.8
const BED_HEIGHT := 0.12
const GROOVE_WIDTH := 2.2
const GLOW_WIDTH := 2.4
const SLOT_PLATE := Color(1.0, 1.0, 1.0, 0.3)
const SLOT_GROOVE := Color("#B9B2A6")
const BED := Color("#5A4E46")
const LANE_WIDTH := 0.45
const LEVER_OFFSET := 0.3
const LEVER_TILT := 35.0
const GARAGE_WALL := Color("#5F6B78")

## 钢轨顶面所在的高度（块的局部坐标），列车跑在这里。
const TRACK_Y := PLATE_HEIGHT + BED_HEIGHT


static func build_block(parent: Node3D, node_name: String, piece: Dictionary, tile: float) -> Node3D:
	var holder := Geo.group(parent, node_name)
	_plate(holder, piece, tile, Color.html(str(piece["color"])), PLATE_HEIGHT)
	for r: int in (piece["routes"] as Array).size():
		var pts := _local_points(piece, r, tile)
		_band(holder, "Bed%d" % r, pts, BED_WIDTH, PLATE_HEIGHT + BED_HEIGHT, Geo.material(BED))
		var glow := _band(holder, "Glow%d" % r, pts, GLOW_WIDTH, PLATE_HEIGHT + BED_HEIGHT + 0.02, Geo.material(Geo.SAFETY, true))
		glow.visible = false
		create_track(holder, "Track%d" % r, pts, Vector3(0.0, TRACK_Y, 0.0), false)
	if TrackKit.is_switch(piece):
		_build_switch_parts(holder, piece, tile)
	return holder


## 道岔的亮路带和拨杆。拨杆放在岔出那一边的对面，离块中心 LEVER_OFFSET 格。
static func _build_switch_parts(holder: Node3D, piece: Dictionary, tile: float) -> void:
	for r: int in (piece["routes"] as Array).size():
		var lane := _band(holder, "Lane%d" % r, _local_points(piece, r, tile), LANE_WIDTH, TRACK_Y + 0.045, Geo.material(Geo.SAFETY, true))
		lane.visible = r == 0
	var away := -Vector2(TrackKit.SIDE_VEC[_branch_side(piece)])
	var c := TrackKit.local_center(piece)
	var base := Vector3((away.x * LEVER_OFFSET - c.x) * tile, PLATE_HEIGHT, (away.y * LEVER_OFFSET - c.y) * tile)
	Geo.box(holder, "LeverBase", Vector3(1.0, 0.3, 1.0), base + Vector3(0.0, 0.15, 0.0), Geo.METAL_DARK)
	var lever := Geo.group(holder, "Lever", base + Vector3(0.0, 0.3, 0.0))
	Geo.cylinder(lever, "Stick", 0.14, 1.6, Vector3(0.0, 0.8, 0.0), Geo.METAL)
	Geo.sphere(lever, "Knob", 0.42, Vector3(0.0, 1.65, 0.0), Geo.LAMP_RED)
	lever.rotation = lever_rotation(piece, 0)


## 道岔扳到 state 时拨杆的转角：直路倒向岔出的反面，弯路倒向岔出的一边。
static func lever_rotation(piece: Dictionary, state: int) -> Vector3:
	var toward := Vector2(TrackKit.SIDE_VEC[_branch_side(piece)]) * (1.0 if state == 1 else -1.0)
	var tilt := deg_to_rad(LEVER_TILT)
	return Vector3(toward.y * tilt, 0.0, -toward.x * tilt)


## 道岔显示 state：亮路带换到这条 route，拨杆直接摆到位（动画由场景做）。
static func show_switch_state(block: Node3D, piece: Dictionary, state: int) -> void:
	for r: int in (piece["routes"] as Array).size():
		var lane := block.get_node_or_null("Lane%d" % r) as Node3D
		if lane != null:
			lane.visible = r == state
	var lever := block.get_node_or_null("Lever") as Node3D
	if lever != null:
		lever.rotation = lever_rotation(piece, state)


## 道岔第 1 条 route 岔出去的端口的朝向（SIDES 下标，未旋转）。
static func _branch_side(piece: Dictionary) -> int:
	var point := TrackKit.switch_port(piece)
	var ends: Array = ((piece["routes"] as Array)[1] as Dictionary)["ports"]
	var branch := int(ends[1]) if int(ends[0]) == point else int(ends[0])
	return TrackKit.side_index(str(((piece["ports"] as Array)[branch] as Dictionary)["side"]))


## 车库：route 起点那头一个车挡，两边矮墙，出口一个门框。车从车挡往出口开。
static func add_garage(block: Node3D, piece: Dictionary, tile: float) -> void:
	var pts := _local_points(piece, 0, tile)
	var a := Vector3(pts[0].x, 0.0, pts[0].y)
	var b := Vector3(pts[pts.size() - 1].x, 0.0, pts[pts.size() - 1].y)
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP)
	var shed := Geo.group(block, "Garage")
	shed.basis = Basis(dir, Vector3.UP, side)
	shed.position = a
	var length := a.distance_to(b)
	Geo.box(shed, "Bumper", Vector3(0.5, 1.0, 2.0), Vector3(0.5, PLATE_HEIGHT + 0.5, 0.0), Geo.LAMP_RED)
	Geo.box(shed, "BumperStripe", Vector3(0.52, 0.25, 2.02), Vector3(0.5, PLATE_HEIGHT + 0.6, 0.0), Geo.WHITE)
	for z: float in [-1.0, 1.0]:
		Geo.box(shed, "Wall%d" % (1 if z < 0.0 else 2), Vector3(length * 0.6, 0.9, 0.3), Vector3(length * 0.3, PLATE_HEIGHT + 0.45, z * 2.6), GARAGE_WALL)
		Geo.box(shed, "Post%d" % (1 if z < 0.0 else 2), Vector3(0.4, 2.6, 0.4), Vector3(length * 0.6, PLATE_HEIGHT + 1.3, z * 2.6), GARAGE_WALL)
	Geo.box(shed, "Beam", Vector3(0.5, 0.4, 5.6), Vector3(length * 0.6, PLATE_HEIGHT + 2.6, 0.0), Geo.LAMP_RED)


## 按 TRACK_SCALE 缩小的轨道：pts 是 x/z 平面上的点（父节点坐标），轨道节点放在 origin。
static func create_track(parent: Node3D, node_name: String, pts: PackedVector2Array, origin: Vector3, closed: bool) -> TrackPath:
	var line := PackedVector3Array()
	for p: Vector2 in pts:
		line.append(Vector3(p.x - origin.x, 0.0, p.y - origin.z) / TRACK_SCALE)
	var track := TrackPath.create(parent, node_name, line, closed)
	track.position = origin
	track.scale = Vector3.ONE * TRACK_SCALE
	return track


static func build_slot(parent: Node3D, node_name: String, piece: Dictionary, tile: float) -> Node3D:
	var holder := Geo.group(parent, node_name)
	_plate(holder, piece, tile, SLOT_PLATE, 0.04)
	for r: int in (piece["routes"] as Array).size():
		_band(holder, "Groove%d" % r, _local_points(piece, r, tile), GROOVE_WIDTH, 0.06, Geo.material(SLOT_GROOVE))
	return holder


## 块的发光带，闭合时闪。
static func glows(block: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for child: Node in block.get_children():
		if child.name.begins_with("Glow"):
			result.append(child as Node3D)
	return result


## 块上第 route 条线路的轨道。
static func track(block: Node3D, route := 0) -> TrackPath:
	return block.get_node_or_null("Track%d" % route) as TrackPath


## route 取样点：网格坐标减去外接框中心，再乘格子边长（世界单位，x/z 平面）。
static func _local_points(piece: Dictionary, route: int, tile: float) -> PackedVector2Array:
	var c := TrackKit.local_center(piece)
	var result := PackedVector2Array()
	for p: Vector2 in TrackKit.local_route_points(piece, route):
		result.append((p - c) * tile)
	return result


## 底板按格子外接框搭一整块（现有的块都是矩形）。
static func _plate(holder: Node3D, piece: Dictionary, tile: float, color: Color, height: float) -> void:
	var size := Vector2(TrackKit.local_size(piece)) * tile - Vector2.ONE * PLATE_MARGIN
	Geo.box(holder, "Plate", Vector3(size.x, height, size.y), Vector3(0.0, height * 0.5, 0.0), color)


## 沿点列铺一条平的带子，宽 width，顶面在 y。
static func _band(holder: Node3D, node_name: String, pts: PackedVector2Array, width: float, y: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := width * 0.5
	var lefts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	for i: int in pts.size():
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, pts.size() - 1)]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x) * half
		lefts.append(Vector3(pts[i].x + side.x, y, pts[i].y + side.y))
		rights.append(Vector3(pts[i].x - side.x, y, pts[i].y - side.y))
	for i: int in pts.size() - 1:
		_up_quad(st, lefts[i], rights[i], rights[i + 1], lefts[i + 1])
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = st.commit()
	node.material_override = mat
	holder.add_child(node)
	return node


## 朝上的四边形：按法线朝上定绕序（Godot 正面为顺时针）。
static func _up_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if (b - a).cross(c - a).dot(Vector3.UP) > 0.0:
		var t := b
		b = d
		d = t
	for v: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(v)
