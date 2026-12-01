extends Node

const CONTENT_DIR := "res://content"

var lines: Dictionary[String, Dictionary] = {}
var vehicles: Dictionary[String, Dictionary] = {}
var hotspots: Dictionary[String, Dictionary] = {}
var scenes: Dictionary[String, Dictionary] = {}
var voice_lines: Dictionary[String, Dictionary] = {}
## 轨道块定义和拼轨关卡。这两张表可以没有（示例数据里没有），缺文件就是空表。
var track_pieces: Dictionary[String, Dictionary] = {}
var puzzles: Dictionary[String, Dictionary] = {}
## 线路图：route 地图和 build 站位。可以没有，缺文件就是空表。
var linemaps: Dictionary[String, Dictionary] = {}
var errors: PackedStringArray = []


func _ready() -> void:
	if not load_dir(CONTENT_DIR):
		for message: String in errors:
			push_error("ContentDB: " + message)


func load_dir(dir_path: String) -> bool:
	lines.clear()
	vehicles.clear()
	hotspots.clear()
	scenes.clear()
	voice_lines.clear()
	track_pieces.clear()
	puzzles.clear()
	linemaps.clear()
	errors.clear()
	_index(_read_array(dir_path.path_join("lines.json")), lines, "lines")
	_index(_read_array(dir_path.path_join("vehicles.json")), vehicles, "vehicles")
	_index(_read_array(dir_path.path_join("hotspots.json")), hotspots, "hotspots")
	_index(_read_array(dir_path.path_join("scenes.json")), scenes, "scenes")
	_index(_read_array(dir_path.path_join("voice_lines.json")), voice_lines, "voice_lines")
	_index(_read_array(dir_path.path_join("track_pieces.json"), true), track_pieces, "track_pieces")
	_index(_read_array(dir_path.path_join("puzzles.json"), true), puzzles, "puzzles")
	_index(_read_array(dir_path.path_join("linemap.json"), true), linemaps, "linemaps")
	return errors.is_empty()


func lines_in_release(release: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for line: Dictionary in lines.values():
		if line.get("release") == release:
			result.append(line)
	return result


## 按表里顺序。
func vehicles_in_release(release: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for vehicle: Dictionary in vehicles.values():
		if vehicle.get("release") == release:
			result.append(vehicle)
	return result


## release 不高于 max_release 的车型，按表里顺序。max_release 为空时返回全部。
func vehicles_up_to(max_release: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for vehicle: Dictionary in vehicles.values():
		if max_release.is_empty() or str(vehicle.get("release", "")) <= max_release:
			result.append(vehicle)
	return result


## 场景可换的车型：和场景同版本、和场景 vehicle_id 同一套热点，按表里顺序。驾驶场景和家长区共用。
func swappable_vehicles(scene_id: String) -> Array[Dictionary]:
	var scene: Dictionary = scenes.get(scene_id, {})
	var base: Dictionary = vehicles.get(str(scene.get("vehicle_id", "")), {})
	var result: Array[Dictionary] = []
	if base.is_empty():
		return result
	for vehicle: Dictionary in vehicles.values():
		if vehicle.get("release") == scene.get("release") and vehicle.get("hotspot_set") == base.get("hotspot_set"):
			result.append(vehicle)
	return result


func hotspots_in_scene(scene_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for hotspot: Dictionary in hotspots.values():
		if hotspot.get("scene") == scene_id:
			result.append(hotspot)
	return result


## 本场景热点加 hotspot_set 那一套车型热点。hotspot_set 为空时只返回本场景热点。
## 场景写了 set_hotspots 时，套里只取列出的那几个。
## 场景写了 hotspot_also（热点 id 到节点路径）时，对应的行带上 also，由 HotspotBinder 绑附加点击区。
func hotspots_for(scene_id: String, hotspot_set: String) -> Array[Dictionary]:
	var result := hotspots_in_scene(scene_id)
	var scene: Dictionary = scenes.get(scene_id, {})
	if not hotspot_set.is_empty():
		var only: Array = scene.get("set_hotspots", [])
		for hotspot: Dictionary in hotspots.values():
			if hotspot.get("set") == hotspot_set and (only.is_empty() or only.has(hotspot["id"])):
				result.append(hotspot)
	var also: Dictionary = scene.get("hotspot_also", {})
	for i: int in result.size():
		if also.has(result[i]["id"]):
			var row := result[i].duplicate()
			row["also"] = also[result[i]["id"]]
			result[i] = row
	return result


## 场景所载车型的 hotspot_set；场景没有 vehicle_id 时为空。
func scene_hotspot_set(scene_id: String) -> String:
	var scene: Dictionary = scenes.get(scene_id, {})
	var vehicle: Dictionary = vehicles.get(str(scene.get("vehicle_id", "")), {})
	return str(vehicle.get("hotspot_set", ""))


func miss_sfx(scene_id: String) -> PackedStringArray:
	var scene: Dictionary = scenes.get(scene_id, {})
	return PackedStringArray(scene.get("miss_sfx", []))


## 场景自动流程用的音效（scenes.json 的 sfx），如站台的进站提示音。没有时为空串。
func scene_sfx(scene_id: String, key: String) -> String:
	var scene: Dictionary = scenes.get(scene_id, {})
	var table: Dictionary = scene.get("sfx", {})
	return str(table.get(key, ""))


## 驾驶场景的车站（scenes.json 的 stations），按表里顺序。没有时为空。
func stations(scene_id: String) -> Array[Dictionary]:
	var scene: Dictionary = scenes.get(scene_id, {})
	var result: Array[Dictionary] = []
	for row: Variant in scene.get("stations", []):
		result.append(row as Dictionary)
	return result


## 场景支持的模式（scenes.json 的 modes）：quiz 找一找，task 小任务。没有时为空。
func scene_modes(scene_id: String) -> PackedStringArray:
	var scene: Dictionary = scenes.get(scene_id, {})
	return PackedStringArray(scene.get("modes", []))


## 场景的小任务（scenes.json 的 tasks）：{ id, icon, on_wrong, steps }。没有时为空。
func tasks(scene_id: String) -> Array[Dictionary]:
	var scene: Dictionary = scenes.get(scene_id, {})
	var result: Array[Dictionary] = []
	for row: Variant in scene.get("tasks", []):
		result.append(row as Dictionary)
	return result


## 小任务的步骤：{ hotspot, action, voice }，按顺序。不给 task_id 时取第一个任务；没有时为空。
func task_steps(scene_id: String, task_id := "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in tasks(scene_id):
		if task_id == "" or str(row["id"]) == task_id:
			for step: Variant in row.get("steps", []):
				result.append(step as Dictionary)
			break
	return result


## linemap.json 里第一行这一种（route 或 build）的数据；没有时为空。
func linemap(kind: String) -> Dictionary:
	for row: Dictionary in linemaps.values():
		if row.get("kind") == kind:
			return row
	return {}


func voice(id: String) -> String:
	var row: Dictionary = voice_lines.get(id, {})
	return str(row.get("voice", ""))


func hub_voice(scene_id: String) -> String:
	return voice("go_" + scene_id)


## 首页入口：带 hub_icon 且 release 不高于 max_release 的场景，按表里顺序。max_release 为空时返回全部。
func hub_entries(max_release: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for scene: Dictionary in scenes.values():
		if scene.has("hub_icon") and (max_release.is_empty() or str(scene.get("release", "")) <= max_release):
			result.append(scene)
	return result


func _read_array(path: String, optional := false) -> Array:
	if not FileAccess.file_exists(path):
		if optional:
			return []
		errors.append("missing file: %s" % path)
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is not Array:
		errors.append("not a JSON array: %s" % path)
		return []
	return data


func _index(items: Array, into: Dictionary[String, Dictionary], table: String) -> void:
	for item: Variant in items:
		if item is not Dictionary or not (item as Dictionary).has("id"):
			errors.append("%s: row without id" % table)
			continue
		var row: Dictionary = item
		var id := str(row["id"])
		if into.has(id):
			errors.append("%s: duplicate id %s" % [table, id])
			continue
		into[id] = row
