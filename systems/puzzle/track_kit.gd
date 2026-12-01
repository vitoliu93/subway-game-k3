class_name TrackKit
extends RefCounted
## 轨道块的网格逻辑：旋转、端口、配对、沿 route 走环、取样点。纯逻辑，不建节点。
## 网格 x 朝右、y 朝屏幕下方。格子 (x, y) 的中心在 (x, y)，端口在格子某条边的中点，朝向是这条边的外法线。
## rot 是俯视顺时针 90° 的次数。一次摆放是 { piece, at, rot, state }：piece 是 track_pieces.json 的一行，
## at 是块的格子 [0,0] 旋转后所在的格子，state 是道岔状态（缺省 0）。
## 道岔：一个端口在两条 route 里（岔尖）。从岔尖进去按 state 选第几条，从别的端口进去只有一条。

const SIDES: PackedStringArray = ["N", "E", "S", "W"]
const SIDE_VEC: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const SAMPLES := 16
const STRAIGHT_EPS := 0.001


static func side_index(side: String) -> int:
	return SIDES.find(side)


static func opposite(side: int) -> int:
	return (side + 2) % 4


static func rotate_cell(c: Vector2i, rot: int) -> Vector2i:
	var r := c
	for i: int in posmod(rot, 4):
		r = Vector2i(-r.y, r.x)
	return r


static func rotate_point(p: Vector2, rot: int) -> Vector2:
	var r := p
	for i: int in posmod(rot, 4):
		r = Vector2(-r.y, r.x)
	return r


static func _cell(value: Variant) -> Vector2i:
	var a: Array = value
	return Vector2i(int(a[0]), int(a[1]))


static func placement(piece: Dictionary, at: Vector2i, rot: int, state := 0) -> Dictionary:
	return {"piece": piece, "at": at, "rot": rot, "state": state}


static func state_of(p: Dictionary) -> int:
	return int(p.get("state", 0))


## 有没有端口同时在两条以上的 route 里。
static func is_switch(piece: Dictionary) -> bool:
	for j: int in (piece["ports"] as Array).size():
		if routes_from(piece, j).size() > 1:
			return true
	return false


## 道岔的岔尖端口；不是道岔时 -1。
static func switch_port(piece: Dictionary) -> int:
	for j: int in (piece["ports"] as Array).size():
		if routes_from(piece, j).size() > 1:
			return j
	return -1


## 摆放后占的格子。
static func cells(p: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for c: Variant in (p["piece"] as Dictionary)["cells"]:
		result.append(rotate_cell(_cell(c), int(p["rot"])) + (p["at"] as Vector2i))
	return result


## 摆放后的端口：{ cell, side }，side 是 SIDES 的下标。
static func ports(p: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rot := int(p["rot"])
	for port: Variant in (p["piece"] as Dictionary)["ports"]:
		var row: Dictionary = port
		var cell := rotate_cell(_cell(row["cell"]), rot) + (p["at"] as Vector2i)
		result.append({"cell": cell, "side": (side_index(str(row["side"])) + rot) % 4})
	return result


## 端口所在边的中点，以半格为单位，整数，好做键。
static func edge_key(cell: Vector2i, side: int) -> Vector2i:
	return cell * 2 + SIDE_VEC[side]


## 未旋转时格子外接框的中心（网格坐标，相对格子 [0,0]）。块的节点原点放在这里。
static func local_center(piece: Dictionary) -> Vector2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c: Variant in piece["cells"]:
		var v := Vector2(_cell(c))
		lo = lo.min(v)
		hi = hi.max(v)
	return (lo + hi) * 0.5


## 未旋转时格子外接框的大小（格）。
static func local_size(piece: Dictionary) -> Vector2i:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := -lo
	for c: Variant in piece["cells"]:
		var v := _cell(c)
		lo = lo.min(v)
		hi = hi.max(v)
	return hi - lo + Vector2i.ONE


## 摆放后外接框的中心（网格坐标）。
static func center(p: Dictionary) -> Vector2:
	return rotate_point(local_center(p["piece"]), int(p["rot"])) + Vector2(p["at"] as Vector2i)


## 未旋转的块上第 route 条线路的取样点（网格坐标，相对格子 [0,0]），从 route 的第一个端口走到第二个。
## 两端沿端口朝向切入，中间是三次贝塞尔：手柄长度取 route 的 bend，不写时按圆弧算（直道退化成直线）。
static func local_route_points(piece: Dictionary, route: int) -> PackedVector2Array:
	var row: Dictionary = (piece["routes"] as Array)[route]
	var ends: Array = row["ports"]
	var a: Dictionary = (piece["ports"] as Array)[int(ends[0])]
	var b: Dictionary = (piece["ports"] as Array)[int(ends[1])]
	var da := Vector2(SIDE_VEC[side_index(str(a["side"]))])
	var db := Vector2(SIDE_VEC[side_index(str(b["side"]))])
	var p0 := Vector2(_cell(a["cell"])) + da * 0.5
	var p3 := Vector2(_cell(b["cell"])) + db * 0.5
	var handle := float(row["bend"]) if row.has("bend") else arc_handle(p0.distance_to(p3), (-da).angle_to(db))
	var p1 := p0 - da * handle
	var p2 := p3 - db * handle
	var result := PackedVector2Array()
	for i: int in SAMPLES + 1:
		var t := float(i) / float(SAMPLES)
		result.append(p0.bezier_interpolate(p1, p2, p3, t))
	return result


## 圆弧的贝塞尔手柄长度：弦长 chord，转角 turn（弧度）。转角为 0 时退化成直线（弦长的 1/3）。
static func arc_handle(chord: float, turn: float) -> float:
	var t := absf(turn)
	if t < STRAIGHT_EPS:
		return chord / 3.0
	return chord * 2.0 / 3.0 * tan(t / 4.0) / sin(t / 2.0)


## 摆放后的取样点（网格坐标）。reverse 时从 route 的第二个端口走到第一个。
static func route_points(p: Dictionary, route: int, reverse := false) -> PackedVector2Array:
	var local := local_route_points(p["piece"], route)
	var result := PackedVector2Array()
	var rot := int(p["rot"])
	var at := Vector2(p["at"] as Vector2i)
	for v: Vector2 in local:
		result.append(rotate_point(v, rot) + at)
	if reverse:
		result.reverse()
	return result


## 沿端口配对走一圈。返回 { closed, steps, open_ports }：
## steps 是走过的块，按走的顺序：{ index, route, reverse }；从第一块的第 0 条 route 正向出发。
## closed：每个端口都有对端、没有格子重叠、走回起点、经过全部块。
static func trace(placements: Array[Dictionary]) -> Dictionary:
	var result := {"closed": false, "steps": [] as Array[Dictionary], "open_ports": 0}
	if placements.is_empty():
		return result
	var overlap := false
	var used_cells: Dictionary[Vector2i, bool] = {}
	for i: int in placements.size():
		for c: Vector2i in cells(placements[i]):
			if used_cells.has(c):
				overlap = true
			used_cells[c] = true
	var linked := links(placements)
	var table: Dictionary[Vector2i, Array] = linked["table"]
	var all_ports: Array = linked["ports"]
	var open_ports := 0
	for i: int in placements.size():
		for j: int in (all_ports[i] as Array).size():
			if _partner(table, all_ports, i, j) == Vector2i(-1, -1):
				open_ports += 1
	result["open_ports"] = open_ports
	var steps: Array[Dictionary] = []
	var visited: Dictionary[int, bool] = {}
	var start_route: Dictionary = ((placements[0]["piece"] as Dictionary)["routes"] as Array)[0]
	var start_entry := int((start_route["ports"] as Array)[0])
	var index := 0
	var route := 0
	var reverse := false
	var closed := false
	for guard: int in placements.size() + 1:
		steps.append({"index": index, "route": route, "reverse": reverse})
		visited[index] = true
		var ends: Array = (((placements[index]["piece"] as Dictionary)["routes"] as Array)[route] as Dictionary)["ports"]
		var exit_port := int(ends[0] if reverse else ends[1])
		var next := _partner(table, all_ports, index, exit_port)
		if next.x < 0:
			break
		if next.x == 0 and next.y == start_entry:
			closed = true
			break
		if visited.has(next.x):
			break
		var found := route_from(placements[next.x]["piece"], next.y, state_of(placements[next.x]))
		if found.x < 0:
			break
		index = next.x
		route = found.x
		reverse = found.y == 1
	result["steps"] = steps
	result["closed"] = closed and not overlap and open_ports == 0 and visited.size() == placements.size()
	return result


## 第 i 块第 j 个端口的对端：(块, 端口)；没有时为 (-1, -1)。对端在同一条边上、朝向相反。
static func _partner(table: Dictionary[Vector2i, Array], all_ports: Array, i: int, j: int) -> Vector2i:
	var port: Dictionary = (all_ports[i] as Array)[j]
	var side := int(port["side"])
	for entry: Vector3i in table.get(edge_key(port["cell"], side), []):
		if entry.x != i and entry.z == opposite(side):
			return Vector2i(entry.x, entry.y)
	return Vector2i(-1, -1)


## 块里从端口 port 进入的 route：(route 下标, 1 表示反向走)；没有时 (-1, 0)。
## 从这个端口进去的 route 不止一条（道岔的岔尖）时，按 state 选第几条。
static func route_from(piece: Dictionary, port: int, state := 0) -> Vector2i:
	var found := routes_from(piece, port)
	return found[posmod(state, found.size())] if not found.is_empty() else Vector2i(-1, 0)


## 从端口 port 进去的全部 route：(route 下标, 1 表示反向走)，按 route 表顺序。
static func routes_from(piece: Dictionary, port: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var routes: Array = piece["routes"]
	for r: int in routes.size():
		var ends: Array = (routes[r] as Dictionary)["ports"]
		if int(ends[0]) == port:
			result.append(Vector2i(r, 0))
		elif int(ends[1]) == port:
			result.append(Vector2i(r, 1))
	return result


## 端口配对表：{ table: 边的键 → [Vector3i(块, 端口, 朝向)], ports: 每块摆放后的端口 }。
static func links(placements: Array[Dictionary]) -> Dictionary:
	var table: Dictionary[Vector2i, Array] = {}
	var all_ports: Array = []
	for i: int in placements.size():
		var list := ports(placements[i])
		all_ports.append(list)
		for j: int in list.size():
			var key := edge_key(list[j]["cell"], int(list[j]["side"]))
			if not table.has(key):
				table[key] = []
			table[key].append(Vector3i(i, j, int(list[j]["side"])))
	return {"table": table, "ports": all_ports}


## 第 i 块第 j 个端口的对端：(块, 端口)；没有时为 (-1, -1)。
static func partner(linked: Dictionary, i: int, j: int) -> Vector2i:
	return _partner(linked["table"], linked["ports"], i, j)


## 第 i 块有几个端口接上了别的块。
static func connected_ports(placements: Array[Dictionary], i: int) -> int:
	var linked := links(placements)
	var count := 0
	for j: int in (linked["ports"][i] as Array).size():
		if partner(linked, i, j).x >= 0:
			count += 1
	return count


## step 这一步走出去的端口。
static func exit_port(p: Dictionary, step: Dictionary) -> int:
	var ends: Array = (((p["piece"] as Dictionary)["routes"] as Array)[int(step["route"])] as Dictionary)["ports"]
	return int(ends[0] if bool(step["reverse"]) else ends[1])


## 从 step 这一步往前走，按端口配对和道岔状态，最多走 max_steps 步。返回之后的各步 { index, route, reverse }，
## 不含 step 本身。走到断头（端口没有对端，或对端块没有从这个端口进去的 route）就停。环上会一直走到步数用完。
static func walk(placements: Array[Dictionary], step: Dictionary, max_steps: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var linked := links(placements)
	var index := int(step["index"])
	var current := step
	for guard: int in max_steps:
		var next := partner(linked, index, exit_port(placements[index], current))
		if next.x < 0:
			break
		var found := route_from(placements[next.x]["piece"], next.y, state_of(placements[next.x]))
		if found.x < 0:
			break
		index = next.x
		current = {"index": index, "route": found.x, "reverse": found.y == 1}
		result.append(current)
	return result


## 闭合环的取样点（网格坐标），接缝处不重复，首点不在末尾再出现。
static func loop_points(placements: Array[Dictionary], steps: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for step: Variant in steps:
		var row: Dictionary = step
		var pts := route_points(placements[int(row["index"])], int(row["route"]), bool(row["reverse"]))
		pts.remove_at(pts.size() - 1)
		result.append_array(pts)
	return result
