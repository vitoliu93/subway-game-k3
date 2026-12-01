class_name LineMap
extends RefCounted
## 线路图的站和线。沿线只能走到相邻站，换线只能在几条线共有的站（换乘站）。
## 坐地铁的地图从 linemap.json 的 route 行读；搭线路时按孩子画好的线现搭。坐标是 1440×1080 设计像素。

## 站：id → { id, name_zh, icon, at: Vector2, card }。
var stations: Dictionary[String, Dictionary] = {}
## 每条线按顺序经过的站。
var lines: Array[PackedStringArray] = []
var colors: Array[Color] = []


## route 行：站、线（线路色取 lines.json）。
static func from_route(row: Dictionary) -> LineMap:
	var map := LineMap.new()
	for st: Variant in row.get("stations", []):
		map.add_station(st as Dictionary)
	for line: Variant in row.get("lines", []):
		var info := line as Dictionary
		map.add_line(PackedStringArray(info["stations"]), line_color(str(info["line_id"])))
	return map


static func line_color(line_id: String) -> Color:
	var line: Dictionary = ContentDB.lines.get(line_id, {})
	return Color.html(str(line.get("color", "#888888")))


## 加一个站。at 可以是 [x, y] 或 Vector2。
func add_station(row: Dictionary) -> void:
	var st := row.duplicate()
	var at: Variant = row.get("at", Vector2.ZERO)
	st["at"] = at if at is Vector2 else Vector2(float(at[0]), float(at[1]))
	stations[str(row["id"])] = st


func add_line(ids: PackedStringArray, color: Color) -> void:
	lines.append(ids)
	colors.append(color)


func at(id: String) -> Vector2:
	return stations[id]["at"]


func lines_at(id: String) -> Array[int]:
	var result: Array[int] = []
	for i: int in lines.size():
		if lines[i].has(id):
			result.append(i)
	return result


func is_transfer(id: String) -> bool:
	return lines_at(id).size() > 1


func transfers() -> PackedStringArray:
	var result: PackedStringArray = []
	for id: String in stations:
		if is_transfer(id):
			result.append(id)
	return result


func index_on(line: int, id: String) -> int:
	return lines[line].find(id)


func is_adjacent(line: int, a: String, b: String) -> bool:
	var i := index_on(line, a)
	var k := index_on(line, b)
	return i >= 0 and k >= 0 and absi(i - k) == 1


## 线上第 i 站到第 i+1 站这一段的中点和方向。
func section_points(line: int, section: int) -> PackedVector2Array:
	return PackedVector2Array([at(lines[line][section]), at(lines[line][section + 1])])


## 线上按站序号算的位置：1.5 是第 1、2 站中间。
func point_on(line: int, pos: float) -> Vector2:
	var ids := lines[line]
	var i := clampi(floori(pos), 0, ids.size() - 1)
	var k := mini(i + 1, ids.size() - 1)
	return at(ids[i]).lerp(at(ids[k]), clampf(pos - i, 0.0, 1.0))


## 线上 pos 处的前进方向（站序号增大的方向），单位向量。
func direction_on(line: int, pos: float) -> Vector2:
	var ids := lines[line]
	var i := clampi(floori(pos), 0, ids.size() - 2)
	return (at(ids[i + 1]) - at(ids[i])).normalized()


## 从 line 线上的 from 站（line 为 -1 时任一条线）到 to 站的最短走法：
## [{ line, station }]，相邻两项要么同线相邻站（坐一站），要么同站换线（换乘）。走不到时为空。
## 坐一站算 1 步，换乘不算步数。
func path(line: int, from: String, to: String) -> Array[Dictionary]:
	var dist: Dictionary = {}
	var came: Dictionary = {}
	var queue: Array[Dictionary] = []
	for i: int in lines_at(from):
		if line < 0 or i == line:
			var s := {"line": i, "station": from}
			dist[_key(s)] = 0
			came[_key(s)] = {}
			queue.append(s)
	while not queue.is_empty():
		var cur: Dictionary = queue.pop_front()
		if cur["station"] == to:
			var result: Array[Dictionary] = []
			var step: Dictionary = cur
			while not step.is_empty():
				result.push_front(step)
				step = came[_key(step)]
			return result
		var d: int = dist[_key(cur)]
		var ids := lines[int(cur["line"])]
		var here := ids.find(str(cur["station"]))
		var moves: Array[Dictionary] = []
		for other: int in lines_at(str(cur["station"])):
			moves.append({"line": other, "station": cur["station"], "cost": 0})
		for k: int in [here - 1, here + 1]:
			if k >= 0 and k < ids.size():
				moves.append({"line": cur["line"], "station": ids[k], "cost": 1})
		for m: Dictionary in moves:
			var next := {"line": m["line"], "station": m["station"]}
			var nd := d + int(m["cost"])
			if dist.has(_key(next)) and int(dist[_key(next)]) <= nd:
				continue
			dist[_key(next)] = nd
			came[_key(next)] = cur
			if int(m["cost"]) == 0:
				queue.push_front(next)
			else:
				queue.push_back(next)
	return []


func _key(state: Dictionary) -> String:
	return "%d:%s" % [int(state["line"]), state["station"]]
