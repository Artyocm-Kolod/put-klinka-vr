class_name UITheme
extends RefCounted
## Тема интерфейса: шрифты Noto Sans (+ Noto Sans JP для кандзи и каны),
## тёмные полупрозрачные панели, киноварный акцент.

const BG := Color(0.07, 0.07, 0.08)     # непрозрачный: сквозь панель не должен светить зал
const PANEL := Color(0.12, 0.12, 0.14)
const ACCENT := Color(0.78, 0.2, 0.17)
const ACCENT_HI := Color(0.92, 0.32, 0.25)
const GOLD := Color(0.86, 0.7, 0.38)
const TEXT := Color(0.94, 0.92, 0.88)
const TEXT_DIM := Color(0.66, 0.64, 0.6)
const GOOD := Color(0.4, 0.85, 0.55)
const BAD := Color(0.95, 0.42, 0.35)

static var _theme: Theme
static var _font: Font


static func font() -> Font:
	if _font == null:
		var base: FontFile = load("res://assets/fonts/NotoSans-UI.ttf")
		var jp: FontFile = load("res://assets/fonts/NotoSansJP-UI.ttf")
		var fv := FontVariation.new()
		fv.base_font = base
		fv.fallbacks = [jp]
		_font = fv
	return _font


static func get_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 30
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.44, 0.42))
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_stylebox("normal", "Button", _box(Color(0.2, 0.2, 0.23), 12, 2, Color(0.32, 0.3, 0.3)))
	t.set_stylebox("hover", "Button", _box(Color(0.3, 0.17, 0.15), 12, 2, ACCENT_HI))
	t.set_stylebox("pressed", "Button", _box(ACCENT, 12, 2, ACCENT_HI))
	t.set_stylebox("disabled", "Button", _box(Color(0.15, 0.15, 0.16), 12, 1, Color(0.22, 0.22, 0.22)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", _box(BG, 18, 2, Color(0.3, 0.26, 0.22)))
	t.set_stylebox("panel", "Panel", _box(BG, 18, 2, Color(0.3, 0.26, 0.22)))
	t.set_stylebox("slider", "HSlider", _box(Color(0.25, 0.25, 0.27), 6, 0, Color.TRANSPARENT, 8))
	t.set_stylebox("grabber_area", "HSlider", _box(ACCENT, 6, 0, Color.TRANSPARENT, 8))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT_HI, 6, 0, Color.TRANSPARENT, 8))
	t.set_constant("separation", "VBoxContainer", 12)
	t.set_constant("separation", "HBoxContainer", 12)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font_size("normal_font_size", "RichTextLabel", 28)
	t.set_font("normal_font", "RichTextLabel", font())
	t.set_font("bold_font", "RichTextLabel", font())
	_theme = t
	return t


static func _box(color: Color, radius: int, border: int, border_color: Color, margin := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_color
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	sb.anti_aliasing = true
	return sb
