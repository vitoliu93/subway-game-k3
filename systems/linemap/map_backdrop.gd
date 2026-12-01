class_name MapBackdrop
extends Control
## 线路图的地图背景：浅米色陆地、白色街道、浅绿绿地、浅蓝的河，形状来自 linemap.json 行的 backdrop。
## 只画不接输入（mouse_filter 是 IGNORE），换模式时 show_row 重画一次，平时不重画。
## 颜色都比线路、站点、卡片淡，背景里不写字。

const LAND := Color("#F1ECE1")
const BLOCK := Color("#E9E3D5")
const STREET := Color("#FFFFFF")
const PARK := Color("#D7EBC9")
const PARK_EDGE := Color("#C4E0B1")
const WATER := Color("#CDE4F4")
const WATER_EDGE := Color("#B7D7EE")
const EDGE := 4.0
## 每段折线细分的点数，画出来是圆滑的曲线。
const SMOOTH_STEPS := 12

var _row: Dictionary = {}


func _init() -> void:
	name = "Backdrop"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func show_row(row: Dictionary) -> void:
	_row = row.get("backdrop", {})
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LAND)
	if _row.is_empty():
		return
	var streets: Array = _row.get("streets", [])
	for street: Dictionary in streets:
		_stroke(_points(street["points"]), float(street["width"]) + EDGE * 2.0, BLOCK)
	for street: Dictionary in streets:
		_stroke(_points(street["points"]), float(street["width"]), STREET)
	for park: Variant in _row.get("parks", []):
		var outline := smooth(_points(park), true)
		draw_colored_polygon(outline, PARK)
		outline.append(outline[0])
		draw_polyline(outline, PARK_EDGE, EDGE, true)
	var river: Dictionary = _row.get("river", {})
	if not river.is_empty():
		var pts := smooth(_points(river["points"]), false)
		_stroke(pts, float(river["width"]) + EDGE * 2.0, WATER_EDGE, false)
		_stroke(pts, float(river["width"]), WATER, false)


## 宽折线。只在拐角补圆，免得接缝露缝；细分过的河足够密，不补。
func _stroke(pts: PackedVector2Array, width: float, color: Color, corners := true) -> void:
	draw_polyline(pts, color, width)
	if corners:
		for i: int in range(1, pts.size() - 1):
			draw_circle(pts[i], width * 0.5, color)


static func _points(raw: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Variant in raw:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


## Catmull-Rom 细分：曲线穿过每个给定点。closed 为 true 时首尾相接。
static func smooth(pts: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var n := pts.size()
	var out := PackedVector2Array()
	if n < 3:
		return pts
	var segments := n if closed else n - 1
	for i: int in segments:
		var p0 := pts[(i - 1 + n) % n] if closed or i > 0 else pts[0]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p3 := pts[(i + 2) % n] if closed or i + 2 < n else pts[n - 1]
		for k: int in SMOOTH_STEPS:
			var t := float(k) / SMOOTH_STEPS
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
	if not closed:
		out.append(pts[n - 1])
	return out
