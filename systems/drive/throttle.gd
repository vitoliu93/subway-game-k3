class_name Throttle
extends CanvasLayer
## 单推杆：右下角一条竖槽加一个大圆手柄。往上推加速，中间惰行，往下拉刹车。档位 notch 取 -1..1，松手回 0。
## 在 _input 里读触摸，不经过 TapRouter 的去抖。只跟第一根手指，别的手指忽略。
## 推杆面板里的按下一律吞掉，场景里的 TapRouter 收不到，不会同时点中 3D 热点。

signal grabbed
signal released

const MARGIN := 80.0
const PANEL_SIZE := Vector2(220.0, 580.0)
const SLOT_HEIGHT := 420.0
const SLOT_WIDTH := 56.0
const HANDLE_RADIUS := 80.0
const TRAVEL := 170.0
const RETURN_SPEED := 5.0
const NO_FINGER := -1
const DIM := Color(0.72, 0.72, 0.72)
const SHADOW := Color(0.0, 0.0, 0.0, 0.18)
const IDLE_COLOR := Color("#FFE08A")
const HINT_PERIOD := 1.0

## 按下时的咔哒音效（相对 assets/），由场景从 content 传进来。
var click_sfx := ""
var notch := 0.0
var shown_notch := 0.0
## 停站时变暗，提示现在推不动。推杆照样能拖。
var dimmed := false: set = set_dimmed
## 为 true 时上方的绿色箭头一亮一暗，提示往上推。
var hint := false
var _hint_time := 0.0

var _finger := NO_FINGER
var _grab_offset := 0.0
var _face: Control


static func attach(scene_root: Node, click_path: String) -> Throttle:
	var throttle := Throttle.new()
	throttle.name = "Throttle"
	throttle.click_sfx = click_path
	scene_root.add_child(throttle)
	return throttle


func _ready() -> void:
	layer = 10
	_face = Control.new()
	_face.name = "Face"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.size = PANEL_SIZE
	_face.position = panel_rect().position
	_face.draw.connect(_draw_face)
	add_child(_face)
	if not click_sfx.is_empty():
		SfxPool.preload_paths(PackedStringArray([click_sfx]))


func panel_rect() -> Rect2:
	var view := get_viewport().get_visible_rect().size
	return Rect2(view - Vector2.ONE * MARGIN - PANEL_SIZE, PANEL_SIZE)


func hits(screen_pos: Vector2) -> bool:
	return panel_rect().has_point(screen_pos)


## 档位为 n 时手柄圆心的屏幕坐标。
func handle_center(n: float) -> Vector2:
	return panel_rect().get_center() - Vector2(0.0, n * TRAVEL)


func is_held() -> bool:
	return _finger != NO_FINGER


func set_dimmed(value: bool) -> void:
	dimmed = value
	if _face != null:
		_face.modulate = DIM if value else Color.WHITE


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			if not hits(touch.position):
				return
			get_viewport().set_input_as_handled()
			if _finger == NO_FINGER:
				_grab(touch.index, touch.position)
		elif touch.index == _finger:
			get_viewport().set_input_as_handled()
			_release()
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _finger:
		get_viewport().set_input_as_handled()
		_follow(drag.position.y)


func _grab(index: int, pos: Vector2) -> void:
	_finger = index
	var handle := handle_center(notch)
	_grab_offset = handle.y - pos.y if pos.distance_to(handle) <= HANDLE_RADIUS else 0.0
	_follow(pos.y)
	if not click_sfx.is_empty():
		SfxPool.play(click_sfx)
	grabbed.emit()


func _release() -> void:
	_finger = NO_FINGER
	notch = 0.0
	released.emit()


func _follow(y: float) -> void:
	notch = clampf((panel_rect().get_center().y - (y + _grab_offset)) / TRAVEL, -1.0, 1.0)
	shown_notch = notch
	_redraw()


func _process(delta: float) -> void:
	if hint or _hint_time > 0.0:
		_hint_time = _hint_time + delta if hint else 0.0
		_redraw()
	if is_held() or is_equal_approx(shown_notch, notch):
		return
	shown_notch = move_toward(shown_notch, notch, RETURN_SPEED * delta)
	_redraw()


func _redraw() -> void:
	if _face != null:
		_face.queue_redraw()


func _draw_face() -> void:
	var size := PANEL_SIZE
	var mid := size * 0.5
	_face.draw_style_box(_rounded(SHADOW, 48.0), Rect2(Vector2(0.0, 8.0), size))
	var panel := _rounded(Geo.WHITE, 48.0)
	panel.border_color = Geo.METAL_DARK
	panel.set_border_width_all(6)
	_face.draw_style_box(panel, Rect2(Vector2.ZERO, size))
	var slot := Rect2(mid - Vector2(SLOT_WIDTH, SLOT_HEIGHT) * 0.5, Vector2(SLOT_WIDTH, SLOT_HEIGHT))
	_face.draw_style_box(_rounded(Geo.METAL_DARK, SLOT_WIDTH * 0.5), slot)
	var top := slot.position.y
	var bottom := slot.end.y
	_face.draw_colored_polygon(PackedVector2Array([
		Vector2(mid.x - 44.0, top - 12.0), Vector2(mid.x, top - 56.0), Vector2(mid.x + 44.0, top - 12.0),
	]), Geo.LAMP_GREEN.lerp(Geo.WHITE, 0.6 * (0.5 - 0.5 * cos(_hint_time * TAU / HINT_PERIOD))))
	_face.draw_colored_polygon(PackedVector2Array([
		Vector2(mid.x - 44.0, bottom + 12.0), Vector2(mid.x, bottom + 56.0), Vector2(mid.x + 44.0, bottom + 12.0),
	]), Geo.LAMP_RED)
	for side: float in [-1.0, 1.0]:
		_face.draw_line(Vector2(mid.x + side * 44.0, mid.y), Vector2(mid.x + side * 92.0, mid.y), Geo.METAL, 8.0)
	var center := mid - Vector2(0.0, shown_notch * TRAVEL)
	var tint := Geo.LAMP_GREEN if shown_notch > 0.0 else Geo.LAMP_RED
	var fill := IDLE_COLOR.lerp(tint, clampf(absf(shown_notch) * 1.5, 0.0, 1.0))
	_face.draw_circle(center + Vector2(0.0, 8.0), HANDLE_RADIUS, SHADOW)
	_face.draw_circle(center, HANDLE_RADIUS, fill)
	_face.draw_circle(center, HANDLE_RADIUS - 4.0, Geo.METAL_DARK, false, 8.0, true)
	for k: int in 3:
		var y := center.y + (float(k) - 1.0) * 20.0
		_face.draw_line(Vector2(center.x - 36.0, y), Vector2(center.x + 36.0, y), Geo.METAL_DARK, 7.0, true)


static func _rounded(color: Color, radius: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius))
	box.anti_aliasing = true
	return box
