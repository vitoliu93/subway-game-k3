class_name ConfirmButton
extends Button
## 二次确认按钮：按一次变成「再按一次确认」，WINDOW_MS 内再按才发 confirmed。
## 确认后显示 done_text，过 WINDOW_MS 换回原文字。

signal confirmed

const WINDOW_MS := 3000
const CONFIRM_TEXT := "再按一次确认"

var idle_text := ""
var done_text := ""
var clock: Callable = Time.get_ticks_msec
var _armed_at := -1
var _done_at := -1


func _init(label: String = "", done_label: String = "") -> void:
	idle_text = label
	done_text = done_label
	text = label
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	pressed.connect(press)


func is_armed() -> bool:
	return _armed_at >= 0


func press() -> void:
	var now: int = clock.call()
	if is_armed() and now - _armed_at <= WINDOW_MS:
		_armed_at = -1
		_done_at = now
		text = done_text if not done_text.is_empty() else idle_text
		confirmed.emit()
		return
	_armed_at = now
	_done_at = -1
	text = CONFIRM_TEXT


## 到时间就换回原文字。场景每帧调，测试直接调。
func tick() -> void:
	var now: int = clock.call()
	if is_armed() and now - _armed_at > WINDOW_MS:
		_armed_at = -1
		text = idle_text
	elif _done_at >= 0 and now - _done_at > WINDOW_MS:
		_done_at = -1
		text = idle_text


func _process(_delta: float) -> void:
	tick()
