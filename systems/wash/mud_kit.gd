class_name MudKit
extends RefCounted
## 洗车的泥点：挂在部件节点下的不受光照扁片，扇形 RIM 个三角面，边缘不规则。
## 不做深度测试，总画在车身上面（侧视正交，部件前后错落时也不会被挡住）。

const COLOR := Color("#7A5A36")
const RIM := 9
const RADIUS := 0.17
## 泥点离部件包围盒边缘留出的距离（米），部件太小时放在正中。
const INSET := 0.06
## 同一个部件节点上两块泥点中心至少隔开这么多倍半径。
const APART := 2.2
const TRIES := 12


static func build_spot(parent: Node3D, spot_name: String, pos: Vector3, rng: RandomNumberGenerator) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var rim: Array[Vector3] = []
	for i: int in RIM:
		var a := TAU * float(i) / RIM
		var r := RADIUS * rng.randf_range(0.72, 1.15)
		rim.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for i: int in RIM:
		verts.append_array([Vector3.ZERO, rim[(i + 1) % RIM], rim[i]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = COLOR
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.render_priority = 2
	mesh.surface_set_material(0, mat)
	var spot := MeshInstance3D.new()
	spot.name = spot_name
	spot.mesh = mesh
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.position = pos
	spot.rotation.z = rng.randf_range(0.0, TAU)
	parent.add_child(spot)
	return spot


## 节点自己坐标下，它和子孙网格合起来的包围盒。节点要已经在树里。
static func local_box(node: Node3D) -> AABB:
	var inverse := node.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for child: Node in [node] + node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var part := (inverse * mesh.global_transform) * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


## 在这几个节点朝镜头（+Z）那一面挑 count 个位置，节点轮流用，同一节点上的泥点不挤在一起。
## 返回 [{ node, pos }]，pos 是节点自己坐标。
static func place(nodes: Array[Node3D], count: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var order := nodes.duplicate()
	for i: int in range(order.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var swap: Node3D = order[i]
		order[i] = order[k]
		order[k] = swap
	var out: Array[Dictionary] = []
	for i: int in count:
		var node: Node3D = order[i % order.size()]
		var box := local_box(node)
		var taken: Array[Vector3] = []
		for d: Dictionary in out:
			if d["node"] == node:
				taken.append(d["pos"])
		var pos := Vector3.ZERO
		for t: int in TRIES:
			pos = Vector3(_pick(box.position.x, box.end.x, rng), _pick(box.position.y, box.end.y, rng), box.end.z + 0.012)
			if taken.all(func(p: Vector3) -> bool: return p.distance_to(pos) >= RADIUS * APART):
				break
		out.append({"node": node, "pos": pos})
	return out


static func _pick(lo: float, hi: float, rng: RandomNumberGenerator) -> float:
	var a := lo + INSET + RADIUS
	var b := hi - INSET - RADIUS
	return (lo + hi) * 0.5 if a >= b else rng.randf_range(a, b)
