class_name TapRipple
extends CanvasLayer
## 点空白处的小动画：触点冒一圈涟漪，向外扩散后淡出。保证点哪儿都有反应。

const START_RADIUS := 16.0
const END_RADIUS := 84.0
const LIFETIME_MS := 500
const WIDTH := 8.0
const COLOR := Color(1.0, 1.0, 1.0, 0.85)
const INNER_COLOR := Color(0.55, 0.78, 0.95, 0.5)

var ripples: Array[Dictionary] = []
var _canvas: Control


static func attach(router: TapRouter) -> TapRipple:
	var ripple := TapRipple.new()
	ripple.name = "TapRipple"
	router.add_sibling(ripple)
	router.missed.connect(ripple.spawn)
	return ripple


func _ready() -> void:
	layer = 5
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_ripples)
	add_child(_canvas)


func spawn(screen_pos: Vector2) -> void:
	ripples.append({"pos": screen_pos, "born": Time.get_ticks_msec()})
	_canvas.queue_redraw()


func _process(_delta: float) -> void:
	if ripples.is_empty():
		return
	var now := Time.get_ticks_msec()
	ripples = ripples.filter(func(r: Dictionary) -> bool: return now - int(r["born"]) < LIFETIME_MS)
	_canvas.queue_redraw()


func _draw_ripples() -> void:
	var now := Time.get_ticks_msec()
	for r: Dictionary in ripples:
		var t := clampf(float(now - int(r["born"])) / float(LIFETIME_MS), 0.0, 1.0)
		var eased := 1.0 - (1.0 - t) * (1.0 - t)
		var radius := lerpf(START_RADIUS, END_RADIUS, eased)
		var ring := COLOR
		ring.a *= 1.0 - t
		var inner := INNER_COLOR
		inner.a *= 1.0 - t
		_canvas.draw_circle(r["pos"], radius * 0.55, inner)
		_canvas.draw_arc(r["pos"], radius, 0.0, TAU, 40, ring, WIDTH * (1.0 - t * 0.5), true)
