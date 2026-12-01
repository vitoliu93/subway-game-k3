extends Node
## 场景导航。场景 id 对应 res://scenes/<id>/<id>.tscn，并在 scenes.json 登记。

signal navigated(scene_id: String)

const HOME_ID := "hub"

## 真正切场景的函数，参数是场景路径。测试里替换掉，避免卸掉测试运行器。
var changer: Callable
## 当前场景 id 和进场时刻（毫秒），事件日志算停留时间用。
var current := ""
var clock: Callable = Time.get_ticks_msec
var _entered_ms := 0


func _init() -> void:
	changer = _change_scene


func scene_path(scene_id: String) -> String:
	return "res://scenes/%s/%s.tscn" % [scene_id, scene_id]


func go(scene_id: String) -> bool:
	var path := scene_path(scene_id)
	if not ContentDB.scenes.has(scene_id) or not ResourceLoader.exists(path):
		push_error("Nav: unknown scene %s" % scene_id)
		return false
	VoiceQueue.stop()
	if not current.is_empty():
		PlayLog.event(current, "leave", {"secs": "%.1f" % seconds_here(), "to": scene_id})
	PlayLog.event(scene_id, "enter", {"from": current})
	current = scene_id
	_entered_ms = clock.call()
	changer.call(path)
	navigated.emit(scene_id)
	return true


## 主场景自己载入，不经过 go。第一次载入时记启动和进场。
func boot(scene_id: String) -> void:
	if not current.is_empty():
		return
	PlayLog.event("", "app_start", {"latency_ms": "%.1f" % (AudioServer.get_output_latency() * 1000.0)})
	PlayLog.event(scene_id, "enter", {"from": ""})
	current = scene_id
	_entered_ms = clock.call()


## 进当前场景后过了几秒。
func seconds_here() -> float:
	return float(int(clock.call()) - _entered_ms) / 1000.0


func home() -> bool:
	return go(HOME_ID)


func _change_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)
