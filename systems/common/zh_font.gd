class_name ZhFont
extends RefCounted
## 简体中文字体。不指定时系统回退会挑到繁体字形，「鉴」这类简体字缺字。
## 「PingFang SC」在 Godot 里解析成 PingFang HK，同样缺字，所以不用。Mac 用 Hiragino Sans GB；iPad 上预期用 Heiti SC，未验证。

const NAMES: PackedStringArray = ["Hiragino Sans GB", "Heiti SC", "STHeiti"]

static var _font: SystemFont


static func get_font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = NAMES
	return _font
