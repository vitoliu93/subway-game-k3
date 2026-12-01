extends Node

const SAVE_PATH := "user://save.cfg"
## 内容范围：首页入口和图鉴车型只取 release 不高于它的内容（v1、v2）。空串表示全部。
const CONTENT_RELEASE_KEY := "content_release"

var save_path := SAVE_PATH
var _config := ConfigFile.new()


func _ready() -> void:
	_config.load(save_path)
	Volume.apply_saved()


## 换存档文件并重新读取。测试和截图脚本用它避开真实存档。
func use_path(path: String) -> void:
	save_path = path
	_config = ConfigFile.new()
	_config.load(save_path)


func get_setting(key: String, default_value: Variant = null) -> Variant:
	return _config.get_value("settings", key, default_value)


func set_setting(key: String, value: Variant) -> void:
	_config.set_value("settings", key, value)
	_config.save(save_path)


func content_release() -> String:
	return str(get_setting(CONTENT_RELEASE_KEY, ""))


func is_seen(vehicle_id: String) -> bool:
	return _config.get_value("museum_seen", vehicle_id, false)


func mark_seen(vehicle_id: String) -> void:
	_config.set_value("museum_seen", vehicle_id, true)
	_config.save(save_path)


func clear_seen() -> void:
	if _config.has_section("museum_seen"):
		_config.erase_section("museum_seen")
	_config.save(save_path)
