class_name LineBuilder
extends RefCounted
## 搭线路的规则。一支笔画一条线，笔用完换下一支。
## 线是空的：从任一站拖到另一站成第一段。线不空：只能从线的两端拖出，接到不在本线上的站。
## 本线连满 per_line 站就算连好。新接的站已经在之前画好的线上，它就成了换乘站。

var stations: PackedStringArray = []
var per_line := 3
var pens := 2
## 画好的线和正在画的线（最后一条）。
var lines: Array[PackedStringArray] = []


static func create(ids: PackedStringArray, stations_per_line: int, pen_count: int) -> LineBuilder:
	var builder := LineBuilder.new()
	builder.stations = ids
	builder.per_line = stations_per_line
	builder.pens = pen_count
	builder.reset()
	return builder


func reset() -> void:
	lines = [PackedStringArray()]


## 正在画的第几支笔。
func pen() -> int:
	return lines.size() - 1


func current() -> PackedStringArray:
	return lines[-1]


func is_line_done() -> bool:
	return current().size() >= per_line


func is_all_done() -> bool:
	return pen() >= pens - 1 and is_line_done()


## 从这一站能不能拖出线段。
func can_start(id: String) -> bool:
	if not stations.has(id) or is_line_done():
		return false
	var line := current()
	return line.is_empty() or id == line[0] or id == line[-1]


func can_connect(from: String, to: String) -> bool:
	return from != to and stations.has(to) and can_start(from) and not current().has(to)


## 接上 from → to。返回 { added, transfers }：transfers 是这一下新变成换乘站的站。
func connect_stations(from: String, to: String) -> Dictionary:
	if not can_connect(from, to):
		return {"added": false, "transfers": PackedStringArray()}
	var before := transfers()
	var line := current()
	if line.is_empty():
		line.append(from)
		line.append(to)
	elif from == line[0]:
		line.insert(0, to)
	else:
		line.append(to)
	lines[-1] = line
	var fresh: PackedStringArray = []
	for id: String in transfers():
		if not before.has(id):
			fresh.append(id)
	return {"added": true, "transfers": fresh}


## 本线连好、列车跑完后换下一支笔。笔用完返回 false。
func next_pen() -> bool:
	if pen() >= pens - 1:
		return false
	lines.append(PackedStringArray())
	return true


## 同属两条以上线的站。
func transfers() -> PackedStringArray:
	var result: PackedStringArray = []
	for id: String in stations:
		var count := 0
		for line: PackedStringArray in lines:
			if line.has(id):
				count += 1
		if count > 1:
			result.append(id)
	return result
