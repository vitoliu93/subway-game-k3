class_name HintRing
extends CanvasLayer
## 提示光圈：画在热点外面的黄圈，每帧跟住热点在屏幕上的位置（车上的部件也跟得住）。
## 慢闪：小任务的下一步一直慢慢呼吸。快闪：提示时闪三下后消失。热点不在时不画。

const SLOW_PERIOD := 1.4
const FLASH_TIME := 1.2
const FLASH_PULSES := 3
const MIN_RADIUS := 70.0
const MAX_RADIUS := 140.0
const WIDTH := 12.0
const COLOR := Geo.SAFETY
const OUTLINE := Geo.WHITE

var loop_id := ""
var flash_id := ""
var _router: TapRouter
var _clock := 0.0
var _flash_left := 0.0
var _canvas: Control


static func attach(scene_root: Node, router: TapRouter) -> HintRing:
	var ring := HintRing.new()
	ring.name = "HintRing"
	ring._router = router
	scene_root.add_child(ring)
	return ring


func _ready() -> void:
	layer = 6
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_ring)
	add_child(_canvas)


func _process(delta: float) -> void:
	advance(delta)


## 慢闪跟住这个热点，直到 clear()。
func show_loop(id: String) -> void:
	loop_id = id
	_clock = 0.0
	_canvas.queue_redraw()


## 快闪三下。
func flash(id: String) -> void:
	flash_id = id
	_flash_left = FLASH_TIME
	_canvas.queue_redraw()


func clear() -> void:
	loop_id = ""
	flash_id = ""
	_flash_left = 0.0
	_canvas.queue_redraw()


func is_showing() -> bool:
	return not loop_id.is_empty() or not flash_id.is_empty()


func advance(delta: float) -> void:
	_clock += delta
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			flash_id = ""
	if is_showing():
		_canvas.queue_redraw()


## 热点在屏幕上的圆心、半径和投影矩形。热点不在时返回 null。
func circle_of(id: String) -> Variant:
	var hotspot := _router.hotspot(id) if _router != null else null
	var camera := get_viewport().get_camera_3d()
	if hotspot == null or camera == null:
		return null
	var rect := hotspot.screen_rect(camera)
	var radius := clampf(maxf(rect.size.x, rect.size.y) * 0.5, MIN_RADIUS, MAX_RADIUS)
	var at := _router.aim(id)
	if at == Vector2.INF:
		at = camera.unproject_position(hotspot.center())
	return [at, radius, rect]


func _draw_ring() -> void:
	if not loop_id.is_empty():
		var breathe := 0.5 + 0.5 * sin(_clock * TAU / SLOW_PERIOD)
		_draw_one(loop_id, lerpf(0.45, 1.0, breathe), lerpf(1.0, 1.12, breathe))
	if not flash_id.is_empty():
		var t := 1.0 - _flash_left / FLASH_TIME
		var on := 0.5 + 0.5 * cos(t * TAU * FLASH_PULSES)
		_draw_one(flash_id, on, 1.0 + 0.15 * (1.0 - on))


func _draw_one(id: String, alpha: float, grow: float) -> void:
	var circle: Variant = circle_of(id)
	if circle == null:
		return
	var center: Vector2 = circle[0]
	var radius: float = float(circle[1]) * grow
	var outline := OUTLINE
	outline.a = alpha
	var ring := COLOR
	ring.a = alpha
	_canvas.draw_arc(center, radius, 0.0, TAU, 64, outline, WIDTH + 8.0, true)
	_canvas.draw_arc(center, radius, 0.0, TAU, 64, ring, WIDTH, true)
