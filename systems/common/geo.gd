class_name Geo
extends RefCounted
## 灰盒几何体和中性色调色板。线路色不在这里，一律从 content 读取。

const BODY := Color("#F2F2EE")
const DARK_GLASS := Color("#2B3440")
const DOOR := Color("#D9DCDF")
const METAL := Color("#8A8F96")
const METAL_DARK := Color("#4A4E55")
const RAIL := Color("#6B6B6B")
const SLEEPER := Color("#9C8B7A")
const GROUND := Color("#BFBAB0")
const PLATFORM := Color("#DAD5CB")
const SAFETY := Color("#F5C400")
const GLASS := Color(0.72, 0.86, 0.96, 0.45)
const LAMP_RED := Color("#FF3B30")
const LAMP_GREEN := Color("#34C759")
const HEADLIGHT := Color("#FFE9A8")
const SKIN := Color("#F1C7A5")
const SHIRT := Color("#4A90D9")
const PANTS := Color("#3A3F58")
const WHITE := Color("#FFFFFF")
const INK := Color("#222222")

static var _materials: Dictionary[String, StandardMaterial3D] = {}


static func material(color: Color, glow := false) -> StandardMaterial3D:
	var key := color.to_html() + ("g" if glow else "")
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.5
	_materials[key] = mat
	return mat


## 线路色上的字：浅色底用深色字，深色底用白字。
static func ink_on(color: Color) -> Color:
	return INK if color.get_luminance() > 0.6 else WHITE


static func group(parent: Node, node_name: String, pos := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = pos
	parent.add_child(node)
	return node


static func box(parent: Node, node_name: String, size: Vector3, pos: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _instance(parent, node_name, mesh, pos, color, glow)


static func cylinder(parent: Node, node_name: String, radius: float, height: float, pos: Vector3, color: Color, rot_deg := Vector3.ZERO, segments := 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 0
	var node := _instance(parent, node_name, mesh, pos, color, false)
	node.rotation_degrees = rot_deg
	return node


static func sphere(parent: Node, node_name: String, radius: float, pos: Vector3, color: Color, glow := false, segments := 16, rings := 8) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	return _instance(parent, node_name, mesh, pos, color, glow)


static func capsule(parent: Node, node_name: String, radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 4
	return _instance(parent, node_name, mesh, pos, color, false)


static func label(parent: Node, node_name: String, text: String, pos: Vector3, color: Color, font_size: int) -> Label3D:
	var node := Label3D.new()
	node.name = node_name
	node.text = text
	node.position = pos
	node.modulate = color
	node.outline_size = 0
	node.font_size = font_size
	node.pixel_size = 0.004
	parent.add_child(node)
	return node


static func _instance(parent: Node, node_name: String, mesh: Mesh, pos: Vector3, color: Color, glow: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = pos
	node.material_override = material(color, glow)
	parent.add_child(node)
	return node


## 节点树下所有网格的三角面数。PrimitiveMesh 在 CPU 端重算，ArrayMesh 读缓存的索引长度，headless 下也准。
static func triangle_count(root: Node) -> int:
	var total := 0
	var nodes: Array[Node] = [root]
	nodes.append_array(root.find_children("*", "MeshInstance3D", true, false))
	for node: Node in nodes:
		var mesh := (node as MeshInstance3D).mesh if node is MeshInstance3D else null
		if mesh is PrimitiveMesh:
			var arrays := (mesh as PrimitiveMesh).get_mesh_arrays()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			total += (indices.size() if not indices.is_empty() else verts.size()) / 3
		elif mesh is ArrayMesh:
			var array_mesh := mesh as ArrayMesh
			for s: int in array_mesh.get_surface_count():
				var index_len := array_mesh.surface_get_array_index_len(s)
				total += (index_len if index_len > 0 else array_mesh.surface_get_array_len(s)) / 3
	return total
