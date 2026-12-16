class_name Minimap
extends Control
## Round map that turns with the camera. Shows streets, the coast, you, and enemy positions.

var player: Player
var enemies: Array = []   # Array of Vector3
var selected := -1
var scale_m := 0.38       # pixels per metre
const RADIUS := 150.0
var real := false
var _lines: Array = []
var _lines_at := Vector3.INF
var _lines_ox := 0.0
var _lines_oz := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(RADIUS * 2, RADIUS * 2)
	size = custom_minimum_size

func _process(_dt: float) -> void:
	queue_redraw()

func world_to_map(w: Vector3) -> Vector2:
	if player == null:
		return Vector2.ZERO
	var d := Vector2(w.x - player.global_position.x, w.z - player.global_position.z)
	d = d.rotated(player.yaw)
	return Vector2(RADIUS, RADIUS) + d * scale_m

func pick(p: Vector2) -> int:
	var lp := p - global_position
	var best := -1
	var bd := 46.0
	for i in enemies.size():
		var m := world_to_map(enemies[i])
		if m.distance_to(Vector2(RADIUS, RADIUS)) > RADIUS:
			continue
		var dd := m.distance_to(lp)
		if dd < bd:
			bd = dd
			best = i
	return best

func _draw() -> void:
	var c := Vector2(RADIUS, RADIUS)
	draw_circle(c, RADIUS, Color(0.03, 0.04, 0.05, 0.78))
	if player == null:
		return
	var pp := player.global_position
	if real and TWWorld.active():
		_draw_real(c, pp)
		_draw_marks(c, pp)
		return
	# streets
	var span := RADIUS / scale_m
	var x0 := floorf((pp.x - span) / City.BLOCK) * City.BLOCK
	var z0 := floorf((pp.z - span) / City.BLOCK) * City.BLOCK
	var road := Color(0.4, 0.41, 0.42, 0.75)
	var x := x0
	while x <= pp.x + span:
		if City.is_land(x):
			_seg(Vector3(x, 0, pp.z - span), Vector3(x, 0, pp.z + span), road, City.ROAD_W * scale_m)
		x += City.BLOCK
	var z := z0
	while z <= pp.z + span:
		_seg(Vector3(maxf(pp.x - span, City.COAST_X), 0, z), Vector3(pp.x + span, 0, z), road, City.ROAD_W * scale_m)
		z += City.BLOCK
	if pp.x - span < City.COAST_X:
		var a := world_to_map(Vector3(City.COAST_X, 0, pp.z - span * 1.5))
		var b := world_to_map(Vector3(City.COAST_X, 0, pp.z + span * 1.5))
		draw_line(a, b, Color(0.3, 0.55, 0.8, 0.9), 4.0)
	# metro line and stations
	var ma := world_to_map(Vector3(Metro.station_x(0) - 120.0, 0, 0))
	var mb := world_to_map(Vector3(Metro.station_x(Metro.STATIONS.size() - 1) + 120.0, 0, 0))
	if Geometry2D.get_closest_point_to_segment(c, ma, mb).distance_to(c) < RADIUS:
		draw_line(ma, mb, Color(0.05, 0.05, 0.06, 0.8), 8.0)
		draw_line(ma, mb, Color(0.89, 0.0, 0.17), 5.0)
	for i in Metro.STATIONS.size():
		var sm := world_to_map(Vector3(Metro.station_x(i), 0, 0))
		if sm.distance_to(c) < RADIUS - 6:
			draw_circle(sm, 7.0, Color(1, 1, 1, 0.95))
			draw_circle(sm, 4.0, Color(0.89, 0.0, 0.17))
	_draw_marks(c, pp)

func _draw_real(_c: Vector2, pp: Vector3) -> void:
	var span := RADIUS / scale_m
	if _lines_at == Vector3.INF or pp.distance_to(_lines_at) > 60.0 or _lines_ox != TWWorld.ox or _lines_oz != TWWorld.oz:
		_lines = TWWorld.inst.lines_near(pp, span * 1.3)
		_lines_at = pp
		_lines_ox = TWWorld.ox
		_lines_oz = TWWorld.oz
	var rail_cols := [Color(0.2, 0.45, 0.9), Color(0.95, 0.5, 0.1), Color(0.89, 0.0, 0.17), Color(0.3, 0.75, 0.35)]
	for pass_i in 2:
		for l: Array in _lines:
			var c := int(l[0])
			var pts: PackedVector2Array = l[2]
			if c < 0:
				if pass_i == 0:
					continue
				var col: Color = rail_cols[clampi(int(l[1]), 0, 3)]
				_poly(pts, Color(0.02, 0.02, 0.03, 0.8), 6.0)
				_poly(pts, col, 3.5)
			elif pass_i == 0:
				var w := maxf(2.0, TWMesh.road_half(c, int(l[1])) * 2.0 * scale_m)
				var col2 := Color(0.72, 0.6, 0.34, 0.9) if c <= 1 else (Color(0.55, 0.56, 0.57, 0.85) if c <= 3 else Color(0.38, 0.39, 0.4, 0.75))
				_poly(pts, col2, w)

func _poly(pts: PackedVector2Array, col: Color, w: float) -> void:
	var c := Vector2(RADIUS, RADIUS)
	var r := RADIUS - 2.0
	var prev := world_to_map(Vector3(pts[0].x, 0, pts[0].y))
	for i in range(1, pts.size()):
		var cur := world_to_map(Vector3(pts[i].x, 0, pts[i].y))
		var a := prev
		var b := cur
		prev = cur
		# clip the segment to the round map
		var d := b - a
		var f := a - c
		var qa := d.dot(d)
		if qa < 0.01:
			continue
		var qb := 2.0 * f.dot(d)
		var qc := f.dot(f) - r * r
		var disc := qb * qb - 4.0 * qa * qc
		if disc <= 0.0:
			continue
		var sq := sqrt(disc)
		var t0 := maxf(0.0, (-qb - sq) / (2.0 * qa))
		var t1 := minf(1.0, (-qb + sq) / (2.0 * qa))
		if t0 >= t1:
			continue
		draw_line(a + d * t0, a + d * t1, col, w, true)

func _draw_marks(c: Vector2, pp: Vector3) -> void:
	# enemies
	var t := Time.get_ticks_msec() * 0.004
	for i in enemies.size():
		var m := world_to_map(enemies[i])
		if m.distance_to(c) > RADIUS - 8:
			m = c + (m - c).normalized() * (RADIUS - 8)
		var r := 8.0 + 3.0 * sin(t + i)
		draw_circle(m, r + 6, Color(1, 0.1, 0.08, 0.25))
		draw_circle(m, r, Color(1, 0.16, 0.1, 0.95))
		if i == selected:
			draw_arc(m, r + 12, 0, TAU, 32, Color(1, 1, 1, 0.9), 3.0, true)
	# you
	var tri := PackedVector2Array([c + Vector2(0, -16), c + Vector2(11, 12), c + Vector2(-11, 12)])
	draw_colored_polygon(tri, Color(1, 1, 1, 0.95))
	draw_arc(c, RADIUS - 1, 0, TAU, 96, Color(1, 1, 1, 0.25), 2.0, true)
	# north mark on the rim
	var n := world_to_map(pp + Vector3(0, 0, -100000.0))
	var nd := (n - c).normalized() * (RADIUS - 18)
	draw_circle(c + nd, 13, Color(0.86, 0.2, 0.16, 0.9))

func _seg(a: Vector3, b: Vector3, col: Color, w: float) -> void:
	var ma := world_to_map(a)
	var mb := world_to_map(b)
	var c := Vector2(RADIUS, RADIUS)
	# clip crudely to the circle by skipping lines far outside
	if Geometry2D.get_closest_point_to_segment(c, ma, mb).distance_to(c) > RADIUS:
		return
	draw_line(ma, mb, col, maxf(2.0, w))
