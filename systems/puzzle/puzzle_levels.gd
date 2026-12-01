class_name PuzzleLevels
extends RefCounted
## 拼轨关卡表（content/puzzles.json），按表里顺序一轮一关，走完从头再来。列车按内容范围轮换。


static func levels() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in ContentDB.puzzles.values():
		result.append(row)
	return result


static func level(round_index: int) -> Dictionary:
	var all := levels()
	return all[posmod(round_index, all.size())] if not all.is_empty() else {}


static func piece(piece_id: String) -> Dictionary:
	return ContentDB.track_pieces.get(piece_id, {})


## 槽位的摆放：{ piece, at, rot }。
static func slot_placement(slot: Dictionary) -> Dictionary:
	var at: Array = slot["at"]
	return TrackKit.placement(piece(str(slot["piece"])), Vector2i(int(at[0]), int(at[1])), int(slot["rot"]))


## 整关全部槽位的摆放，已摆好的那块排第一（沿环走从它出发）。
static func placements(lvl: Dictionary) -> Array[Dictionary]:
	var slots: Array = lvl["slots"]
	var fixed := int(lvl["fixed"])
	var result: Array[Dictionary] = [slot_placement(slots[fixed])]
	for i: int in slots.size():
		if i != fixed:
			result.append(slot_placement(slots[i]))
	return result


## 第 round_index 轮的车型：内容范围内的车型按表里顺序轮换。
static func vehicle(round_index: int, max_release: String) -> Dictionary:
	var pool := ContentDB.vehicles_up_to(max_release)
	return pool[posmod(round_index, pool.size())] if not pool.is_empty() else {}
