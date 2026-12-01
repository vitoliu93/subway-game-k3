class_name CountRounds
extends RefCounted
## 数一数的难度表（scenes.json 的 rounds）。每行 { board: [最少, 最多], alight: [最少, 最多] }。
## 第 n 轮取第 n 行，超出用最后一行。随机数用 rng，测试里设 seed。
## 提问难度在 count 行的 ask：show_after_recount 重数后上方数字留着，min_gap 干扰项离答案至少多远，
## first_try_advance 只有第一次就答对才升一轮。没写 ask 时：数字藏起来、干扰项取最近的数、每轮都升。

const MAX_COUNT := 10
const CHOICES := 3

var rows: Array[Dictionary] = []
var show_after_recount := false
var min_gap := 1
var first_try_advance := false
var rng := RandomNumberGenerator.new()


static func from_scene(scene_id: String) -> CountRounds:
	var result := CountRounds.new()
	var scene: Dictionary = ContentDB.scenes.get(scene_id, {})
	for row: Variant in scene.get("rounds", []):
		result.rows.append(row as Dictionary)
	var ask: Dictionary = scene.get("ask", {})
	result.show_after_recount = bool(ask.get("show_after_recount", false))
	result.min_gap = int(ask.get("min_gap", 1))
	result.first_try_advance = bool(ask.get("first_try_advance", false))
	return result


func row(round_index: int) -> Dictionary:
	if rows.is_empty():
		return {"board": [1, 1], "alight": [0, 0]}
	return rows[clampi(round_index, 0, rows.size() - 1)]


func board_count(round_index: int) -> int:
	return clampi(_pick(row(round_index)["board"]), 1, MAX_COUNT)


func alight_count(round_index: int) -> int:
	return clampi(_pick(row(round_index)["alight"]), 0, MAX_COUNT)


## 下一轮的轮次：开了 first_try_advance 时，没有第一次就答对就留在这一轮。
func next_round(index: int, first_try_right: bool) -> int:
	return index + 1 if first_try_right or not first_try_advance else index


## 3 个数字选项：答案和离它至少 min_gap 的最近两个数，都在 1..MAX_COUNT 内，顺序打乱。
func choices(answer: int) -> Array[int]:
	var result: Array[int] = [answer]
	var step := min_gap
	while result.size() < CHOICES and step < MAX_COUNT:
		for n: int in [answer - step, answer + step]:
			if n >= 1 and n <= MAX_COUNT and result.size() < CHOICES:
				result.append(n)
		step += 1
	for i: int in range(result.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var swap := result[i]
		result[i] = result[k]
		result[k] = swap
	return result


func _pick(bounds: Array) -> int:
	return rng.randi_range(int(bounds[0]), int(bounds[1]))
