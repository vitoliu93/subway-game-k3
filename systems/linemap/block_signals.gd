class_name BlockSignals
extends RefCounted
## 区间闭塞：有信号灯的区间同时只放一列车进，车站不限车数。
## 区间 k 是线上第 k 站和第 k+1 站之间那一段。灯显示区间里有没有车：有车红，没车绿。
## 没装灯的区间不拦车。等着的车只等区间里那列车开到下一站，所以不会互相卡死。

var trains: Array[MapTrain] = []
## Vector2i(线, 区间) → 灯的位置（设计像素）。
var lamps: Dictionary[Vector2i, Vector2] = {}


## route 行里每条线的 signals。
static func from_route(row: Dictionary) -> BlockSignals:
	var signals := BlockSignals.new()
	var lines: Array = row.get("lines", [])
	for i: int in lines.size():
		for sg: Variant in (lines[i] as Dictionary).get("signals", []):
			var info := sg as Dictionary
			var at: Array = info["at"]
			signals.lamps[Vector2i(i, int(info["section"]))] = Vector2(float(at[0]), float(at[1]))
	return signals


func is_guarded(line: int, section: int) -> bool:
	return lamps.has(Vector2i(line, section))


## 占着这个区间的车；没有时为 null。
func holder(line: int, section: int) -> MapTrain:
	for train: MapTrain in trains:
		if train.line == line and train.section == section:
			return train
	return null


## 这列车现在能不能进这个区间。
func is_free(line: int, section: int, train: MapTrain) -> bool:
	if not is_guarded(line, section):
		return true
	var other := holder(line, section)
	return other == null or other == train


func is_red(line: int, section: int) -> bool:
	return is_guarded(line, section) and holder(line, section) != null
