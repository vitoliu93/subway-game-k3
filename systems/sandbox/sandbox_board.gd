class_name SandboxBoard
extends RefCounted
## 沙盒底板：w × h 格，上面摆着块。每块是 TrackKit 的摆放 { piece, at, rot, state }，另加 fixed（车库）。
## 纯逻辑：放得下吗、点按旋转转到哪、道岔放下时朝哪。块的身份按字典引用比（is_same）。

var size := Vector2i(6, 4)
var blocks: Array[Dictionary] = []


static func create(board_size: Vector2i) -> SandboxBoard:
	var board := SandboxBoard.new()
	board.size = board_size
	return board


func inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


## 盖住这一格的块；没有时为空字典。
func occupant(cell: Vector2i) -> Dictionary:
	for p: Dictionary in blocks:
		if TrackKit.cells(p).has(cell):
			return p
	return {}


## 块按 at、rot 放下时，格子都在底板里、不压别的块（ignore 那块不算）。
func fits(piece: Dictionary, at: Vector2i, rot: int, ignore: Dictionary = {}) -> bool:
	for cell: Vector2i in TrackKit.cells(TrackKit.placement(piece, at, rot)):
		if not inside(cell):
			return false
		var other := occupant(cell)
		if not other.is_empty() and not is_same(other, ignore):
			return false
	return true


func add(piece: Dictionary, at: Vector2i, rot: int, state := 0) -> Dictionary:
	var p := TrackKit.placement(piece, at, rot, state)
	p["fixed"] = false
	blocks.append(p)
	return p


func remove(p: Dictionary) -> void:
	for i: int in blocks.size():
		if is_same(blocks[i], p):
			blocks.remove_at(i)
			return


func has(p: Dictionary) -> bool:
	for other: Dictionary in blocks:
		if is_same(other, p):
			return true
	return false


## 块能放下的全部 at（按行扫）。
func free_anchors(piece: Dictionary, rot: int, ignore: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y: int in range(-1, size.y + 1):
		for x: int in range(-1, size.x + 1):
			if fits(piece, Vector2i(x, y), rot, ignore):
				result.append(Vector2i(x, y))
	return result


## 点按旋转：顺时针转 90°，转不下就再转 90°，直到转回原样。多格块绕着自己原来占的格子找能放下的 at。
## 返回 { at, rot }；哪个方向都放不下时为空字典。
func turned(p: Dictionary) -> Dictionary:
	var piece: Dictionary = p["piece"]
	var old_cells := TrackKit.cells(p)
	for k: int in range(1, 4):
		var rot := (int(p["rot"]) + k) % 4
		var tried: Array[Vector2i] = []
		var options: Array[Vector2i] = [p["at"] as Vector2i]
		for old: Vector2i in old_cells:
			for local: Variant in piece["cells"]:
				var c: Array = local
				options.append(old - TrackKit.rotate_cell(Vector2i(int(c[0]), int(c[1])), rot))
		for at: Vector2i in options:
			if tried.has(at):
				continue
			tried.append(at)
			if fits(piece, at, rot, p):
				return {"at": at, "rot": rot}
	return {}


## 道岔放在 at 时朝哪：4 个方向各数能和邻块对上的端口，取最多的。原方向在最多之列就保持；
## next 为 true（拿起来放回原格）时换到下一个最多的方向。都不在时从原方向顺时针找第一个最多的。
func switch_rot(piece: Dictionary, at: Vector2i, current: int, next := false) -> int:
	var scores: Array[int] = []
	var best := -1
	for rot: int in 4:
		var others: Array[Dictionary] = [TrackKit.placement(piece, at, rot)]
		others.append_array(blocks)
		var score := TrackKit.connected_ports(others, 0)
		scores.append(score)
		best = maxi(best, score)
	var start := 1 if next else 0
	for k: int in range(start, start + 4):
		var rot := posmod(current + k, 4)
		if scores[rot] == best:
			return rot
	return current


## TrackKit 用的摆放列表（顺序同 blocks）。
func placements() -> Array[Dictionary]:
	return blocks.duplicate()
