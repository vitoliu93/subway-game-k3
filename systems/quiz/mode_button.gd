class_name ModeButton
extends CanvasLayer
## 模式按钮：圆底加代码画的图形。放大镜是找一找，旗子是小任务，小人是坐地铁小任务，小车是线路图的坐地铁，两站连线是搭线路。
## 进入模式后底色变黄。
## 按下即触发 pressed，并吞掉事件，场景里的 TapRouter 收不到。

signal pressed

enum Icon { QUIZ, TASK, ROUTE, BUILD, RIDE }

const DIAMETER := 150.0
const HIT_RADIUS := DIAMETER * 0.5
const SHADOW := Color(0.0, 0.0, 0.0, 0.18)
const NODE_NAMES: Dictionary[int, String] = {Icon.QUIZ: "QuizButton", Icon.TASK: "TaskButton", Icon.ROUTE: "RouteButton", Icon.BUILD: "BuildButton", Icon.RIDE: "RideButton"}
## scenes.json 小任务的 icon 对应的图标。
const TASK_ICONS: Dictionary[String, int] = {"flag": Icon.TASK, "rider": Icon.RIDE}

var icon := Icon.QUIZ
var center_pos := Vector2.ZERO
var active := false:
	set(value):
		active = value
		if _face != null:
			_face.queue_redraw()
var _face: Control


static func attach(scene_root: Node, kind: Icon, at: Vector2) -> ModeButton:
	var button := ModeButton.new()
	button.name = NODE_NAMES[kind]
	button.icon = kind
	button.center_pos = at
	scene_root.add_child(button)
	return button


func _ready() -> void:
	layer = 10
	_face = Control.new()
	_face.name = "Face"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)


func center() -> Vector2:
	return center_pos


func hits(screen_pos: Vector2) -> bool:
	return screen_pos.distance_to(center_pos) <= HIT_RADIUS


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed or not hits(touch.position):
		return
	get_viewport().set_input_as_handled()
	pressed.emit()


func _draw_face() -> void:
	var r := DIAMETER * 0.5
	var c := center_pos
	_face.draw_circle(c + Vector2(0.0, 6.0), r, SHADOW)
	_face.draw_circle(c, r, Geo.SAFETY if active else Geo.WHITE)
	_face.draw_circle(c, r - 4.0, Geo.INK if active else Geo.METAL_DARK, false, 8.0, true)
	var u := r / 70.0
	match icon:
		Icon.QUIZ:
			_draw_magnifier(c, u)
		Icon.TASK:
			_draw_flag(c, u)
		Icon.ROUTE:
			_draw_train(c, u)
		Icon.BUILD:
			_draw_link(c, u)
		Icon.RIDE:
			_draw_rider(c, u)


func _draw_magnifier(c: Vector2, u: float) -> void:
	var lens := c + Vector2(-8.0, -8.0) * u
	_face.draw_line(lens + Vector2(18.0, 18.0) * u, c + Vector2(36.0, 36.0) * u, Geo.INK, 14.0 * u, true)
	_face.draw_circle(lens, 26.0 * u, Geo.GLASS)
	_face.draw_circle(lens, 26.0 * u, Geo.SHIRT, false, 9.0 * u, true)


func _draw_flag(c: Vector2, u: float) -> void:
	var foot := c + Vector2(-22.0, 40.0) * u
	_face.draw_line(foot, c + Vector2(-22.0, -40.0) * u, Geo.INK, 8.0 * u, true)
	_face.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-20.0, -40.0) * u, c + Vector2(36.0, -22.0) * u, c + Vector2(-20.0, -4.0) * u,
	]), Geo.LAMP_GREEN)
	_face.draw_circle(foot, 9.0 * u, Geo.INK)


## 坐地铁：正面的小车头，两盏灯，底下一截轨道。
func _draw_train(c: Vector2, u: float) -> void:
	_face.draw_rect(Rect2(c + Vector2(-34.0, 40.0) * u, Vector2(68.0, 6.0) * u), Geo.METAL_DARK)
	var body := Rect2(c + Vector2(-30.0, -40.0) * u, Vector2(60.0, 72.0) * u)
	_face.draw_rect(body, Geo.LAMP_RED)
	_face.draw_rect(Rect2(c + Vector2(-22.0, -32.0) * u, Vector2(44.0, 28.0) * u), Geo.DARK_GLASS)
	for x: float in [-16.0, 16.0]:
		_face.draw_circle(c + Vector2(x, 16.0) * u, 6.0 * u, Geo.HEADLIGHT)
	for x: float in [-18.0, 18.0]:
		_face.draw_line(c + Vector2(x, 32.0) * u, c + Vector2(x * 1.4, 42.0) * u, Geo.INK, 5.0 * u, true)


## 搭线路：两个站点圆，中间一根粗线，手指在线的一头。
func _draw_link(c: Vector2, u: float) -> void:
	var a := c + Vector2(-30.0, 22.0) * u
	var b := c + Vector2(30.0, -22.0) * u
	_face.draw_line(a, b, Geo.SHIRT, 14.0 * u, true)
	for p: Vector2 in [a, b]:
		_face.draw_circle(p, 16.0 * u, Geo.WHITE)
		_face.draw_circle(p, 16.0 * u, Geo.INK, false, 6.0 * u, true)
	_face.draw_circle(b + Vector2(10.0, 16.0) * u, 9.0 * u, Geo.SKIN)


## 坐地铁小任务：一个迈步走的小人，手里一张卡。
func _draw_rider(c: Vector2, u: float) -> void:
	_face.draw_line(c + Vector2(-4.0, 14.0) * u, c + Vector2(-20.0, 42.0) * u, Geo.PANTS, 13.0 * u, true)
	_face.draw_line(c + Vector2(4.0, 14.0) * u, c + Vector2(20.0, 42.0) * u, Geo.PANTS, 13.0 * u, true)
	_face.draw_line(c + Vector2(10.0, -10.0) * u, c + Vector2(30.0, 6.0) * u, Geo.SHIRT, 11.0 * u, true)
	_face.draw_rect(Rect2(c + Vector2(24.0, 0.0) * u, Vector2(18.0, 12.0) * u), Geo.LAMP_GREEN)
	_face.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-16.0, -14.0) * u, c + Vector2(16.0, -14.0) * u, c + Vector2(12.0, 18.0) * u, c + Vector2(-12.0, 18.0) * u,
	]), Geo.SHIRT)
	_face.draw_circle(c + Vector2(0.0, -30.0) * u, 14.0 * u, Geo.SKIN)
	_face.draw_circle(c + Vector2(0.0, -36.0) * u, 12.0 * u, Geo.INK)
	_face.draw_circle(c + Vector2(0.0, -28.0) * u, 12.0 * u, Geo.SKIN)
