class_name StationKit
extends RefCounted
## 车站公共部件：站牌、屏蔽门。站台和驾驶共用。
## 屏蔽门单元沿父节点局部 X 排开，门板在单元局部 X 上左右滑开。

const PSD_HEIGHT := 1.7
const SIGN_HIT_MARGIN := 0.02


## 站牌：线路色圆标加线路号，右边一行字。立在 pos（父节点局部坐标，站牌底部）。
static func build_sign(parent: Node3D, pos: Vector3) -> Node3D:
	var sign := Geo.group(parent, "StationSign", pos)
	## 站牌挂在屏蔽门顶上：点击区只贴着牌子外扩一点，不往下盖住屏蔽门。
	sign.set_meta("hit_margin", SIGN_HIT_MARGIN)
	for x: float in [-0.9, 0.9]:
		Geo.box(sign, "Pole%d" % (1 if x < 0.0 else 2), Vector3(0.06, 0.3, 0.06), Vector3(x, 0.15, 0.0), Geo.METAL_DARK)
	Geo.box(sign, "Board", Vector3(2.6, 0.9, 0.08), Vector3(0.0, 0.75, 0.0), Geo.WHITE)
	Geo.box(sign, "Band", Vector3(2.6, 0.16, 0.09), Vector3(0.0, 0.38, 0.0), Geo.WHITE)
	Geo.cylinder(sign, "Disc", 0.3, 0.04, Vector3(-0.85, 0.8, 0.06), Geo.WHITE, Vector3(90.0, 0.0, 0.0))
	Geo.label(sign, "Number", "", Vector3(-0.85, 0.8, 0.09), Geo.WHITE, 120)
	Geo.label(sign, "Name", "", Vector3(0.35, 0.8, 0.05), Geo.INK, 96)
	return sign


static func paint_sign(sign: Node, line: Dictionary, title: String) -> void:
	var color := Color.html(str(line["color"]))
	(sign.get_node("Band") as MeshInstance3D).material_override = Geo.material(color)
	(sign.get_node("Disc") as MeshInstance3D).material_override = Geo.material(color)
	var number := sign.get_node("Number") as Label3D
	number.text = str(int(line["number"])) if line["number"] != null else ""
	number.modulate = Geo.ink_on(color)
	(sign.get_node("Name") as Label3D).text = title


## 一节车厢对应的屏蔽门：door_xs 里每个门一组单元（名字接着 group 里已有的编号），顶上一根横梁 Header<car>。
static func add_screen_doors(group: Node3D, car: int, door_xs: Array[float], layout: TrainBuilder.Layout, header_width: float) -> void:
	var min_x := INF
	var max_x := -INF
	for x: float in door_xs:
		var unit := Geo.group(group, "Unit%d" % (group.get_child_count() + 1), Vector3(x, 0.0, 0.0))
		for side: int in 2:
			var sign := -1.0 if side == 0 else 1.0
			var panel := Vector3(layout.door_panel, PSD_HEIGHT - 0.1, 0.04)
			Geo.box(unit, "Left" if side == 0 else "Right", panel, Vector3(sign * layout.door_panel * 0.5, panel.y * 0.5, 0.0), Geo.GLASS)
			Geo.box(unit, "Post%d" % (side + 1), Vector3(0.08, PSD_HEIGHT, 0.12), Vector3(sign * (layout.door_panel + 0.04), PSD_HEIGHT * 0.5, 0.0), Geo.METAL)
		min_x = minf(min_x, x)
		max_x = maxf(max_x, x)
	Geo.box(group, "Header%d" % car, Vector3(header_width, 0.22, 0.14), Vector3((min_x + max_x) * 0.5, PSD_HEIGHT + 0.11, 0.0), Geo.METAL_DARK)


## 把 groups 里所有屏蔽门单元的门板摆到开度 amount（0 关，1 开）。
static func set_screen_doors(groups: Array[Node3D], layout: TrainBuilder.Layout, amount: float) -> void:
	var x := TrainBuilder.door_leaf_x(layout, amount)
	for group: Node3D in groups:
		if not is_instance_valid(group):
			continue
		for unit: Node in group.get_children():
			if unit.has_node("Left"):
				(unit.get_node("Left") as Node3D).position.x = -x
				(unit.get_node("Right") as Node3D).position.x = x
