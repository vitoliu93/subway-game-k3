class_name MapIcons
extends RefCounted
## 线路图上的图形，全部画在一个 CanvasItem 上：站标图案、站牌卡片、站点、列车、小人、信号灯。
## 图案种类和 linemap.json 的 icon 对应（schema.ts 的 StationIcon）。

const KINDS: PackedStringArray = ["house", "tree", "star", "tower", "boat", "sun", "flower"]
const CARD_RADIUS := 18
const CARD_BORDER := 5
const NAME_SIZE := 26
const TRAIN_SIZE := Vector2(104.0, 52.0)
const LAMP_SIZE := Vector2(48.0, 92.0)
const LAMP_RADIUS := 15.0
const DIM := Color(0.25, 0.25, 0.25)
const OUTLINE := Color("#2B2B2B")
const ROOF := Color("#D9534F")
const WALL := Color("#F7E3B5")
const LEAF := Color("#3FA34D")
const TRUNK := Color("#8B5A2B")
const STAR := Color("#FFC21A")
const TOWER := Color("#E0559A")
const HULL := Color("#2F6FD6")
const SAIL := Color("#FFFFFF")
const WATER := Color("#7CC6F2")
const SUN := Color("#FF9F1A")
const PETAL := Color("#FF7EB6")


static func has_kind(kind: String) -> bool:
	return KINDS.has(kind)


## 站标图案，画在边长 size 的方框里，c 是中心。
static func icon(ci: CanvasItem, kind: String, c: Vector2, size: float) -> void:
	var u := size / 100.0
	match kind:
		"house":
			ci.draw_rect(Rect2(c + Vector2(-30.0, -6.0) * u, Vector2(60.0, 46.0) * u), WALL)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-42.0, -4.0) * u, c + Vector2(0.0, -42.0) * u, c + Vector2(42.0, -4.0) * u]), ROOF)
			ci.draw_rect(Rect2(c + Vector2(-9.0, 14.0) * u, Vector2(18.0, 26.0) * u), TRUNK)
			ci.draw_rect(Rect2(c + Vector2(12.0, 2.0) * u, Vector2(12.0, 12.0) * u), WATER)
		"tree":
			ci.draw_rect(Rect2(c + Vector2(-7.0, 8.0) * u, Vector2(14.0, 34.0) * u), TRUNK)
			for p: Vector2 in [Vector2(-16.0, -6.0), Vector2(16.0, -6.0), Vector2(0.0, -24.0), Vector2(0.0, 2.0)]:
				ci.draw_circle(c + p * u, 22.0 * u, LEAF)
		"star":
			var points := PackedVector2Array()
			for k: int in 10:
				var r := (42.0 if k % 2 == 0 else 18.0) * u
				var a := -PI * 0.5 + PI * 0.2 * k
				points.append(c + Vector2(cos(a), sin(a)) * r)
			ci.draw_colored_polygon(points, STAR)
			ci.draw_polyline(points + PackedVector2Array([points[0]]), OUTLINE, 3.0 * u, true)
		"tower":
			ci.draw_line(c + Vector2(0.0, -44.0) * u, c + Vector2(0.0, 40.0) * u, Geo.METAL_DARK, 8.0 * u, true)
			ci.draw_line(c + Vector2(-20.0, 40.0) * u, c + Vector2(0.0, 6.0) * u, Geo.METAL_DARK, 6.0 * u, true)
			ci.draw_line(c + Vector2(20.0, 40.0) * u, c + Vector2(0.0, 6.0) * u, Geo.METAL_DARK, 6.0 * u, true)
			ci.draw_circle(c + Vector2(0.0, 10.0) * u, 16.0 * u, TOWER)
			ci.draw_circle(c + Vector2(0.0, -22.0) * u, 11.0 * u, TOWER)
		"boat":
			ci.draw_rect(Rect2(c + Vector2(-44.0, 30.0) * u, Vector2(88.0, 10.0) * u), WATER)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-40.0, 10.0) * u, c + Vector2(40.0, 10.0) * u, c + Vector2(28.0, 32.0) * u, c + Vector2(-28.0, 32.0) * u]), HULL)
			ci.draw_line(c + Vector2(0.0, 10.0) * u, c + Vector2(0.0, -40.0) * u, TRUNK, 5.0 * u, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(4.0, -38.0) * u, c + Vector2(34.0, 4.0) * u, c + Vector2(4.0, 4.0) * u]), SAIL)
			ci.draw_polyline(PackedVector2Array([c + Vector2(4.0, -38.0) * u, c + Vector2(34.0, 4.0) * u, c + Vector2(4.0, 4.0) * u]), OUTLINE, 2.0 * u, true)
		"sun":
			for k: int in 8:
				var a := TAU * k / 8.0
				ci.draw_line(c + Vector2(cos(a), sin(a)) * 30.0 * u, c + Vector2(cos(a), sin(a)) * 44.0 * u, SUN, 7.0 * u, true)
			ci.draw_circle(c, 24.0 * u, STAR)
			ci.draw_circle(c, 24.0 * u, SUN, false, 4.0 * u, true)
		"flower":
			ci.draw_line(c + Vector2(0.0, 6.0) * u, c + Vector2(0.0, 44.0) * u, LEAF, 6.0 * u, true)
			for k: int in 6:
				var a := TAU * k / 6.0
				ci.draw_circle(c + Vector2(0.0, -10.0) * u + Vector2(cos(a), sin(a)) * 18.0 * u, 13.0 * u, PETAL)
			ci.draw_circle(c + Vector2(0.0, -10.0) * u, 11.0 * u, STAR)
		_:
			ci.draw_circle(c, 30.0 * u, Geo.METAL)


## 站牌卡片：白底圆角，上面是图案，下面一行站名。lit 时边框变黄、加粗。
static func card(ci: CanvasItem, rect: Rect2, kind: String, title: String, lit: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Geo.WHITE
	box.border_color = Geo.SAFETY if lit else OUTLINE
	box.set_border_width_all(CARD_BORDER * (2 if lit else 1))
	box.set_corner_radius_all(CARD_RADIUS)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.15)
	box.shadow_size = 6
	ci.draw_style_box(box, rect)
	var icon_size := rect.size.y * 0.66
	icon(ci, kind, rect.position + Vector2(rect.size.x * 0.5, icon_size * 0.55 + 6.0), icon_size)
	var font := ZhFont.get_font()
	var base := Vector2(rect.position.x, rect.end.y - 14.0)
	ci.draw_string(font, base, title, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, NAME_SIZE, OUTLINE)


## 线上的站点：普通站是白点加线路色边，换乘站是白底黑边的大圆环。
static func stop(ci: CanvasItem, c: Vector2, color: Color, transfer: bool, radius: float, transfer_radius: float) -> void:
	if transfer:
		ci.draw_circle(c, transfer_radius, Geo.WHITE)
		ci.draw_circle(c, transfer_radius, OUTLINE, false, 10.0, true)
		ci.draw_circle(c, transfer_radius * 0.4, OUTLINE, false, 5.0, true)
	else:
		ci.draw_circle(c, radius, Geo.WHITE)
		ci.draw_circle(c, radius, color, false, 8.0, true)


## 列车：沿 dir 摆的圆角小车，车头在 facing 那头（+1 沿 dir，-1 反向）。scale 小于 1 画得小一点。
static func train(ci: CanvasItem, c: Vector2, dir: Vector2, facing: float, color: Color, scale := 1.0) -> void:
	var size := TRAIN_SIZE * scale
	ci.draw_set_transform(c, dir.angle() + (PI if facing < 0.0 else 0.0), Vector2.ONE)
	var body := StyleBoxFlat.new()
	body.bg_color = color
	body.border_color = OUTLINE
	body.set_border_width_all(4)
	body.set_corner_radius_all(14)
	body.corner_radius_top_right = int(size.y * 0.5)
	body.corner_radius_bottom_right = int(size.y * 0.5)
	ci.draw_style_box(body, Rect2(-size * 0.5, size))
	for k: int in 3:
		var x := -size.x * 0.4 + size.x * 0.2 * k
		ci.draw_rect(Rect2(Vector2(x, -size.y * 0.2), Vector2(size.x * 0.14, size.y * 0.4)), Geo.WHITE)
	ci.draw_rect(Rect2(Vector2(size.x * 0.24, -size.y * 0.3), Vector2(size.x * 0.12, size.y * 0.6)), Geo.DARK_GLASS)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 站在车上的小人，脚在 feet。
static func person(ci: CanvasItem, feet: Vector2, scale := 1.0) -> void:
	var u := scale
	ci.draw_line(feet + Vector2(-7.0, 0.0) * u, feet + Vector2(-5.0, -18.0) * u, Geo.PANTS, 8.0 * u, true)
	ci.draw_line(feet + Vector2(7.0, 0.0) * u, feet + Vector2(5.0, -18.0) * u, Geo.PANTS, 8.0 * u, true)
	ci.draw_rect(Rect2(feet + Vector2(-13.0, -46.0) * u, Vector2(26.0, 30.0) * u), Geo.SHIRT)
	ci.draw_circle(feet + Vector2(0.0, -60.0) * u, 15.0 * u, Geo.SKIN)
	ci.draw_circle(feet + Vector2(0.0, -60.0) * u, 15.0 * u, OUTLINE, false, 3.0 * u, true)


## 信号灯：深色灯箱，上红下绿，亮的那盏外面有光晕。
static func lamp(ci: CanvasItem, c: Vector2, red: bool, glow: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = OUTLINE
	box.set_corner_radius_all(16)
	box.border_color = Geo.WHITE
	box.set_border_width_all(4)
	ci.draw_style_box(box, Rect2(c - LAMP_SIZE * 0.5, LAMP_SIZE))
	var top := c + Vector2(0.0, -LAMP_SIZE.y * 0.24)
	var bottom := c + Vector2(0.0, LAMP_SIZE.y * 0.24)
	var on_pos := top if red else bottom
	var on_color := Geo.LAMP_RED if red else Geo.LAMP_GREEN
	var halo := on_color
	halo.a = 0.25 + 0.35 * glow
	ci.draw_circle(on_pos, LAMP_RADIUS + 9.0 + 6.0 * glow, halo)
	ci.draw_circle(top, LAMP_RADIUS, Geo.LAMP_RED if red else DIM)
	ci.draw_circle(bottom, LAMP_RADIUS, DIM if red else Geo.LAMP_GREEN)
