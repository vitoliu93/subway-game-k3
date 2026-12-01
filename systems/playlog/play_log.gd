class_name PlayLog
extends RefCounted
## 事件日志：进出场景、回首页、翻页、答题、拖放松手、驾驶开门等，每个事件一行 CSV。字段见 docs/plans/playlog.md。

const CSV_HEADER := "unix_time,scene,event,detail"
const LOG_PATH := "user://play_log.csv"

## 写到这里。GUT 的 tests/pre_run_hook.gd 和冒烟脚本换成专用文件。
static var path := LOG_PATH


## detail 的键值写成 `键=值;键=值`。值里的逗号、分号、换行换成空格。
static func event(scene: String, name: String, detail := {}) -> void:
	var parts: PackedStringArray = []
	for key: Variant in detail:
		parts.append("%s=%s" % [key, _clean(str(detail[key]))])
	var line := "%.3f,%s,%s,%s" % [Time.get_unix_time_from_system(), _clean(scene), name, ";".join(parts)]
	var exists := FileAccess.file_exists(path)
	if exists:
		var head := FileAccess.open(path, FileAccess.READ)
		if head != null and head.get_line() != CSV_HEADER:
			head.close()
			var abs_path := ProjectSettings.globalize_path(path)
			DirAccess.rename_absolute(abs_path, abs_path + ".old")
			exists = false
	var file := FileAccess.open(path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if file == null:
		push_warning("PlayLog: cannot open %s" % path)
		return
	if exists:
		file.seek_end()
	else:
		file.store_line(CSV_HEADER)
	file.store_line(line)


## 节点所在场景的 id：往上找第一个有 scene_file_path 的节点，取文件名。
static func scene_of(node: Node) -> String:
	var current := node
	while current != null:
		if not current.scene_file_path.is_empty():
			return current.scene_file_path.get_file().get_basename()
		current = current.get_parent()
	return ""


## 读出全部事件：{ time, scene, event, detail: { 键: 值 } }。
static func read(log_path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not FileAccess.file_exists(log_path):
		return rows
	for line: String in FileAccess.get_file_as_string(log_path).split("\n", false):
		var cells := line.split(",")
		if line == CSV_HEADER or cells.size() != 4:
			continue
		var detail := {}
		for pair: String in cells[3].split(";", false):
			var kv := pair.split("=", true, 1)
			detail[kv[0]] = kv[1] if kv.size() > 1 else ""
		rows.append({"time": cells[0].to_float(), "scene": cells[1], "event": cells[2], "detail": detail})
	return rows


## 当前日志里最后一个名为 name 的事件；没有时为空字典。
static func last(name: String) -> Dictionary:
	var rows := read(path)
	for i: int in range(rows.size() - 1, -1, -1):
		if rows[i]["event"] == name:
			return rows[i]
	return {}


static func clear(log_path: String) -> void:
	if FileAccess.file_exists(log_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(log_path))


static func _clean(value: String) -> String:
	return value.replace(",", " ").replace(";", " ").replace("\n", " ")
