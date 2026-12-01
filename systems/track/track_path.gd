class_name TrackPath
extends Path3D
## 轨道：点列连成一条平滑曲线，沿曲线挤出两根钢轨、摆轨枕（灰盒）。
## 进度 s 是从起点量起的曲线长度。直线上 s 夹在两端，闭合环上 s 取模。

const GAUGE := 1.1
const RAIL_WIDTH := 0.08
const RAIL_BOTTOM := 0.06
const RAIL_TOP := 0.14
const RAIL_STEP := 0.5
const RAIL_STRAIGHT_DOT := 0.9998
const SLEEPER_SIZE := Vector3(0.22, 0.06, 1.6)
const SLEEPER_STEP := 0.6
const BAKE_INTERVAL := 0.1

var closed := false


static func create(parent: Node, node_name: String, points: PackedVector3Array, is_closed := false) -> TrackPath:
	var track := TrackPath.new()
	track.name = node_name
	track.set_points(points, is_closed)
	parent.add_child(track)
	track._build_rails()
	track._build_sleepers()
	return track


## 点列转成贝塞尔曲线：每个点的手柄取前后两点连线的 1/6（Catmull-Rom），拐角自然变圆。
func set_points(points: PackedVector3Array, is_closed: bool) -> void:
	closed = is_closed
	var c := Curve3D.new()
	c.bake_interval = BAKE_INTERVAL
	var n := points.size()
	for i: int in n:
		var prev := points[(i - 1 + n) % n] if closed else points[maxi(i - 1, 0)]
		var next := points[(i + 1) % n] if closed else points[mini(i + 1, n - 1)]
		var handle := (next - prev) / 6.0
		c.add_point(points[i], -handle, handle)
	c.closed = closed
	curve = c


func length() -> float:
	return curve.get_baked_length()


func wrap_s(s: float) -> float:
	var total := length()
	return fposmod(s, total) if closed else clampf(s, 0.0, total)


func position_at(s: float) -> Vector3:
	return global_transform * curve.sample_baked(wrap_s(s), true)


func forward_at(s: float) -> Vector3:
	var basis_at := curve.sample_baked_with_rotation(wrap_s(s), true, false).basis
	return (global_transform.basis * -basis_at.z).normalized()


## 曲线上取样，直线段只留两端，弯道每 RAIL_STEP 一个点。
func _rail_offsets() -> PackedFloat32Array:
	var total := length()
	var count := maxi(ceili(total / RAIL_STEP), 1)
	var all: PackedFloat32Array = []
	for i: int in count + 1:
		all.append(total * float(i) / float(count))
	var kept: PackedFloat32Array = [all[0]]
	for i: int in range(1, all.size() - 1):
		var a := curve.sample_baked(kept[kept.size() - 1], true)
		var b := curve.sample_baked(all[i], true)
		var c := curve.sample_baked(all[i + 1], true)
		if (b - a).normalized().dot((c - b).normalized()) < RAIL_STRAIGHT_DOT:
			kept.append(all[i])
	kept.append(all[all.size() - 1])
	return kept


func _build_rails() -> void:
	var offsets := _rail_offsets()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for rail: float in [-0.5, 0.5]:
		for i: int in offsets.size() - 1:
			var a := _rail_section(offsets[i], rail * GAUGE)
			var b := _rail_section(offsets[i + 1], rail * GAUGE)
			var side := _side_at(offsets[i])
			_quad(st, a[2], a[3], b[3], b[2], Vector3.UP)
			_quad(st, a[1], a[3], b[3], b[1], side)
			_quad(st, a[0], a[2], b[2], b[0], -side)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "Rails"
	node.mesh = st.commit()
	node.material_override = Geo.material(Geo.RAIL)
	add_child(node)


## 一根钢轨在 s 处的截面四角（曲线局部坐标）：内下、外下、内上、外上。
func _rail_section(s: float, lateral: float) -> Array[Vector3]:
	var center := curve.sample_baked(wrap_s(s), true)
	var side := _side_at(s)
	var half := RAIL_WIDTH * 0.5
	var inner := center + side * (lateral - half)
	var outer := center + side * (lateral + half)
	return [
		inner + Vector3.UP * RAIL_BOTTOM, outer + Vector3.UP * RAIL_BOTTOM,
		inner + Vector3.UP * RAIL_TOP, outer + Vector3.UP * RAIL_TOP,
	]


func _side_at(s: float) -> Vector3:
	var forward := -curve.sample_baked_with_rotation(wrap_s(s), true, false).basis.z
	return forward.cross(Vector3.UP).normalized()


func _build_sleepers() -> void:
	var total := length()
	var count := maxi(floori(total / SLEEPER_STEP), 1)
	var mesh := BoxMesh.new()
	mesh.size = SLEEPER_SIZE
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	var step := total / float(count)
	for i: int in count:
		var s := step * (float(i) + 0.5)
		var forward := -curve.sample_baked_with_rotation(s, true, false).basis.z
		var side := forward.cross(Vector3.UP).normalized()
		var origin := curve.sample_baked(s, true) + Vector3.UP * SLEEPER_SIZE.y * 0.5
		multi.set_instance_transform(i, Transform3D(Basis(forward, Vector3.UP, side), origin))
	var node := MultiMeshInstance3D.new()
	node.name = "Sleepers"
	node.multimesh = multi
	node.material_override = Geo.material(Geo.SLEEPER)
	add_child(node)


## 四边形 a-b-c-d，按朝外的方向定绕序（Godot 正面为顺时针）。
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var t := b
		b = d
		d = t
	for v: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(v)
