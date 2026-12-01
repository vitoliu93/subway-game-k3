class_name PolyPath
extends RefCounted
## 折线路径：点列按弧长取位置和前向。s 从第一个点量起，夹在 [0, 长度]。不建节点，坐标由使用者定。

var points := PackedVector3Array()
var _cum := PackedFloat64Array()


static func create(pts: PackedVector3Array) -> PolyPath:
	var path := PolyPath.new()
	path.set_points(pts)
	return path


func set_points(pts: PackedVector3Array) -> void:
	points = pts
	_cum.resize(pts.size())
	var total := 0.0
	for i: int in pts.size():
		if i > 0:
			total += pts[i].distance_to(pts[i - 1])
		_cum[i] = total


func length() -> float:
	return _cum[_cum.size() - 1] if not _cum.is_empty() else 0.0


func position_at(s: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	if points.size() == 1:
		return points[0]
	var i := _segment(s)
	var span := _cum[i + 1] - _cum[i]
	var t := clampf((s - _cum[i]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	return points[i].lerp(points[i + 1], t)


func forward_at(s: float) -> Vector3:
	if points.size() < 2:
		return Vector3.RIGHT
	var i := _segment(s)
	return (points[i + 1] - points[i]).normalized()


## s 所在那一段的起点下标（0 到 点数 - 2）。
func _segment(s: float) -> int:
	var lo := 0
	var hi := _cum.size() - 2
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _cum[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return lo
