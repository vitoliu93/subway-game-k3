class_name MatchRounds
extends RefCounted
## 配对每轮挑哪几条线路。可选线路：内容范围内、有线路号、有一辆非 APM 车型（取表里第一辆）。
## 前 far_rounds 轮要求两两颜色距离不小于 far_gap，挑不出时退回随机；之后随机挑，可能挑到相近色。

const PAIRS := 3
const FAR_TRIES := 40

## 可选线路：{ line, vehicle }，按线路表顺序。
var pool: Array[Dictionary] = []
var far_rounds := 0
var far_gap := 0.0
var rng := RandomNumberGenerator.new()


static func from_scene(scene_id: String, max_release: String) -> MatchRounds:
	var rounds := MatchRounds.new()
	var pick: Dictionary = (ContentDB.scenes[scene_id] as Dictionary).get("pick", {})
	rounds.far_rounds = int(pick.get("far_rounds", 0))
	rounds.far_gap = float(pick.get("far_gap", 0.0))
	rounds.pool = pool_for(max_release)
	return rounds


static func pool_for(max_release: String) -> Array[Dictionary]:
	var by_line: Dictionary[String, Dictionary] = {}
	for vehicle: Dictionary in ContentDB.vehicles_up_to(max_release):
		var line_id := str(vehicle["line_id"])
		if by_line.has(line_id) or str(vehicle["car_type"]) == "APM":
			continue
		by_line[line_id] = vehicle
	var result: Array[Dictionary] = []
	for line: Dictionary in ContentDB.lines.values():
		var id := str(line["id"])
		if line["number"] != null and by_line.has(id):
			result.append({"line": line, "vehicle": by_line[id]})
	return result


static func color_gap(a: Dictionary, b: Dictionary) -> float:
	var ca := Color.html(str(a["line"]["color"]))
	var cb := Color.html(str(b["line"]["color"]))
	return Vector3(ca.r - cb.r, ca.g - cb.g, ca.b - cb.b).length()


static func min_gap(picked: Array[Dictionary]) -> float:
	var gap := INF
	for i: int in picked.size():
		for j: int in range(i + 1, picked.size()):
			gap = minf(gap, color_gap(picked[i], picked[j]))
	return gap


func wants_far(round_index: int) -> bool:
	return round_index < far_rounds


## 第 round_index 轮的 PAIRS 条线路，互不重复。
func pick(round_index: int) -> Array[Dictionary]:
	if not wants_far(round_index):
		return _random()
	for t: int in FAR_TRIES:
		var picked := _greedy_far()
		if picked.size() == mini(PAIRS, pool.size()):
			return picked
	return _random()


func _random() -> Array[Dictionary]:
	var order := _shuffled()
	return order.slice(0, mini(PAIRS, order.size()))


func _greedy_far() -> Array[Dictionary]:
	var picked: Array[Dictionary] = []
	for entry: Dictionary in _shuffled():
		var ok := true
		for other: Dictionary in picked:
			if color_gap(entry, other) < far_gap:
				ok = false
				break
		if ok:
			picked.append(entry)
			if picked.size() == PAIRS:
				break
	return picked


func _shuffled() -> Array[Dictionary]:
	var order := pool.duplicate()
	for i: int in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Dictionary = order[i]
		order[i] = order[j]
		order[j] = tmp
	return order


## 打乱 0..n-1，右边车头的顺序用。保证不和左边牌子完全对齐（n > 1 时）。
func order(n: int) -> Array[int]:
	var result: Array[int] = []
	for i: int in n:
		result.append(i)
	if n < 2:
		return result
	while true:
		for i: int in range(n - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := result[i]
			result[i] = result[j]
			result[j] = tmp
		var same := true
		for i: int in n:
			if result[i] != i:
				same = false
				break
		if not same:
			break
	return result
