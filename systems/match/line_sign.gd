class_name LineSign
extends RefCounted
## 配对用的线路牌：白边圆盘、线路色圆盘、线路号。圆盘正面朝局部 +Z，字色按线路色深浅选。

const RADIUS := 1.2
const RIM := 0.12
const THICKNESS := 0.12
const ONE_DIGIT_FONT := 300
const TWO_DIGIT_FONT := 220

## 圆盘不受光照，颜色和线路色一致。按颜色缓存。
static var _flat: Dictionary[String, StandardMaterial3D] = {}


static func build(parent: Node3D, node_name: String, line: Dictionary) -> Node3D:
	var sign := Geo.group(parent, node_name)
	var rim := Geo.cylinder(sign, "Rim", RADIUS + RIM, THICKNESS, Vector3(0.0, 0.0, -0.02), Geo.WHITE, Vector3(90.0, 0.0, 0.0), 40)
	rim.material_override = flat(Geo.WHITE)
	Geo.cylinder(sign, "Disc", RADIUS, THICKNESS, Vector3(0.0, 0.0, 0.01), Geo.WHITE, Vector3(90.0, 0.0, 0.0), 40)
	var number := Geo.label(sign, "Number", "", Vector3(0.0, 0.0, THICKNESS * 0.5 + 0.03), Geo.WHITE, ONE_DIGIT_FONT)
	number.modulate = Geo.WHITE
	paint(sign, line)
	return sign


static func paint(sign: Node3D, line: Dictionary) -> void:
	var color := Color.html(str(line["color"]))
	(sign.get_node("Disc") as MeshInstance3D).material_override = flat(color)
	var number := sign.get_node("Number") as Label3D
	var text := str(int(line["number"])) if line["number"] != null else ""
	number.text = text
	number.font_size = TWO_DIGIT_FONT if text.length() > 1 else ONE_DIGIT_FONT
	number.modulate = Geo.ink_on(color)


static func flat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _flat.has(key):
		return _flat[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	_flat[key] = mat
	return mat
