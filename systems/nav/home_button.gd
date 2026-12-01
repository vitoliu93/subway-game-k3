class_name HomeButton
extends CanvasLayer
## 右上角回首页按钮：圆底加代码画的小房子。按下即回首页。
## 只认 InputEventScreenTouch（鼠标会模拟成触摸），命中后吞掉事件，场景里的 TapRouter 收不到。

signal pressed

const MARGIN := 80.0
const DIAMETER := 140.0
const HIT_RADIUS := DIAMETER * 0.5
const SHADOW := Color(0.0, 0.0, 0.0, 0.18)

var _face: Control


static func attach(scene_root: Node) -> HomeButton:
	var button := HomeButton.new()
	button.name = "HomeButton"
	scene_root.add_child(button)
	return button


func _ready() -> void:
	layer = 10
	_face = Control.new()
	_face.name = "Face"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.size = Vector2.ONE * DIAMETER
	_face.pivot_offset = _face.size * 0.5
	_face.position = center() - _face.pivot_offset
	_face.draw.connect(_draw_face)
	add_child(_face)


func center() -> Vector2:
	var view := get_viewport().get_visible_rect().size
	var radius := DIAMETER * 0.5
	return Vector2(view.x - MARGIN - radius, MARGIN + radius)


func hits(screen_pos: Vector2) -> bool:
	return screen_pos.distance_to(center()) <= HIT_RADIUS


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed or not hits(touch.position):
		return
	get_viewport().set_input_as_handled()
	pressed.emit()
	PlayLog.event(PlayLog.scene_of(self), "home", {"secs": "%.1f" % Nav.seconds_here()})
	Nav.home()


func _draw_face() -> void:
	var r := DIAMETER * 0.5
	var c := Vector2(r, r)
	_face.draw_circle(c + Vector2(0.0, 6.0), r, SHADOW)
	_face.draw_circle(c, r, Geo.WHITE)
	_face.draw_circle(c, r - 3.0, Geo.METAL_DARK, false, 6.0, true)
	var u := r / 70.0
	_face.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-44.0, -2.0) * u, c + Vector2(0.0, -42.0) * u, c + Vector2(44.0, -2.0) * u,
	]), Geo.LAMP_RED)
	_face.draw_rect(Rect2(c + Vector2(-32.0, -4.0) * u, Vector2(64.0, 44.0) * u), Geo.SAFETY)
	_face.draw_rect(Rect2(c + Vector2(-10.0, 12.0) * u, Vector2(20.0, 28.0) * u), Geo.METAL_DARK)
