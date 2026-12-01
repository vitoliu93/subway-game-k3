class_name PageArrows
extends CanvasLayer
## 图鉴左右两侧的大箭头。按下即触发 pressed(step)，step 为 -1 或 1，并吞掉事件，场景里的 TapRouter 收不到。
## 隐藏的箭头不响应，也不吞事件。

signal pressed(step: int)

const DIAMETER := 150.0
const HIT_RADIUS := DIAMETER * 0.5
const MARGIN := 80.0
const SHADOW := Color(0.0, 0.0, 0.0, 0.18)
const FILL := Geo.WHITE
const INK := Geo.SHIRT

var center_y := 540.0
var left_shown := true
var right_shown := true
var _face: Control


static func attach(scene_root: Node, y: float) -> PageArrows:
	var arrows := PageArrows.new()
	arrows.name = "PageArrows"
	arrows.center_y = y
	scene_root.add_child(arrows)
	return arrows


func _ready() -> void:
	layer = 9
	_face = Control.new()
	_face.name = "Face"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)


func show_sides(left: bool, right: bool) -> void:
	left_shown = left
	right_shown = right
	_face.queue_redraw()


func center(step: int) -> Vector2:
	var view := get_viewport().get_visible_rect().size
	var x := MARGIN + HIT_RADIUS if step < 0 else view.x - MARGIN - HIT_RADIUS
	return Vector2(x, center_y)


func rect(step: int) -> Rect2:
	return Rect2(center(step) - Vector2.ONE * HIT_RADIUS, Vector2.ONE * DIAMETER)


## 触点落在显示着的箭头上时返回 -1 或 1，否则 0。
func step_at(screen_pos: Vector2) -> int:
	if left_shown and screen_pos.distance_to(center(-1)) <= HIT_RADIUS:
		return -1
	if right_shown and screen_pos.distance_to(center(1)) <= HIT_RADIUS:
		return 1
	return 0


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed:
		return
	var step := step_at(touch.position)
	if step == 0:
		return
	get_viewport().set_input_as_handled()
	pressed.emit(step)


func _draw_face() -> void:
	for step: int in [-1, 1]:
		if (step < 0 and not left_shown) or (step > 0 and not right_shown):
			continue
		var c := center(step)
		var r := DIAMETER * 0.5
		_face.draw_circle(c + Vector2(0.0, 6.0), r, SHADOW)
		_face.draw_circle(c, r, FILL)
		var s := float(step)
		_face.draw_colored_polygon(PackedVector2Array([
			c + Vector2(s * 40.0, 0.0), c + Vector2(-s * 22.0, -44.0), c + Vector2(-s * 22.0, 44.0),
		]), INK)
