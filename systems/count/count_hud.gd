class_name CountHud
extends CanvasLayer
## 数一数的 2D 部分：屏幕上方正中的大数字，屏幕下方一排 3 个圆形数字按钮。
## 按钮按下即触发 answered，并吞掉事件，场景里的 TapRouter 收不到。locked 时照样吞掉，但不发信号。

signal answered(value: int)

const MARGIN := 80.0
const BADGE_RADIUS := 95.0
const BADGE_FONT := 140
const BUTTON_DIAMETER := 170.0
const BUTTON_GAP := 270.0
const BUTTON_FONT := 120
const TWO_DIGIT_FONT := 96
const POP_TIME := 0.35
const SHADOW := Color(0.0, 0.0, 0.0, 0.18)
const BOARD_COLOR := Geo.SHIRT
const ALIGHT_COLOR := Geo.SAFETY

var number := 0
var alighting := false
var choices: Array[int] = []
var locked := false
var correct := -1
var _pop := 0.0
var _pressed := -1
var _press_pop := 0.0
var _canvas: Control


static func attach(scene_root: Node) -> CountHud:
	var hud := CountHud.new()
	hud.name = "CountHud"
	scene_root.add_child(hud)
	return hud


func _ready() -> void:
	layer = 8
	_canvas = Control.new()
	_canvas.name = "Face"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw)
	add_child(_canvas)


func _process(delta: float) -> void:
	if _pop > 0.0 or _press_pop > 0.0:
		_pop = maxf(_pop - delta, 0.0)
		_press_pop = maxf(_press_pop - delta, 0.0)
		_canvas.queue_redraw()


## 上方显示数字 n（0 隐藏），弹一下。alight 为 true 时用下车的颜色。
func show_number(n: int, alight := false) -> void:
	number = n
	alighting = alight
	_pop = POP_TIME
	_canvas.queue_redraw()


func show_choices(values: Array[int]) -> void:
	choices = values
	locked = false
	correct = -1
	_pressed = -1
	_canvas.queue_redraw()


func hide_choices() -> void:
	choices = []
	locked = false
	correct = -1
	_canvas.queue_redraw()


func mark_correct(value: int) -> void:
	correct = value
	_canvas.queue_redraw()


func badge_center() -> Vector2:
	var view := _view()
	return Vector2(view.x * 0.5, MARGIN + BADGE_RADIUS)


func button_center(index: int) -> Vector2:
	var view := _view()
	var offset := float(index) - float(choices.size() - 1) * 0.5
	return Vector2(view.x * 0.5 + offset * BUTTON_GAP, view.y - MARGIN - BUTTON_DIAMETER * 0.5)


func button_rect(index: int) -> Rect2:
	var c := button_center(index)
	return Rect2(c - Vector2.ONE * BUTTON_DIAMETER * 0.5, Vector2.ONE * BUTTON_DIAMETER)


## 按到的按钮序号，没按到为 -1。
func button_at(screen_pos: Vector2) -> int:
	for i: int in choices.size():
		if screen_pos.distance_to(button_center(i)) <= BUTTON_DIAMETER * 0.5:
			return i
	return -1


func press(screen_pos: Vector2) -> bool:
	var index := button_at(screen_pos)
	if index < 0:
		return false
	if not locked:
		_pressed = index
		_press_pop = POP_TIME
		_canvas.queue_redraw()
		answered.emit(choices[index])
	return true


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed:
		return
	if press(touch.position):
		get_viewport().set_input_as_handled()


func _view() -> Vector2:
	return get_viewport().get_visible_rect().size


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if number > 0:
		var c := badge_center()
		var r := BADGE_RADIUS * (1.0 + 0.25 * sin(PI * _pop / POP_TIME))
		_canvas.draw_circle(c + Vector2(0.0, 6.0), r, SHADOW)
		_canvas.draw_circle(c, r, ALIGHT_COLOR if alighting else BOARD_COLOR)
		_canvas.draw_circle(c, r - 4.0, Geo.WHITE, false, 8.0, true)
		var badge_size := BADGE_FONT if number < 10 else TWO_DIGIT_FONT
		_digit(font, c, str(number), int(badge_size * r / BADGE_RADIUS), Geo.INK if alighting else Geo.WHITE)
	for i: int in choices.size():
		var c := button_center(i)
		var grow := 0.2 * sin(PI * _press_pop / POP_TIME) if i == _pressed else 0.0
		var r := BUTTON_DIAMETER * 0.5 * (1.0 + grow)
		var fill := Geo.LAMP_GREEN if choices[i] == correct else Geo.WHITE
		_canvas.draw_circle(c + Vector2(0.0, 8.0), r, SHADOW)
		_canvas.draw_circle(c, r, fill)
		_canvas.draw_circle(c, r - 5.0, Geo.METAL if locked else Geo.METAL_DARK, false, 10.0, true)
		var font_size := BUTTON_FONT if choices[i] < 10 else TWO_DIGIT_FONT
		_digit(font, c, str(choices[i]), int(font_size * (1.0 + grow)), Geo.METAL if locked else Geo.INK)


func _digit(font: Font, center: Vector2, text: String, size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := center.y + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	_canvas.draw_string(font, Vector2(center.x - width * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
