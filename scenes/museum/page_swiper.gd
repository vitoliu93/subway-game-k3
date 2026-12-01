class_name PageSwiper
extends Node
## 水平拖动翻页。只跟第一根手指，在 _input 里读触摸和拖动，不吞事件，也不经过 TapRouter 的去抖。
## 拖动超过 START_PX 后发 dragged(dx)；松手时发 released(dx)。没拖起来的松手不发。

signal dragged(dx: float)
signal released(dx: float)
signal started

const START_PX := 24.0
const NO_FINGER := -1
## 手势被放掉：等这根手指松开前，不跟任何手指。
const CANCELLED := -2

var _finger := NO_FINGER
var _start := Vector2.ZERO
var _dragging := false


func is_dragging() -> bool:
	return _dragging


## 放掉当前手指，这次手势不再发信号（手指按在箭头上时用）。
func cancel() -> void:
	_finger = CANCELLED
	_dragging = false


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed and _finger == NO_FINGER:
			_finger = touch.index
			_start = touch.position
			_dragging = false
		elif not touch.pressed and (touch.index == _finger or _finger == CANCELLED):
			_finger = NO_FINGER
			if _dragging:
				_dragging = false
				released.emit(touch.position.x - _start.x)
		return
	var drag := event as InputEventScreenDrag
	if drag == null or drag.index != _finger:
		return
	var dx := drag.position.x - _start.x
	if not _dragging and absf(dx) >= START_PX:
		_dragging = true
		started.emit()
	if _dragging:
		dragged.emit(dx)
