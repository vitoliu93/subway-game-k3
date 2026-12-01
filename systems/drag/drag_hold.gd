class_name DragHold
extends RefCounted
## 一根手指拿着一个东西。按下时 grab，手指移动超过 START_PX 才算拖起来，之前算点按。
## 同时只跟一根手指：别的手指的 move、release 不影响它。数一数和配对共用。

const START_PX := 16.0

var item: Object = null
var finger := -1
var start := Vector2.ZERO
var dragging := false


func grab(what: Object, finger_index: int, pos: Vector2) -> void:
	item = what
	finger = finger_index
	start = pos
	dragging = false


func clear() -> void:
	item = null
	finger = -1
	dragging = false


func is_empty() -> bool:
	return item == null


func owns(finger_index: int) -> bool:
	return item != null and finger == finger_index


func is_dragging() -> bool:
	return item != null and dragging


## 这根手指移到 pos。返回 true 表示东西该跟着手指走。
func move(finger_index: int, pos: Vector2) -> bool:
	if not owns(finger_index):
		return false
	if not dragging and pos.distance_to(start) < START_PX:
		return false
	dragging = true
	return true


## 离 pos 最近、距离不超过 radius 的目标下标；都太远时为 -1。
static func nearest(pos: Vector2, targets: Array[Vector2], radius: float) -> int:
	var best := -1
	var best_d := radius
	for i: int in targets.size():
		var d := pos.distance_to(targets[i])
		if d <= best_d:
			best_d = d
			best = i
	return best
