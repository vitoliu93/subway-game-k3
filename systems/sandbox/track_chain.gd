class_name TrackChain
extends RefCounted
## 列车脚下的路径：一串块上的 route 首尾相接（段）。前面是车走过的段，后面是车头前方按当前块和道岔状态
## 沿端口往前走出来的段。refresh(车头进度) 把车头所在的段及以前锁定，之后的段每次重新走：扳道岔、放块、
## 挪块之后，前方自动重拼，锁定部分的进度不变。前方最多走到 lookahead 长度（环上不会一直走下去）。
## 坐标：网格点减 origin 再乘 unit，放到 x/z 平面（y = 0）。进度 s 用同一单位。

const MAX_STEPS := 64

var board: SandboxBoard
var origin := Vector2.ZERO
var unit := 1.0
var lookahead := 30.0
## 段：{ p: 块的摆放, route, reverse, points: PackedVector3Array, start, length }
var segments: Array[Dictionary] = []
var path := PolyPath.new()


static func create(sandbox_board: SandboxBoard, grid_origin: Vector2, grid_unit: float, ahead: float) -> TrackChain:
	var chain := TrackChain.new()
	chain.board = sandbox_board
	chain.origin = grid_origin
	chain.unit = grid_unit
	chain.lookahead = ahead
	return chain


## 从块 p 的第 route 条线路出发（reverse 时反着走）。
func start(p: Dictionary, route: int, reverse := false) -> void:
	segments.clear()
	_push(p, route, reverse)
	refresh(0.0)


func length() -> float:
	return path.length()


## 车头在 nose_s：它所在的段及以前留下，之后的段按当前底板重新走。
func refresh(nose_s: float) -> void:
	var keep := segments.size()
	for i: int in segments.size():
		if float(segments[i]["start"]) + float(segments[i]["length"]) > nose_s:
			keep = i + 1
			break
	segments.resize(maxi(keep, 1))
	var last: Dictionary = segments[segments.size() - 1]
	var ahead := float(last["start"]) + float(last["length"]) - nose_s
	var placed := board.placements()
	var index := _index_of(placed, last["p"])
	if index >= 0:
		var from := {"index": index, "route": last["route"], "reverse": last["reverse"]}
		for step: Dictionary in TrackKit.walk(placed, from, MAX_STEPS):
			if ahead >= lookahead:
				break
			var seg := _push(placed[int(step["index"])], int(step["route"]), bool(step["reverse"]))
			ahead += float(seg["length"])
	_rebuild_path()


## 把结束在 before 之前的段裁掉。返回裁掉的长度：调用者把列车的 s 减去它。
func trim(before: float) -> float:
	var cut := 0
	while cut < segments.size() - 1 and float(segments[cut]["start"]) + float(segments[cut]["length"]) < before:
		cut += 1
	if cut == 0:
		return 0.0
	var removed := float(segments[cut]["start"])
	segments = segments.slice(cut)
	for seg: Dictionary in segments:
		seg["start"] = float(seg["start"]) - removed
	_rebuild_path()
	return removed


## 和 [from_s, to_s] 有重叠的段的块（去重）。列车压着的块用它算。
func blocks_between(from_s: float, to_s: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for seg: Dictionary in segments:
		var a := float(seg["start"])
		var b := a + float(seg["length"])
		if b > from_s and a < to_s:
			var p: Dictionary = seg["p"]
			var seen := false
			for other: Dictionary in result:
				seen = seen or is_same(other, p)
			if not seen:
				result.append(p)
	return result


## 掉头：只留和 [from_s, to_s] 重叠的段，倒过来接，再往前走。返回 E：旧进度 x 在新路径上是 E - x。
func reverse(from_s: float, to_s: float) -> float:
	var kept: Array[Dictionary] = []
	for seg: Dictionary in segments:
		var a := float(seg["start"])
		if a + float(seg["length"]) > from_s and a < to_s:
			kept.append(seg)
	var last: Dictionary = kept[kept.size() - 1]
	var end := float(last["start"]) + float(last["length"])
	kept.reverse()
	segments.clear()
	for seg: Dictionary in kept:
		_push(seg["p"], int(seg["route"]), not bool(seg["reverse"]), seg["points"])
	refresh(end - from_s)
	return end


## 段的块和走法，按顺序（测试用）。
func steps() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for seg: Dictionary in segments:
		result.append({"p": seg["p"], "route": seg["route"], "reverse": seg["reverse"]})
	return result


## 加一段。flip_points 给出时用它倒过来的点（掉头时块可能已经变了，用当时的形状）。
func _push(p: Dictionary, route: int, reverse: bool, flip_points := PackedVector3Array()) -> Dictionary:
	var pts := PackedVector3Array()
	if flip_points.is_empty():
		for g: Vector2 in TrackKit.route_points(p, route, reverse):
			var v := (g - origin) * unit
			pts.append(Vector3(v.x, 0.0, v.y))
	else:
		pts = flip_points.duplicate()
		pts.reverse()
	var total := 0.0
	for i: int in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var start := 0.0
	if not segments.is_empty():
		var prev: Dictionary = segments[segments.size() - 1]
		start = float(prev["start"]) + float(prev["length"])
	var seg := {"p": p, "route": route, "reverse": reverse, "points": pts, "start": start, "length": total}
	segments.append(seg)
	return seg


func _rebuild_path() -> void:
	var all := PackedVector3Array()
	for seg: Dictionary in segments:
		var pts: PackedVector3Array = seg["points"]
		for i: int in pts.size():
			if i == 0 and not all.is_empty():
				continue
			all.append(pts[i])
	path.set_points(all)


static func _index_of(placed: Array[Dictionary], p: Dictionary) -> int:
	for i: int in placed.size():
		if is_same(placed[i], p):
			return i
	return -1
