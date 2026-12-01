class_name Hotspot
extends Area3D
## 挂在部件节点下的点击区。碰撞盒按部件网格包围盒外扩生成，自带高亮和弹性缩放。
## 部件节点可以用 meta "hit_margin"、"hit_min_size" 改外扩距离和最小边长（小部件长在大部件上时用，免得盖住大部件）。
## hit_margin 可以是 Vector3，按部件自己的 x、y、z 分别外扩（屏蔽门朝站台那边少伸，露出安全线）。
## 附加点击区（热点行的 also）贴着部件，不用最小边长，只沿最薄的方向（门板的厚度）外扩 EXTRA_MARGIN 再伸出 EXTRA_DEPTH，
## 挡在车窗的点击区前面，所以门板上点哪里都是这个热点。另外两个方向不外扩，免得一扇门的点击区伸到旁边的车窗上。

const COLLISION_LAYER := 1 << 1
const HIT_MARGIN := 0.3
const MIN_HIT_SIZE := 0.6
const EXTRA_MARGIN := 0.04
const EXTRA_DEPTH := 0.15
const PRESS_SCALE := 1.15
const PRESS_UP_TIME := 0.08
const PRESS_SETTLE_TIME := 0.4
const HIGHLIGHT_COLOR := Color(1.0, 1.0, 1.0, 0.35)
const FLASH_COUNT := 3
const FLASH_STEP := 0.2

static var _highlight_material: StandardMaterial3D

var hotspot_id := ""
var _target: Node3D
var _meshes: Array[MeshInstance3D] = []
var _base_scale := Vector3.ONE
var _box_size := Vector3.ZERO
var _extra := false
var _tween: Tween


## extra 为 true 时是附加点击区：贴着部件，见文件头说明。
static func attach(target: Node3D, id: String, extra := false) -> Hotspot:
	var hotspot := Hotspot.new()
	hotspot.name = "Hotspot"
	hotspot.hotspot_id = id
	hotspot.collision_layer = COLLISION_LAYER
	hotspot.collision_mask = 0
	hotspot.monitoring = false
	hotspot._target = target
	hotspot._base_scale = target.scale
	hotspot._extra = extra
	hotspot._collect_meshes()
	hotspot._build_shapes()
	target.add_child(hotspot)
	return hotspot


func is_extra() -> bool:
	return _extra


func hit_volume() -> float:
	return _box_size.x * _box_size.y * _box_size.z


func box_size() -> Vector3:
	return _box_size


func center() -> Vector3:
	return (get_child(0) as Node3D).global_position


## 主碰撞盒 8 个角投影到屏幕的外接框。
func screen_rect(camera: Camera3D) -> Rect2:
	var shape := get_child(0) as CollisionShape3D
	var half := _box_size * 0.5
	var rect := Rect2(camera.unproject_position(shape.global_position), Vector2.ZERO)
	for i: int in 8:
		var corner := Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
		rect = rect.expand(camera.unproject_position(shape.global_transform * corner))
	return rect


func play_feedback(press_scale := PRESS_SCALE) -> void:
	if _tween != null:
		_tween.kill()
	_target.scale = _base_scale
	_set_highlight(true)
	_tween = create_tween()
	_tween.tween_property(_target, "scale", _base_scale * press_scale, PRESS_UP_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_target, "scale", _base_scale, PRESS_SETTLE_TIME) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_set_highlight.bind(false))


## 高亮闪几下，不缩放。找一找和小任务提示用。
func flash() -> void:
	if _tween != null:
		_tween.kill()
	_target.scale = _base_scale
	_tween = create_tween()
	for i: int in FLASH_COUNT:
		_tween.tween_callback(_set_highlight.bind(true))
		_tween.tween_interval(FLASH_STEP)
		_tween.tween_callback(_set_highlight.bind(false))
		_tween.tween_interval(FLASH_STEP)


func _collect_meshes() -> void:
	if _target is MeshInstance3D:
		_meshes.append(_target)
	for node: Node in _target.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node as MeshInstance3D)


func _build_shapes() -> void:
	var margin: Variant = EXTRA_MARGIN if _extra else _target.get_meta("hit_margin", HIT_MARGIN)
	var grow := margin as Vector3 if margin is Vector3 else Vector3.ONE * float(margin)
	if _extra:
		grow = Vector3.ZERO
	var min_size := 0.0 if _extra else float(_target.get_meta("hit_min_size", MIN_HIT_SIZE))
	var bounds := AABB()
	var has_bounds := false
	for mesh: MeshInstance3D in _meshes:
		var box := _transform_to_target(mesh) * mesh.get_aabb()
		bounds = bounds.merge(box) if has_bounds else box
		has_bounds = true
	bounds = AABB(bounds.position - grow, bounds.size + grow * 2.0)
	if _extra:
		var thin := bounds.get_shortest_axis_index()
		bounds.position[thin] -= EXTRA_MARGIN + EXTRA_DEPTH
		bounds.size[thin] += (EXTRA_MARGIN + EXTRA_DEPTH) * 2.0
	var size := bounds.size.max(Vector3.ONE * min_size)
	_box_size = size
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = box_shape
	collision.position = bounds.get_center()
	add_child(collision)


func _transform_to_target(node: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != _target:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


func _set_highlight(on: bool) -> void:
	if _highlight_material == null:
		_highlight_material = StandardMaterial3D.new()
		_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_highlight_material.albedo_color = HIGHLIGHT_COLOR
	for mesh: MeshInstance3D in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = _highlight_material if on else null
