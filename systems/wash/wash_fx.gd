class_name WashFx
extends Control
## 洗车的画面效果，画在 CanvasLayer 上，只画不接输入：手指下的海绵、擦出来的泡泡、喷淋落下的水珠。
## 计时全走 advance(delta)，测试里关掉 _process 手动推进。

const SPONGE := Color("#FFD23F")
const SPONGE_EDGE := Color("#E0A800")
const SPONGE_SIZE := Vector2(150.0, 100.0)
const BUBBLE := Color(1.0, 1.0, 1.0, 0.85)
const BUBBLE_EDGE := Color("#9FD3F0")
const BUBBLE_LIFE := 0.9
const BUBBLE_RISE := 90.0
const DROP := Color("#5FB6EC")
const DROP_SPEED := 900.0
const DROPS_PER_SECOND := 90.0

var sponge_visible := false
var sponge_pos := Vector2.ZERO
## 喷淋区：水珠从这块区域的上沿落到下沿。宽度为 0 时不喷。
var spray := Rect2()
var bubbles: Array[Dictionary] = []
var drops: Array[Vector2] = []
var rng := RandomNumberGenerator.new()
var _drop_debt := 0.0


func _init() -> void:
	name = "WashFx"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


static func attach(scene_root: Node) -> WashFx:
	var layer := CanvasLayer.new()
	layer.name = "WashFxLayer"
	layer.layer = 2
	scene_root.add_child(layer)
	var fx := WashFx.new()
	layer.add_child(fx)
	return fx


func _process(delta: float) -> void:
	advance(delta)


func burst(pos: Vector2, count: int) -> void:
	for i: int in count:
		bubbles.append({"pos": pos + Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-30.0, 30.0)), "r": rng.randf_range(10.0, 24.0), "t": 0.0})


func advance(delta: float) -> void:
	for b: Dictionary in bubbles:
		b["t"] = float(b["t"]) + delta
		b["pos"] = (b["pos"] as Vector2) + Vector2(0.0, -BUBBLE_RISE * delta)
	bubbles = bubbles.filter(func(b: Dictionary) -> bool: return float(b["t"]) < BUBBLE_LIFE)
	for i: int in drops.size():
		drops[i] += Vector2(0.0, DROP_SPEED * delta)
	drops = drops.filter(func(p: Vector2) -> bool: return p.y < spray.end.y)
	if spray.size.x > 0.0:
		_drop_debt += DROPS_PER_SECOND * delta
		while _drop_debt >= 1.0:
			_drop_debt -= 1.0
			drops.append(Vector2(rng.randf_range(spray.position.x, spray.end.x), spray.position.y + rng.randf_range(0.0, 40.0)))
	queue_redraw()


func _draw() -> void:
	for p: Vector2 in drops:
		draw_line(p, p + Vector2(0.0, 26.0), DROP, 6.0, true)
	for b: Dictionary in bubbles:
		var fade := 1.0 - float(b["t"]) / BUBBLE_LIFE
		draw_circle(b["pos"], float(b["r"]), Color(BUBBLE, BUBBLE.a * fade))
		draw_arc(b["pos"], float(b["r"]), 0.0, TAU, 20, Color(BUBBLE_EDGE, fade), 2.0, true)
	if sponge_visible:
		var rect := Rect2(sponge_pos - SPONGE_SIZE * 0.5, SPONGE_SIZE)
		var box := StyleBoxFlat.new()
		box.bg_color = SPONGE
		box.border_color = SPONGE_EDGE
		box.set_border_width_all(5)
		box.set_corner_radius_all(28)
		draw_style_box(box, rect)
		for i: int in 5:
			draw_circle(rect.position + Vector2(28.0 + 24.0 * i, 30.0 + 36.0 * (i % 2)), 6.0, SPONGE_EDGE)
