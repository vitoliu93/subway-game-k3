class_name Celebration
extends CanvasLayer
## 庆祝：彩色纸屑和星星从一点向上飞散，落下淡出，再放一声欢呼。只画不接输入，不挡下一次点击。
## 找一找和小任务共用。

const LIFETIME := 1.6
const PIECES := 36
const SPEED := Vector2(380.0, 820.0)
const GRAVITY := 1500.0
const SIZE := Vector2(16.0, 26.0)
const COLORS: Array[Color] = [Geo.LAMP_RED, Geo.SAFETY, Geo.LAMP_GREEN, Geo.SHIRT, Color("#FF8AD8"), Color("#9B6BFF")]

var pieces: Array[Dictionary] = []
var cheer_sfx := ""
var _canvas: Control


static func attach(scene_root: Node, sfx: String) -> Celebration:
	var celebration := Celebration.new()
	celebration.name = "Celebration"
	celebration.cheer_sfx = sfx
	if not sfx.is_empty():
		SfxPool.preload_paths(PackedStringArray([sfx]))
	scene_root.add_child(celebration)
	return celebration


func _ready() -> void:
	layer = 7
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_pieces)
	add_child(_canvas)


func _process(delta: float) -> void:
	advance(delta)


func play(screen_pos: Vector2) -> void:
	if not cheer_sfx.is_empty():
		SfxPool.play(cheer_sfx)
	for i: int in PIECES:
		var angle := randf_range(-PI * 0.9, -PI * 0.1)
		var speed := randf_range(SPEED.x, SPEED.y)
		pieces.append({
			"pos": screen_pos,
			"vel": Vector2(cos(angle), sin(angle)) * speed,
			"age": 0.0,
			"spin": randf_range(-8.0, 8.0),
			"turn": randf() * TAU,
			"size": randf_range(SIZE.x, SIZE.y),
			"color": COLORS[i % COLORS.size()],
			"star": i % 4 == 0,
		})
	_canvas.queue_redraw()


func advance(delta: float) -> void:
	if pieces.is_empty():
		return
	for p: Dictionary in pieces:
		p["age"] = float(p["age"]) + delta
		p["vel"] = (p["vel"] as Vector2) + Vector2(0.0, GRAVITY * delta)
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
		p["turn"] = float(p["turn"]) + float(p["spin"]) * delta
	pieces = pieces.filter(func(p: Dictionary) -> bool: return float(p["age"]) < LIFETIME)
	_canvas.queue_redraw()


func _draw_pieces() -> void:
	for p: Dictionary in pieces:
		var color: Color = p["color"]
		color.a = clampf(1.0 - (float(p["age"]) - LIFETIME * 0.6) / (LIFETIME * 0.4), 0.0, 1.0)
		var size := float(p["size"])
		_canvas.draw_set_transform(p["pos"], float(p["turn"]), Vector2.ONE)
		if bool(p["star"]):
			_canvas.draw_colored_polygon(_star(size), color)
		else:
			_canvas.draw_rect(Rect2(Vector2(-size * 0.5, -size * 0.25), Vector2(size, size * 0.5)), color)
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _star(size: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k: int in 10:
		var radius := size if k % 2 == 0 else size * 0.45
		var a := -PI * 0.5 + PI * 0.2 * k
		points.append(Vector2(cos(a), sin(a)) * radius)
	return points
