class_name MapTrain
extends RefCounted
## 线路图上的一列车。位置按站序号算：pos 为 1.5 就在第 1、2 站中间。
## 只能开到相邻站。要进的区间亮红灯时在站里等（held），区间空了自动出发。
## 自动车（auto）在线路两端之间来回跑，每站停 dwell 秒。

enum Event { NONE, BLOCKED, DEPARTED, ARRIVED }

var line := 0
var stops := 2
var pos := 0.0
## 正在开往的站序号；停在站里时为 -1。
var target := -1
## 占着的区间；停在站里时为 -1。
var section := -1
## 红灯前等着要去的站序号；不等时为 -1。
var held := -1
## 每秒走多少个区间。
var speed := 0.5
var auto := false
var dwell := 2.0
## 车头朝向：+1 朝站序号大的一头，-1 朝小的一头。每次出发更新；自动车按它往前开，到头掉头。
var heading := 1
var _rest := 0.0


static func create(on_line: int, stop_count: int, at_index: int, train_speed: float) -> MapTrain:
	var train := MapTrain.new()
	train.line = on_line
	train.stops = stop_count
	train.pos = float(at_index)
	train.speed = train_speed
	return train


func is_parked() -> bool:
	return target < 0


func is_held() -> bool:
	return held >= 0


## 停着的站序号；在路上时为 -1。
func station_index() -> int:
	return roundi(pos) if is_parked() else -1


## 开往相邻站 to。区间红灯就在站里等，返回 BLOCKED；能走返回 DEPARTED；不是相邻站或不在站里返回 NONE。
func go(to: int, signals: BlockSignals) -> Event:
	var here := station_index()
	if here < 0 or absi(to - here) != 1 or to < 0 or to >= stops:
		return Event.NONE
	var next := mini(here, to)
	if not signals.is_free(line, next, self):
		held = to
		return Event.BLOCKED
	held = -1
	target = to
	section = next
	heading = signi(to - here)
	_rest = 0.0
	return Event.DEPARTED


## 推进 delta 秒。红灯变绿出发时返回 DEPARTED，到站返回 ARRIVED。
func step(delta: float, signals: BlockSignals) -> Event:
	if is_parked():
		if is_held():
			return Event.DEPARTED if go(held, signals) == Event.DEPARTED else Event.NONE
		if auto:
			_rest += delta
			if _rest >= dwell:
				if station_index() + heading < 0 or station_index() + heading >= stops:
					heading = -heading
				go(station_index() + heading, signals)
		return Event.NONE
	var dir := signf(target - pos)
	pos += dir * speed * delta
	if (dir > 0.0 and pos >= target) or (dir < 0.0 and pos <= target):
		pos = float(target)
		target = -1
		section = -1
		_rest = 0.0
		return Event.ARRIVED
	return Event.NONE
