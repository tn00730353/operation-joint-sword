class_name HudButton
extends Panel
## Touch button handled by the HUD's own multi-touch code, so it works while the stick is held.

signal tapped

var text := "":
	set(v):
		text = v
		if _l:
			_l.text = v
var active := false:
	set(v):
		active = v
		_style()
var _l: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_l = UIStyle.label(text, 30)
	_l.set_anchors_preset(Control.PRESET_FULL_RECT)
	_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_l)
	_style()

func _style() -> void:
	var c := Color(UIStyle.ACCENT.r, UIStyle.ACCENT.g, UIStyle.ACCENT.b, 0.82) if active else Color(0.04, 0.05, 0.06, 0.55)
	add_theme_stylebox_override("panel", UIStyle.box(c, int(minf(size.x, size.y) * 0.5) if size.x > 0 else 40, 2, Color(1, 1, 1, 0.16)))

func hit(p: Vector2) -> bool:
	return visible and get_global_rect().grow(10).has_point(p)

func press() -> void:
	tapped.emit()
	var tw := create_tween()
	scale = Vector2.ONE * 0.92
	pivot_offset = size * 0.5
	tw.tween_property(self, "scale", Vector2.ONE, 0.12)
