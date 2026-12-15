class_name UIStyle
## Shared look for all screens: dark slate panels, thin red accent, CJK system font.

const ACCENT := Color(0.86, 0.2, 0.16)
const INK := Color(0.93, 0.92, 0.89)
const DIM := Color(0.62, 0.63, 0.64)
const PANEL := Color(0.05, 0.06, 0.075, 0.88)
const PANEL2 := Color(0.1, 0.11, 0.13, 0.92)

static var _theme: Theme

static func font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Noto Sans CJK TC", "Noto Sans TC", "Noto Sans CJK SC", "Source Han Sans TC", "PingFang TC", "Microsoft JhengHei", "sans-serif"])
	f.font_weight = 500
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return f

static func box(c: Color, radius := 6, border := 0, bc := ACCENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	if border > 0:
		s.set_border_width_all(border)
		s.border_color = bc
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 30
	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_stylebox("normal", "Button", box(Color(1, 1, 1, 0.06), 6))
	t.set_stylebox("hover", "Button", box(Color(1, 1, 1, 0.1), 6))
	t.set_stylebox("pressed", "Button", box(Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.75), 6))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "Panel", box(PANEL, 10))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 10))
	var grab := StyleBoxFlat.new()
	grab.bg_color = ACCENT
	grab.set_corner_radius_all(4)
	t.set_stylebox("slider", "HSlider", _line(Color(1, 1, 1, 0.18)))
	t.set_stylebox("grabber_area", "HSlider", _line(ACCENT))
	t.set_stylebox("grabber_area_highlight", "HSlider", _line(ACCENT))
	var knob := _knob()
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 14)
	_theme = t
	return t

static func _line(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	s.set_corner_radius_all(3)
	return s

static func _knob() -> Texture2D:
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	for y in 36:
		for x in 36:
			var d := Vector2(x - 17.5, y - 17.5).length()
			var a := clampf(16.5 - d, 0.0, 1.0)
			var c := INK if d < 12.0 else ACCENT
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	return ImageTexture.create_from_image(img)

static func label(text: String, size := 30, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l
