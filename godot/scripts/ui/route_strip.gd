class_name RouteStrip
extends Control
## The route map above the doors inside the train: red line, station dots, the next stop lit.

const KRT_RED := Color(0.89, 0.0, 0.17)
var at := 0
var dir := 1
var running := false
var names: Array = []          # station names; empty means the harbour city's red line
var codes: Array = []          # station codes like R7; may be empty
var line_name := "紅線"
var col := KRT_RED
const WINDOW := 7
var _font: Font
var _blink := 0.0

func _ready() -> void:
	_font = UIStyle.font()

func _process(dt: float) -> void:
	_blink += dt
	queue_redraw()

func _draw() -> void:
	var w := size.x
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.97, 0.97, 0.96))
	var RED := col
	var all := names
	if all.is_empty():
		for st: Array in Metro.STATIONS:
			all.append(st[0])
	draw_rect(Rect2(0, 0, w, 44), RED)
	var dest: String = all[all.size() - 1 if dir > 0 else 0]
	draw_string(_font, Vector2(24, 32), "%s　往 %s" % [line_name, dest], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	var nxt: String = all[clampi(at, 0, all.size() - 1)]
	var head := ("下一站　%s" if running else "本站　%s") % nxt
	var hw := _font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	draw_string(_font, Vector2(w - hw - 24, 32), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	# long lines show the stations around this one
	var first := 0
	var n := all.size()
	if n > WINDOW:
		first = clampi(at - (WINDOW / 2 if dir > 0 else WINDOW / 2), 0, n - WINDOW)
		n = WINDOW
	var at_l := at - first
	var x0 := 90.0
	var x1 := w - 90.0
	var y := 100.0
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(0.75, 0.75, 0.76), 14.0)
	# the stretch still ahead in red
	var ax := lerpf(x0, x1, float(at_l) / float(n - 1))
	var end_x := x1 if dir > 0 else x0
	draw_line(Vector2(ax, y), Vector2(end_x, y), RED, 14.0)
	for e: float in [x0, x1]:
		draw_circle(Vector2(e, y), 7.0, RED if (e == end_x or e == ax) else Color(0.75, 0.75, 0.76))
	for li in n:
		var i := first + li
		var sx := lerpf(x0, x1, float(li) / float(n - 1))
		var ahead := (i - at) * dir >= 0
		var ring := RED if ahead else Color(0.7, 0.7, 0.72)
		var r := 15.0
		if i == at:
			r = 19.0 + (2.0 * sin(_blink * 6.0) if running else 0.0)
		draw_circle(Vector2(sx, y), r, ring)
		draw_circle(Vector2(sx, y), r - 5.0, Color.WHITE)
		if i == at:
			draw_circle(Vector2(sx, y), r - 10.0, RED if (running and fmod(_blink, 1.0) < 0.6) or not running else Color.WHITE)
		var nm: String = all[i]
		var col := Color(0.1, 0.1, 0.12) if ahead else Color(0.6, 0.6, 0.62)
		var sz := 30 if i == at else 26
		var tw := _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		draw_string(_font, Vector2(sx - tw * 0.5, y + 54), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
		var code := ("R%d" % (5 + i)) if names.is_empty() else (String(codes[i]) if i < codes.size() else "")
		var cw := _font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(_font, Vector2(sx - cw * 0.5, y + 82), code, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.45, 0.45, 0.48))
	# direction arrow
	var arx := 40.0 if dir < 0 else w - 40.0
	var s := -1.0 if dir < 0 else 1.0
	draw_colored_polygon(PackedVector2Array([Vector2(arx + s * 16, y), Vector2(arx - s * 8, y - 16), Vector2(arx - s * 8, y + 16)]), RED)
