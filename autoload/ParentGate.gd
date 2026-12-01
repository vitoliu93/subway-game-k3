extends CanvasLayer
## 家长手势：左上角两根手指同时按住 HOLD_MS 不动，进入家长区。孩子做不出这个手势。
## 手势区里的触摸一律吞掉，场景热点收不到。任一根手指松开、移出手势区或挪动太远就取消。
## 按住期间角上画一个慢慢填满的细圆环，不出声。
## 开发版桌面平台另有键盘捷径：按住 P 键 HOLD_MS。鼠标只能模拟一根手指。

signal opened

const TARGET_SCENE := "parent"
## 只看右边界和下边界：画面按 4:3 留黑边时，贴着屏幕角的手指换算后坐标是负的，也算在区内。
## 首页入口和图鉴第一辆车的点击区离手势区很近，tests/unit/test_parent.gd 断言区内点不中热点。
const ZONE := Rect2(0.0, 0.0, 220.0, 220.0)
const FINGERS := 2
const HOLD_MS := 3000
const MOVE_TOLERANCE := 60.0
const DEBUG_KEY := KEY_P
const RING_CENTER := Vector2(110.0, 110.0)
const RING_RADIUS := 80.0
const RING_WIDTH := 6.0
const RING_COLOR := Color(1.0, 1.0, 1.0, 0.85)
const RING_TRACK := Color(0.0, 0.0, 0.0, 0.2)

var clock: Callable = Time.get_ticks_msec
var debug_key_enabled := OS.is_debug_build() and OS.has_feature("pc")
## 手势区里按下、还在算数的手指：序号到按下位置。
var _fingers: Dictionary[int, Vector2] = {}
## 在手势区按下、后来移出或挪远的手指。松开前它的事件照样吞掉。
var _strays: Dictionary[int, bool] = {}
var _touch_since := -1
var _key_since := -1
var _ring: Control


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ring = Control.new()
	_ring.name = "Ring"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.draw.connect(_draw_ring)
	add_child(_ring)


static func in_zone(pos: Vector2) -> bool:
	return pos.x < ZONE.end.x and pos.y < ZONE.end.y


func is_holding() -> bool:
	return _touch_since >= 0 or _key_since >= 0


## 0 到 1，没按住时为 0。
func progress() -> float:
	var since := _touch_since if _touch_since >= 0 else _key_since
	if since < 0:
		return 0.0
	return clampf(float(int(clock.call()) - since) / float(HOLD_MS), 0.0, 1.0)


## 清掉所有手指和计时。测试用。
func reset() -> void:
	_fingers.clear()
	_strays.clear()
	_touch_since = -1
	_key_since = -1
	_ring.queue_redraw()


func _input(event: InputEvent) -> void:
	if handle(event):
		get_viewport().set_input_as_handled()


## 处理一个事件，返回是否吞掉。坐标按 1440×1080 视口计。
func handle(event: InputEvent) -> bool:
	var touch := event as InputEventScreenTouch
	if touch != null:
		return _on_touch(touch)
	var drag := event as InputEventScreenDrag
	if drag != null:
		return _on_drag(drag)
	var key := event as InputEventKey
	if key != null and key.keycode == DEBUG_KEY and debug_key_enabled:
		if key.pressed and _key_since < 0:
			_key_since = clock.call()
		elif not key.pressed:
			_key_since = -1
		_ring.queue_redraw()
		return true
	return false


## 到时间就进家长区。每帧调，测试直接调。
func tick() -> void:
	var now: int = clock.call()
	var due := (_touch_since >= 0 and now - _touch_since >= HOLD_MS) or (_key_since >= 0 and now - _key_since >= HOLD_MS)
	if not due:
		return
	_touch_since = -1
	_key_since = -1
	_ring.queue_redraw()
	if _in_parent():
		return
	opened.emit()
	PlayLog.event(Nav.current, "parent_open")
	Nav.go(TARGET_SCENE)


func _process(_delta: float) -> void:
	if is_holding():
		_ring.queue_redraw()
	tick()


func _on_touch(touch: InputEventScreenTouch) -> bool:
	if touch.pressed:
		if not in_zone(touch.position):
			return false
		_fingers[touch.index] = touch.position
		_update_hold()
		return true
	if _strays.erase(touch.index):
		return true
	if _fingers.erase(touch.index):
		_update_hold()
		return true
	return false


func _on_drag(drag: InputEventScreenDrag) -> bool:
	if _strays.has(drag.index):
		return true
	if not _fingers.has(drag.index):
		return false
	if not in_zone(drag.position) or drag.position.distance_to(_fingers[drag.index]) > MOVE_TOLERANCE:
		_fingers.erase(drag.index)
		_strays[drag.index] = true
		_update_hold()
	return true


func _update_hold() -> void:
	if _fingers.size() != FINGERS:
		_touch_since = -1
	elif _touch_since < 0:
		_touch_since = clock.call()
	_ring.queue_redraw()


func _in_parent() -> bool:
	var current := get_tree().current_scene
	return current != null and current.scene_file_path == Nav.scene_path(TARGET_SCENE)


func _draw_ring() -> void:
	if not is_holding():
		return
	var start := -PI * 0.5
	_ring.draw_arc(RING_CENTER, RING_RADIUS, 0.0, TAU, 64, RING_TRACK, RING_WIDTH, true)
	_ring.draw_arc(RING_CENTER, RING_RADIUS, start, start + TAU * progress(), 64, RING_COLOR, RING_WIDTH, true)
