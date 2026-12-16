class_name MapView
extends Control
## Full-screen map, north up. Drag to move, pinch or scroll to zoom, tap 回到我 to recentre.

signal closed

var player: Player
var center := Vector2.ZERO     # world x,z at the middle of the screen
var zoom := 0.35               # pixels per metre
var _touches := {}
var _pinch0 := 0.0
var _zoom0 := 0.35
var _font: Font
var _close: Button
var _me: Button

const PLACES := [
	["高雄港", Vector2(-1120, -420)], ["前鎮漁港", Vector2(-1080, 380)], ["台灣海峽", Vector2(-1900, 0)],
	["三多商圈", Vector2(400, -260)], ["中央公園", Vector2(780, 120)], ["凱旋路", Vector2(-400, 200)],
]

func _ready() -> void:
	_font = UIStyle.font()
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_close = Button.new()
	_close.text = "關閉地圖"
	_close.custom_minimum_size = Vector2(220, 84)
	_close.add_theme_font_size_override("font_size", 30)
	add_child(_close)
	_close.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_close.position = Vector2(1920 - 268, 36)
	_close.pressed.connect(func() -> void:
		Sfx.click()
		close())
	_me = Button.new()
	_me.text = "回到我的位置"
	_me.custom_minimum_size = Vector2(260, 84)
	_me.add_theme_font_size_override("font_size", 28)
	add_child(_me)
	_me.position = Vector2(1920 - 568, 36)
	_me.pressed.connect(func() -> void:
		Sfx.click()
		_recentre())
	visible = false

func open() -> void:
	_recentre()
	visible = true

func close() -> void:
	visible = false
	closed.emit()

func _recentre() -> void:
	if player:
		center = Vector2(player.global_position.x, player.global_position.z)

func w2s(w: Vector2) -> Vector2:
	return size * 0.5 + (w - center) * zoom

func s2w(s: Vector2) -> Vector2:
	return center + (s - size * 0.5) / zoom

func _process(_dt: float) -> void:
	if visible:
		queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch0 = (ps[0] as Vector2).distance_to(ps[1])
			_zoom0 = zoom
		accept_event()
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var ps2: Array = _touches.values()
			var dist := (ps2[0] as Vector2).distance_to(ps2[1])
			if _pinch0 > 1.0:
				zoom = clampf(_zoom0 * dist / _pinch0, 0.04, 3.0)
		else:
			center -= d.relative / zoom
		accept_event()
	elif e is InputEventMouseButton:
		var m := e as InputEventMouseButton
		if m.pressed and m.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(m.position, 1.15)
		elif m.pressed and m.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(m.position, 1.0 / 1.15)
	elif e is InputEventMouseMotion and not DisplayServer.is_touchscreen_available():
		var mm := e as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			center -= mm.relative / zoom

func _zoom_at(p: Vector2, k: float) -> void:
	var w := s2w(p)
	zoom = clampf(zoom * k, 0.04, 3.0)
	center = w - (p - size * 0.5) / zoom

func _unhandled_key_input(e: InputEvent) -> void:
	if visible and (e.is_action_pressed("map") or (e is InputEventKey and (e as InputEventKey).keycode == KEY_ESCAPE and e.is_pressed())):
		close()
		get_viewport().set_input_as_handled()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.17, 0.17))
	var tl := s2w(Vector2.ZERO)
	var br := s2w(size)
	# sea
	var cx := w2s(Vector2(City.COAST_X, 0)).x
	if cx > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Vector2(minf(cx, size.x), size.y)), Color(0.12, 0.25, 0.36))
	# blocks and roads
	var step := City.BLOCK
	if zoom < 0.12:
		step = City.BLOCK * 4.0
	var road := Color(0.52, 0.53, 0.54)
	var main_road := Color(0.86, 0.74, 0.42)
	var x := floorf(tl.x / step) * step
	while x <= br.x:
		if x > City.COAST_X:
			var sx := w2s(Vector2(x, 0)).x
			var main := int(roundf(x / City.BLOCK)) % 8 == 0
			draw_line(Vector2(sx, 0), Vector2(sx, size.y), main_road if main else road, maxf(1.5, City.ROAD_W * zoom * (1.4 if main else 1.0)))
		x += step
	var z := floorf(tl.y / step) * step
	while z <= br.y:
		var sy := w2s(Vector2(0, z)).y
		var main2 := int(roundf(z / City.BLOCK)) % 8 == 0
		draw_line(Vector2(maxf(cx, 0.0), sy), Vector2(size.x, sy), main_road if main2 else road, maxf(1.5, City.ROAD_W * zoom * (1.4 if main2 else 1.0)))
		z += step
	# coastline and quay
	if cx > -10.0 and cx < size.x + 10.0:
		draw_line(Vector2(cx, 0), Vector2(cx, size.y), Color(0.75, 0.85, 0.95), 4.0)
	# metro line along z = 0
	var ma := w2s(Vector2(Metro.station_x(0) - 120.0, 0))
	var mb := w2s(Vector2(Metro.station_x(Metro.STATIONS.size() - 1) + 120.0, 0))
	draw_line(ma, mb, Color(0.95, 0.45, 0.15), 7.0)
	for i in Metro.STATIONS.size():
		var sp := w2s(Vector2(Metro.station_x(i), 0))
		draw_circle(sp, 13.0, Color.WHITE)
		draw_circle(sp, 8.0, Color(0.95, 0.45, 0.15))
		if zoom > 0.08:
			_text(sp + Vector2(0, -26 if i % 2 == 0 else 46), "R%d %s" % [3 + i, Metro.STATIONS[i][0]], 24, Color.WHITE)
	for pl: Array in PLACES:
		_text(w2s(pl[1]), pl[0], 30 if pl[0] == "台灣海峽" else 26, Color(0.85, 0.9, 0.95, 0.85))
	# you
	if player:
		var pp := w2s(Vector2(player.global_position.x, player.global_position.z))
		var f := Vector2(-sin(player.yaw), -cos(player.yaw))
		var r := f.orthogonal()
		draw_circle(pp, 30.0, Color(0.3, 0.6, 1.0, 0.25))
		draw_colored_polygon(PackedVector2Array([pp + f * 26.0, pp - f * 14.0 + r * 16.0, pp - f * 6.0, pp - f * 14.0 - r * 16.0]), Color.WHITE)
	# compass and scale
	var nc := Vector2(80, size.y - 110)
	draw_circle(nc, 40.0, Color(0, 0, 0, 0.55))
	draw_colored_polygon(PackedVector2Array([nc + Vector2(0, -32), nc + Vector2(10, 0), nc + Vector2(-10, 0)]), UIStyle.ACCENT)
	_text(nc + Vector2(0, 12), "北", 24, Color.WHITE)
	var m := 500.0 if zoom < 0.3 else 100.0
	var sl := m * zoom
	var s0 := Vector2(160, size.y - 70)
	draw_line(s0, s0 + Vector2(sl, 0), Color.WHITE, 4.0)
	draw_string(_font, s0 + Vector2(sl + 12, 10), "%d 公尺" % int(m), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	draw_string(_font, Vector2(48, 80), "高雄．前鎮周邊", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)
	draw_string(_font, Vector2(48, 124), "拖曳移動地圖，兩指縮放", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UIStyle.DIM)

func _text(p: Vector2, t: String, sz: int, col: Color) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string_outline(_font, p - Vector2(w * 0.5, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(0, 0, 0, 0.8))
	draw_string(_font, p - Vector2(w * 0.5, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
