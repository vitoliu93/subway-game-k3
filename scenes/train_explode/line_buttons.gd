class_name LineButtons
extends CanvasLayer
## 画面下方一排线路色圆点，圆里写线路号。按下即触发 pressed(index)，并吞掉事件，场景里的 TapRouter 收不到。
## 一排里每个触点都归给离它最近的圆点，圆点之间的缝不算空白。所以每个圆点的点击区是一格：
## 宽是相邻圆心距，高是 HIT_SIZE，都不小于 120 像素。画出来的圆比点击区小，圆与圆之间至少隔 MIN_GAP。

signal pressed(index: int)

const DIAMETER := 104.0
const HIT_SIZE := 120.0
const BOTTOM_MARGIN := 80.0
const SIDE_MARGIN := 80.0
const MIN_GAP := 24.0
const MAX_GAP := 40.0
const FONT_SIZE := 56
const SHADOW := Color(0.0, 0.0, 0.0, 0.18)
const RING := 8.0

var colors: Array[Color] = []
var numbers: PackedStringArray = []
var selected := -1
var _face: Control


static func attach(scene_root: Node, line_rows: Array[Dictionary]) -> LineButtons:
	var buttons := LineButtons.new()
	buttons.name = "LineButtons"
	for line: Dictionary in line_rows:
		buttons.colors.append(Color.html(str(line["color"])))
		buttons.numbers.append(str(int(line["number"])) if line["number"] != null else "")
	scene_root.add_child(buttons)
	return buttons


func _ready() -> void:
	layer = 9
	_face = Control.new()
	_face.name = "Face"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)


func select(index: int) -> void:
	selected = index
	_face.queue_redraw()


## 相邻圆心距：圆点之间最多隔 MAX_GAP；整排点击区（两头各半格）放不下时收紧。
func pitch() -> float:
	var view := get_viewport().get_visible_rect().size
	var fit := (view.x - SIDE_MARGIN * 2.0 - HIT_SIZE) / maxf(1.0, colors.size() - 1.0)
	return minf(DIAMETER + MAX_GAP, fit)


func center(index: int) -> Vector2:
	var view := get_viewport().get_visible_rect().size
	var span := pitch() * (colors.size() - 1)
	return Vector2((view.x - span) * 0.5 + pitch() * index, view.y - BOTTOM_MARGIN - HIT_SIZE * 0.5)


## 整排按钮的点击区（含圆点之间的缝）。
func row_rect() -> Rect2:
	var first := center(0)
	var last := center(colors.size() - 1)
	var half := Vector2.ONE * HIT_SIZE * 0.5
	return Rect2(first - half, last - first + half * 2.0)


## 触点落在整排矩形里时返回最近圆点的序号，否则 -1。
func index_at(screen_pos: Vector2) -> int:
	if colors.is_empty() or not row_rect().has_point(screen_pos):
		return -1
	var best := 0
	for i: int in colors.size():
		if absf(center(i).x - screen_pos.x) < absf(center(best).x - screen_pos.x):
			best = i
	return best


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed:
		return
	var index := index_at(touch.position)
	if index < 0:
		return
	get_viewport().set_input_as_handled()
	pressed.emit(index)


func _draw_face() -> void:
	var font := ThemeDB.fallback_font
	var r := DIAMETER * 0.5
	for i: int in colors.size():
		var c := center(i)
		_face.draw_circle(c + Vector2(0.0, 6.0), r, SHADOW)
		_face.draw_circle(c, r, colors[i])
		if i == selected:
			_face.draw_circle(c, r - RING * 0.5, Geo.WHITE, false, RING, true)
		var ink := Geo.ink_on(colors[i])
		var size := font.get_string_size(numbers[i], HORIZONTAL_ALIGNMENT_CENTER, -1, FONT_SIZE)
		var baseline := c + Vector2(-size.x * 0.5, font.get_ascent(FONT_SIZE) - size.y * 0.5)
		_face.draw_string(font, baseline, numbers[i], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
