class_name TapRouter
extends Node
## 热点系统入口。按下即拾取，150 毫秒去抖；命中播放热点当前层，没命中播放环境音效。

signal hotspot_tapped(id: String, layer: int)
signal missed(screen_pos: Vector2)
## nearest_id 是点击区投影框边缘离落点最近的热点（命中时就是命中的热点），nearest_px 是到它中心的距离，
## edge_px 是到它投影框边缘的距离，落在框里为 0。finger 是触摸的手指序号。
signal tap_resolved(screen_pos: Vector2, hit_id: String, nearest_id: String, nearest_px: float, finger: int, edge_px: float)

const DEBOUNCE_MS := 150
const RAY_LENGTH := 1000.0
const MAX_STACKED_HITS := 8
const AIM_STEP_PX := 12.0

var clock: Callable = Time.get_ticks_msec
## 为 true 时命中只弹跳并发 hotspot_tapped(id, 0)，不推进层级、不播内容，由找一找和小任务决定播什么。
var quiet := false:
	set(value):
		quiet = value
		_cursor.reset()
var _scene_root: Node
var _rows: Dictionary[String, Dictionary] = {}
## 每个 id 的主 Hotspot（挂在行的 node 上）。提示、找一找、小任务都用它。
var _hotspots: Dictionary[String, Hotspot] = {}
## 行的 also 匹配到的附加 Hotspot。只参与拾取。
var _extras: Array[Hotspot] = []
var _miss_sfx: PackedStringArray = []
var _cursor := HotspotCursor.new()
var _last_press_ms := 0
var _has_pressed := false
var _pending: Array[Dictionary] = []


func setup(scene_root: Node, rows: Array[Dictionary], miss_sfx: PackedStringArray) -> void:
	_scene_root = scene_root
	_miss_sfx = miss_sfx
	for row: Dictionary in rows:
		_rows[str(row["id"])] = row
	_hotspots = HotspotBinder.bind(scene_root, rows)
	_extras = HotspotBinder.bind_also(scene_root, rows)
	LayerPlayer.preload_rows(rows, miss_sfx)


## 场景换了部件（换车）后调用。rows 换成这一组；节点换了的重新挂热点，没变的保留，层级也不归零；
## 节点不存在的行跳过，点不到（无人驾驶车没有司机）。节点路径写错由 tools/check_hotspots.gd 拦。
func rebind(rows: Array[Dictionary]) -> void:
	_rows.clear()
	var next: Dictionary[String, Hotspot] = {}
	for row: Dictionary in rows:
		var id := str(row["id"])
		_rows[id] = row
		var target := _scene_root.get_node_or_null(NodePath(str(row["node"]))) as Node3D
		var old: Variant = _hotspots.get(id)
		if is_instance_valid(old) and (old as Hotspot).get_parent() == target:
			next[id] = old
			continue
		if target != null:
			next[id] = Hotspot.attach(target, id)
	for id: String in _hotspots:
		var old: Variant = _hotspots[id]
		if is_instance_valid(old) and next.get(id) != old:
			(old as Hotspot).queue_free()
	if next.get(_cursor.current_id) != _hotspots.get(_cursor.current_id):
		_cursor.reset()
	_hotspots = next
	for old: Hotspot in _extras:
		if is_instance_valid(old):
			if old.get_parent() != null:
				old.get_parent().remove_child(old)
			old.queue_free()
	_extras = HotspotBinder.bind_also(_scene_root, rows)
	LayerPlayer.preload_rows(rows, _miss_sfx)


func bound_ids() -> PackedStringArray:
	return PackedStringArray(_hotspots.keys())


func extras() -> Array[Hotspot]:
	return _extras


func row(id: String) -> Dictionary:
	return _rows.get(id, {})


func hotspot(id: String) -> Hotspot:
	var found: Variant = _hotspots.get(id)
	return found as Hotspot if is_instance_valid(found) else null


func _unhandled_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null and touch.pressed:
		press(touch.position, touch.index)
		get_viewport().set_input_as_handled()


func press(screen_pos: Vector2, finger := 0) -> void:
	var now: int = clock.call()
	if _has_pressed and now - _last_press_ms < DEBOUNCE_MS:
		return
	_has_pressed = true
	_last_press_ms = now
	_pending.append({"pos": screen_pos, "finger": finger})


func _physics_process(_delta: float) -> void:
	if _pending.is_empty():
		return
	var taps := _pending.duplicate()
	_pending.clear()
	for tap: Dictionary in taps:
		_resolve(tap["pos"], tap["finger"])


func pick(screen_pos: Vector2) -> Hotspot:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to, Hotspot.COLLISION_LAYER)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var space := camera.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	var best: Hotspot = null
	for i: int in MAX_STACKED_HITS:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		exclude.append(hit["rid"])
		var hotspot := hit["collider"] as Hotspot
		if hotspot == null:
			continue
		if best == null:
			best = hotspot
		elif best.get_parent().is_ancestor_of(hotspot.get_parent()):
			best = hotspot
	return best


## 热点在屏幕上的瞄准点：投影中心点得中就用中心；中心被前面的热点挡住时（斜看车厢，车窗中心落在车门上），
## 在它的投影框里找离中心最近、点得中的点。点不中或在镜头后面时为 Vector2.INF。找一找和提示光圈用它。
func aim(id: String) -> Vector2:
	var target := hotspot(id)
	var camera := get_viewport().get_camera_3d()
	if target == null or camera == null or camera.is_position_behind(target.center()):
		return Vector2.INF
	var center := camera.unproject_position(target.center())
	if pick(center) == target:
		return center
	var rect := target.screen_rect(camera)
	var points: Array[Vector2] = []
	var x := rect.position.x + AIM_STEP_PX * 0.5
	while x < rect.end.x:
		var y := rect.position.y + AIM_STEP_PX * 0.5
		while y < rect.end.y:
			points.append(Vector2(x, y))
			y += AIM_STEP_PX
		x += AIM_STEP_PX
	points.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(center) < b.distance_squared_to(center))
	for p: Vector2 in points:
		if pick(p) == target:
			return p
	return Vector2.INF


## 场景 id：场景根节点的 .tscn 文件名。
func scene_id() -> String:
	return _scene_root.scene_file_path.get_file().get_basename() if _scene_root != null else ""


## 点击区投影框边缘离落点最近的热点，主热点和附加点击区都算：[id, 到它中心的像素, 到框边缘的像素]。
## 落点在框里时边缘距离为 0；几个框都包住落点时取中心最近的。没有热点时为 ["", INF, INF]。
func nearest(screen_pos: Vector2) -> Array:
	var camera := get_viewport().get_camera_3d()
	var best := ["", INF, INF]
	if camera == null:
		return best
	var candidates: Array[Hotspot] = []
	for found: Variant in _hotspots.values():
		if is_instance_valid(found):
			candidates.append(found as Hotspot)
	for extra: Hotspot in _extras:
		if is_instance_valid(extra):
			candidates.append(extra)
	for candidate: Hotspot in candidates:
		if camera.is_position_behind(candidate.center()):
			continue
		var rect := candidate.screen_rect(camera)
		var edge := screen_pos.clamp(rect.position, rect.end).distance_to(screen_pos)
		var center_px := camera.unproject_position(candidate.center()).distance_to(screen_pos)
		if edge < best[2] or (edge == best[2] and center_px < best[1]):
			best = [candidate.hotspot_id, center_px, edge]
	return best


func _resolve(screen_pos: Vector2, finger: int) -> void:
	var hotspot := pick(screen_pos)
	var near := nearest(screen_pos)
	if hotspot != null:
		var camera := get_viewport().get_camera_3d()
		near = [hotspot.hotspot_id, camera.unproject_position(hotspot.center()).distance_to(screen_pos), 0.0]
	tap_resolved.emit(screen_pos, hotspot.hotspot_id if hotspot != null else "", near[0], near[1], finger, near[2])
	if hotspot == null:
		_cursor.reset()
		if not _miss_sfx.is_empty():
			SfxPool.play(_miss_sfx[randi() % _miss_sfx.size()])
		missed.emit(screen_pos)
		return
	hotspot.play_feedback()
	if quiet:
		hotspot_tapped.emit(hotspot.hotspot_id, 0)
		return
	var layers: Array = row(hotspot.hotspot_id).get("layers", [])
	var layer := _cursor.advance(hotspot.hotspot_id, layers.size())
	if layer < layers.size():
		LayerPlayer.play(_scene_root, layers[layer])
	hotspot_tapped.emit(hotspot.hotspot_id, layer)
