extends Node3D
## 家长区：大人用的设置页，有文字，按钮仍然大，按下即触发。设置都存 SaveStore，对应场景下次进入时读取。
## 左栏：显示触点、内容范围（首页入口和图鉴车型）、语音和音效音量、驾驶辅助停站、清除图鉴已看标记、引导式访问说明。
## 右栏：驾驶用车、触点日志统计和清空日志。右上角是回首页按钮。

const SCENE_ID := "parent"
const DRIVE_SCENE := "drive"
const STATS_LAST_N := 200
## 统计区的高度，到下边距为止。场景多时在里面上下拖动。
const STATS_HEIGHT := 148.0
const MARGIN := 80.0
## 可点的东西不进左上角的家长手势区（ParentGate.ZONE），那里的触摸被 ParentGate 吞掉。
const TOP := 270.0
const COLUMN_GAP := 40.0
## 驾驶辅助停站开关，和 drive.gd 的 ASSIST_SETTING 是同一个存档键。
const ASSIST_KEY := "drive_assist"
const LEFT_WIDTH := 640.0
const ROW_GAP := 16
const LABEL_WIDTH := 140.0
const MIN_BUTTON_WIDTH := 80.0
const BUTTON_HEIGHT := 84.0
const VEHICLE_BUTTON := Vector2(292.0, 72.0)
const GRID_GAP := Vector2(16.0, 10.0)
const SWATCH_PX := 30
const FONT_SIZE := 30
const TITLE_SIZE := 56
const SMALL_SIZE := 24
const BG := Color("#F4F1EA")
const INK := Color("#2B2B2B")
const MUTED := Color("#6B6B6B")
const ACCENT := Color("#2F6FD6")
const BORDER := Color("#C9C4B8")
const VOLUME_LABELS: PackedStringArray = ["静音", "1", "2", "3", "4"]
const GUIDE_TEXT := "防误退出：建议打开 iPad 的「引导式访问」，把孩子锁在本应用里。设置 > 辅助功能 > 引导式访问，打开开关；进入本应用后连按三下侧边按钮（有 Home 键的 iPad 按三下 Home 键）开始。"

var touch_log_path := TouchLog.default_log_path
var play_log_path := PlayLog.path
var _buttons: Dictionary[String, Dictionary] = {}
var _stats_label: Label
var _clear_seen: ConfirmButton
var _clear_log: ConfirmButton


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	var page := Control.new()
	page.name = "Page"
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.theme = _theme()
	layer.add_child(page)
	var bg := ColorRect.new()
	bg.color = BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_child(bg)
	var title := _label("家长区", TITLE_SIZE)
	title.position = Vector2(MARGIN, 100.0)
	page.add_child(title)
	var view := get_viewport().get_visible_rect().size
	var left := _column(page, "Left", Vector2(MARGIN, TOP), LEFT_WIDTH)
	var right_x := MARGIN + LEFT_WIDTH + COLUMN_GAP
	var right := _column(page, "Right", Vector2(right_x, TOP), view.x - MARGIN - right_x)
	_build_left(left)
	_build_right(right)
	HomeButton.attach(self)


func button(group: String, value: String) -> Button:
	return _buttons.get(group, {}).get(value) as Button


func clear_seen_button() -> ConfirmButton:
	return _clear_seen


func clear_log_button() -> ConfirmButton:
	return _clear_log


func stats_text() -> String:
	return _stats_label.text


func refresh_stats() -> void:
	var scenes := TouchLog.scenes_in(touch_log_path)
	if scenes.is_empty():
		_stats_label.text = "还没有点击记录。"
		return
	var lines: PackedStringArray = ["每个场景最近 %d 次点击。近失：没点中，离点击区不到 %d 像素。" % [STATS_LAST_N, roundi(TouchLog.NEAR_MISS_PX)]]
	for scene_id: String in scenes:
		var s := TouchLog.stats(touch_log_path, STATS_LAST_N, scene_id)
		var title := str(ContentDB.scenes.get(scene_id, {}).get("name_zh", scene_id))
		lines.append("%s：%d 次，命中 %d%%，近失 %d 次" % [title, s["count"], roundi(float(s["hit_rate"]) * 100.0), s["near_misses"]])
	_stats_label.text = "\n".join(lines)


func _build_left(column: VBoxContainer) -> void:
	_choice_row(column, TouchLog.SETTING_KEY, "显示触点", ["on", "off"], ["显示", "不显示"],
		"on" if TouchLog.shown() else "off",
		func(value: String) -> void: SaveStore.set_setting(TouchLog.SETTING_KEY, value == "on"))
	var release := SaveStore.content_release()
	_choice_row(column, SaveStore.CONTENT_RELEASE_KEY, "内容范围", ["v1", "v2", "all"], ["只看V1", "到V2", "全部"],
		release if release in ["v1", "v2"] else "all",
		func(value: String) -> void: SaveStore.set_setting(SaveStore.CONTENT_RELEASE_KEY, "" if value == "all" else value))
	_volume_row(column, Volume.VOICE_KEY, "语音音量", Volume.VOICE_BUS)
	_volume_row(column, Volume.SFX_KEY, "音效音量", Volume.SFX_BUS)
	_choice_row(column, ASSIST_KEY, "辅助停站", ["on", "off"], ["开", "关"],
		"on" if bool(SaveStore.get_setting(ASSIST_KEY, true)) else "off",
		func(value: String) -> void: SaveStore.set_setting(ASSIST_KEY, value == "on"))
	var row := _row(column, "SeenRow", "图鉴标记")
	_clear_seen = ConfirmButton.new("清除已看标记", "已清除")
	_clear_seen.name = "ClearSeen"
	_clear_seen.custom_minimum_size = Vector2(300.0, BUTTON_HEIGHT)
	_clear_seen.confirmed.connect(SaveStore.clear_seen)
	row.add_child(_clear_seen)
	var guide := _label(GUIDE_TEXT, SMALL_SIZE, MUTED)
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.custom_minimum_size.x = LEFT_WIDTH
	column.add_child(guide)


func _build_right(column: VBoxContainer) -> void:
	column.add_child(_label("驾驶用车", FONT_SIZE))
	var grid := GridContainer.new()
	grid.name = "Vehicles"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(GRID_GAP.x))
	grid.add_theme_constant_override("v_separation", int(GRID_GAP.y))
	column.add_child(grid)
	var choices := ContentDB.swappable_vehicles(DRIVE_SCENE)
	var drive_row: Dictionary = ContentDB.scenes.get(DRIVE_SCENE, {})
	var current := str(SaveStore.get_setting("drive_vehicle", ""))
	if not choices.any(func(v: Dictionary) -> bool: return v["id"] == current):
		current = str(drive_row.get("vehicle_id", ""))
	var group := ButtonGroup.new()
	_buttons["drive_vehicle"] = {}
	for vehicle: Dictionary in choices:
		var id := str(vehicle["id"])
		var b := _toggle(id, str(vehicle["name_zh"]), group, id == current)
		b.custom_minimum_size = VEHICLE_BUTTON
		b.icon = _swatch(_line_color(vehicle))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: _select("drive_vehicle", id, func(v: String) -> void: SaveStore.set_setting("drive_vehicle", v)))
		grid.add_child(b)
		_buttons["drive_vehicle"][id] = b
	var row := _row(column, "LogRow", "触点日志")
	_clear_log = ConfirmButton.new("清空日志", "已清空")
	_clear_log.name = "ClearLog"
	_clear_log.custom_minimum_size = Vector2(260.0, BUTTON_HEIGHT)
	_clear_log.confirmed.connect(func() -> void:
		TouchLog.clear(touch_log_path)
		PlayLog.clear(play_log_path)
		refresh_stats())
	row.add_child(_clear_log)
	_stats_label = _label("", SMALL_SIZE, MUTED)
	_stats_label.name = "Stats"
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.custom_minimum_size.x = VEHICLE_BUTTON.x * 2.0 + GRID_GAP.x
	_stats_label.add_theme_constant_override("line_spacing", 2)
	var scroll := ScrollContainer.new()
	scroll.name = "StatsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(_stats_label.custom_minimum_size.x, STATS_HEIGHT)
	scroll.add_child(_stats_label)
	## 按住拖动就滚。ScrollContainer 自带的拖动滚动在 Mac 上用鼠标拖不动，由文字自己接住拖动并吞掉，免得两边一起滚。
	## 位移按两次事件的位置差算：光标被直接移过去时，事件的 relative 是 0。
	_stats_label.mouse_filter = Control.MOUSE_FILTER_STOP
	var last_y := [NAN]
	_stats_label.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.button_index == MOUSE_BUTTON_LEFT:
			last_y[0] = button.position.y if button.pressed else NAN
		var motion := event as InputEventMouseMotion
		if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT and not is_nan(last_y[0]):
			scroll.scroll_vertical -= roundi(motion.position.y - last_y[0])
			last_y[0] = motion.position.y
			_stats_label.accept_event())
	column.add_child(scroll)
	refresh_stats()


func _volume_row(column: VBoxContainer, key: String, title: String, bus: StringName) -> void:
	var values: Array[String] = []
	for i: int in Volume.STEPS:
		values.append(str(i))
	_choice_row(column, key, title, values, Array(VOLUME_LABELS), str(Volume.step(bus)),
		func(value: String) -> void: Volume.set_step(bus, int(value)))


func _choice_row(column: VBoxContainer, key: String, title: String, values: Array, labels: Array, current: String, apply: Callable) -> void:
	var row := _row(column, key, title)
	var group := ButtonGroup.new()
	_buttons[key] = {}
	for i: int in values.size():
		var value := str(values[i])
		var b := _toggle(value, str(labels[i]), group, value == current)
		b.custom_minimum_size = Vector2(maxf(MIN_BUTTON_WIDTH, 34.0 * str(labels[i]).length() + 40.0), BUTTON_HEIGHT)
		b.pressed.connect(func() -> void: _select(key, value, apply))
		row.add_child(b)
		_buttons[key][value] = b


func _select(key: String, value: String, apply: Callable) -> void:
	var b := button(key, value)
	if b != null:
		b.button_pressed = true
	apply.call(value)


func _row(column: VBoxContainer, row_name: String, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 12)
	var label := _label(title, FONT_SIZE)
	label.custom_minimum_size = Vector2(LABEL_WIDTH, BUTTON_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	column.add_child(row)
	return row


func _column(page: Control, column_name: String, pos: Vector2, width: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = column_name
	column.position = pos
	column.custom_minimum_size.x = width
	column.add_theme_constant_override("separation", ROW_GAP)
	page.add_child(column)
	return column


func _toggle(node_name: String, text: String, group: ButtonGroup, on: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	b.focus_mode = Control.FOCUS_NONE
	b.set_pressed_no_signal(on)
	return b


func _label(text: String, font_size: int, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if font_size <= SMALL_SIZE:
		label.add_theme_constant_override("line_spacing", 8)
	return label


func _line_color(vehicle: Dictionary) -> Color:
	var line: Dictionary = ContentDB.lines.get(str(vehicle.get("line_id", "")), {})
	return Color.html(str(line.get("color", "#888888")))


func _swatch(color: Color) -> ImageTexture:
	var image := Image.create(SWATCH_PX, SWATCH_PX, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	theme.default_font = ZhFont.get_font()
	var normal := _box(Color.WHITE, BORDER)
	var on := _box(ACCENT, ACCENT)
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", normal)
	theme.set_stylebox("pressed", "Button", on)
	theme.set_stylebox("hover_pressed", "Button", on)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_hover_color", "Button", INK)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	theme.set_constant("h_separation", "Button", 14)
	return theme


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(3)
	box.set_corner_radius_all(14)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	return box
