class_name TouchLog
extends CanvasLayer
## 触点日志：每次点击记一行 CSV（时间、位置、命中热点、最近热点、到它中心的像素、场景、手指、到它点击区边缘的像素），
## 用于校准热区大小。最近热点按点击区投影框的边缘算，见 TapRouter.nearest。
## 开发版可显示触点：绿点为命中，红点为未命中。桌面按 F2 切换，设置存在 SaveStore。

const SETTING_KEY := "show_touches"
const TOGGLE_KEY := KEY_F2
const DOT_RADIUS := 26.0
const DOT_LIFETIME_MS := 1500
const HIT_COLOR := Color(0.2, 0.8, 0.3, 0.7)
const MISS_COLOR := Color(0.95, 0.25, 0.2, 0.7)
const CSV_HEADER := "unix_time,x,y,hit_id,nearest_id,nearest_px,scene,finger,edge_px"
const COLUMNS := 9
## 没点中、落点离最近热点点击区边缘不超过这么多像素，算近失。
const NEAR_MISS_PX := 40.0
const LOG_PATH := "user://touch_log.csv"

## 新建的 TouchLog 写到这里。GUT 的 tests/pre_run_hook.gd 把它换成测试专用文件。
static var default_log_path := LOG_PATH

var log_path := default_log_path
var scene_id := ""
var entries: Array[Dictionary] = []
var _dots: Array[Dictionary] = []
var _canvas: Control


func _ready() -> void:
	layer = 100
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_dots)
	add_child(_canvas)
	visible = shown()


## 是否显示触点。没设过时开发版显示，正式版不显示。
static func shown() -> bool:
	return bool(SaveStore.get_setting(SETTING_KEY, OS.is_debug_build()))


## 加进场景并接上 router，场景 id 取 router 的。
static func add_to(scene: Node, router: TapRouter) -> TouchLog:
	var touch_log := TouchLog.new()
	touch_log.name = "TouchLog"
	scene.add_child(touch_log)
	touch_log.attach(router)
	return touch_log


## 日志里的行，每行拆成单元格。表头不对、列数不对的行跳过。scene 不为空时只取这个场景的行。
static func read_rows(path: String, scene := "") -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	if not FileAccess.file_exists(path):
		return rows
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		var cells := line.split(",")
		if line == CSV_HEADER or cells.size() != COLUMNS:
			continue
		if scene.is_empty() or cells[6] == scene:
			rows.append(cells)
	return rows


## 某场景最近 last_n 次点击的统计（scene 为空时不分场景）：count 次数，hits 命中数，hit_rate 命中率（0–1），
## misses 未命中数，near_misses 近失数（边缘距离不超过 NEAR_MISS_PX），miss_median_edge_px 未命中点离最近点击区边缘的中位像素。
## 场景里没有热点时距离是 inf，不计入距离。没有数据时比率和距离为 -1。
static func stats(path: String, last_n: int, scene := "") -> Dictionary:
	var rows := read_rows(path, scene)
	if rows.size() > last_n:
		rows = rows.slice(rows.size() - last_n)
	var hits := 0
	var near := 0
	var distances: Array[float] = []
	for cells: PackedStringArray in rows:
		if not cells[3].is_empty():
			hits += 1
			continue
		var px := cells[8].to_float()
		if cells[8].is_valid_float() and is_finite(px):
			distances.append(px)
			if px <= NEAR_MISS_PX:
				near += 1
	distances.sort()
	var median := -1.0
	if not distances.is_empty():
		var mid := distances.size() / 2
		median = distances[mid] if distances.size() % 2 == 1 else (distances[mid - 1] + distances[mid]) * 0.5
	return {
		"count": rows.size(),
		"hits": hits,
		"hit_rate": float(hits) / rows.size() if not rows.is_empty() else -1.0,
		"misses": rows.size() - hits,
		"near_misses": near,
		"miss_median_edge_px": median,
	}


## 日志里出现过的场景，按第一次出现的顺序。
static func scenes_in(path: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for cells: PackedStringArray in read_rows(path):
		if not found.has(cells[6]):
			found.append(cells[6])
	return found


static func clear(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func attach(router: TapRouter) -> void:
	scene_id = router.scene_id()
	router.tap_resolved.connect(_on_tap_resolved)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == TOGGLE_KEY:
		visible = not visible
		SaveStore.set_setting(SETTING_KEY, visible)


func _process(_delta: float) -> void:
	if _dots.is_empty():
		return
	var now := Time.get_ticks_msec()
	_dots = _dots.filter(func(dot: Dictionary) -> bool: return now - int(dot["born"]) < DOT_LIFETIME_MS)
	_canvas.queue_redraw()


func _on_tap_resolved(screen_pos: Vector2, hit_id: String, nearest_id: String, nearest_px: float, finger: int, edge_px: float) -> void:
	var entry := {
		"unix_time": Time.get_unix_time_from_system(),
		"pos": screen_pos,
		"hit_id": hit_id,
		"nearest_id": nearest_id,
		"nearest_px": nearest_px,
		"scene": scene_id,
		"finger": finger,
		"edge_px": edge_px,
	}
	entries.append(entry)
	_append_csv(entry)
	_dots.append({"pos": screen_pos, "hit": not hit_id.is_empty(), "born": Time.get_ticks_msec()})
	_canvas.queue_redraw()


## 旧格式的日志（表头不同）改名成 <文件>.old，新开一个文件。
func _append_csv(entry: Dictionary) -> void:
	var exists := FileAccess.file_exists(log_path)
	if exists:
		var head := FileAccess.open(log_path, FileAccess.READ)
		if head != null and head.get_line() != CSV_HEADER:
			head.close()
			var abs_path := ProjectSettings.globalize_path(log_path)
			DirAccess.rename_absolute(abs_path, abs_path + ".old")
			exists = false
	var file := FileAccess.open(log_path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if file == null:
		push_warning("TouchLog: cannot open %s" % log_path)
		return
	if exists:
		file.seek_end()
	else:
		file.store_line(CSV_HEADER)
	var pos: Vector2 = entry["pos"]
	file.store_line("%.3f,%.1f,%.1f,%s,%s,%.1f,%s,%d,%.1f" % [entry["unix_time"], pos.x, pos.y, entry["hit_id"], entry["nearest_id"],
		entry["nearest_px"], entry["scene"], entry["finger"], entry["edge_px"]])


func _draw_dots() -> void:
	var now := Time.get_ticks_msec()
	for dot: Dictionary in _dots:
		var fade := 1.0 - float(now - int(dot["born"])) / float(DOT_LIFETIME_MS)
		var color: Color = HIT_COLOR if dot["hit"] else MISS_COLOR
		color.a *= clampf(fade, 0.0, 1.0)
		_canvas.draw_circle(dot["pos"], DOT_RADIUS, color)
