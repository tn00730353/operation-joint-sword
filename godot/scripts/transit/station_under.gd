class_name StationUnder
extends Node3D
## A walkable underground metro station in Kaohsiung MRT proportions.
## Street exits stand where OpenStreetMap puts them, each with stairs and an up escalator inside a glass
## shelter. Passages lead to the concourse, where fare gates separate the free and paid halves, and stairs
## and escalators go down to an island platform (Red line) or two side platforms (Orange line) behind
## full-height platform screen doors.
##
## Local frame: x runs along the track, y up, z across; the origin is on the line centre at rail height.

const FLOOR := 1.1            # platform and train floor above the rail
const GATE_X := 24.0

var PLAT_L := 84.0            # platform length, from the mapped platform where there is one
var HALL_L := 124.0           # the box runs past the platform ends so the tunnel meets it
var CONC_L := 120.0
var ISLAND_W := 9.0
var SIDE_W := 5.0

var kind := "island"
var o := 0.0                  # each track sits this far from the line centre
var hw := 0.0                 # half width of the platform hall
var street := 14.0            # street level, local y
var yc := 7.5                 # concourse floor, local y
var wc := 21.0
var col := Color(0.89, 0.0, 0.17)
var col_name := "red"
var zh := ""
var en := ""
var ends := ["", ""]          # termini for trains on the +z and -z tracks
var holes: Array = []         # [centre Vector2, half size Vector2, angle] in local xz, open to the street
var gates: Array = []
var exits: Array = []
var cx0 := -60.0              # concourse span along the track
var cx1 := 60.0
var gate_xs: Array = [-GATE_X, GATE_X]
var wells: Array = [[3.0, 1.0], [-3.0, -1.0]]   # [top x, run direction] of each stair well
var ceil_y := -1.0            # underside of the platform ceiling; the concourse slab unless set lower
var hall: Dictionary = {}     # a shared ticket hall (美麗島), built by FormosaHall
var deep := false
var _doors := {}              # side -> Array of [leaf, closed z-x, slide sign, CollisionShape3D]
var _kit: StationKit
var _rooms: Array = []        # [x0, x1, z0, z1, floor y, height, flags]
var _player: Node3D
var _beep := 0.0

## spec: name, en, kind ("island" or "side"), colour, colour name, yt (rail height), conc (concourse floor, world y),
## exits [{ref, x, z}] in this station's local xz, ends [+z terminus, -z terminus].
func build(spec: Dictionary, player: Node3D) -> void:
	_player = player
	zh = String(spec.get("name", ""))
	en = String(spec.get("en", ""))
	kind = String(spec.get("kind", "island"))
	col = spec.get("color", col)
	col_name = String(spec.get("color_name", "red"))
	ends = spec.get("ends", ends)
	var yt := float(spec.get("yt", -14.0))
	street = -yt
	yc = float(spec.get("conc", -6.5)) - yt
	PLAT_L = clampf(float(spec.get("plat_l", 84.0)), 72.0, 180.0)
	HALL_L = PLAT_L + 40.0
	CONC_L = maxf(120.0, PLAT_L + 30.0)
	if kind == "island":
		ISLAND_W = clampf(float(spec.get("plat_w", 9.0)), 7.0, 14.0)
		o = ISLAND_W * 0.5 + Metro.CAR_W * 0.5 + 0.12
		hw = o + Metro.CAR_W * 0.5 + 0.9
	else:
		SIDE_W = clampf(float(spec.get("plat_w", 5.0)), 4.0, 8.0)
		o = maxf(Metro.CAR_W * 0.5 + 0.6, float(spec.get("o", 0.0)))
		hw = o + Metro.CAR_W * 0.5 + 0.12 + SIDE_W
	wc = hw * 2.0 + 4.0
	var cr: Array = spec.get("conc_x", [])
	cx0 = float(cr[0]) if cr.size() == 2 else -CONC_L * 0.5
	cx1 = float(cr[1]) if cr.size() == 2 else CONC_L * 0.5
	gate_xs = spec.get("gates_x", gate_xs)
	wells = spec.get("wells", wells)
	ceil_y = float(spec.get("ceil", yc - 0.5))
	hall = spec.get("hall", {})
	_kit = StationKit.new(self)
	_platform_level()
	if bool(spec.get("conc_on", true)):
		_concourse()
	for g: Array in spec.get("ghosts", []):
		_rooms.append([float(g[0]), float(g[1]), float(g[2]), float(g[3]), yc, float(g[4]), "ghost"])
	# hall exits first: each leaves a doorway in the hall wall
	for e: Dictionary in spec.get("exits", []):
		if bool(e.get("hall", false)) and not hall.is_empty():
			FormosaHall.exit(self, _kit, e)
	if not hall.is_empty():
		FormosaHall.build(self, _kit, hall)
	for e: Dictionary in spec.get("exits", []):
		if not (bool(e.get("hall", false)) and not hall.is_empty()):
			_exit(e)
	_build_rooms()
	_kit.commit()

## Horizontal length of a stair well: stairs or an escalator from the concourse to the platform.
func well_len() -> float:
	return (yc - FLOOR) / tan(deg_to_rad(30.0)) + 3.0

## Track offset from the line centre for a platform layout of width w (island) or gap (side).
static func track_offset(k: String, w := 9.0, gap := 0.0) -> float:
	if k == "island":
		return clampf(w, 7.0, 14.0) * 0.5 + Metro.CAR_W * 0.5 + 0.12
	return maxf(Metro.CAR_W * 0.5 + 0.6, gap * 0.5 - Metro.CAR_W * 0.5 - 0.12)

# ------------------------------------------------------------ platform level
func _openings() -> Array:
	# stair wells through the concourse floor: [x0, x1, z0, z1]
	var out: Array = []
	var Lw := well_len()
	var zc := o + Metro.CAR_W * 0.5 + 0.12 + SIDE_W * 0.5
	for w: Array in wells:
		var xs: float = w[0]
		var sx: float = w[1]
		var xa := minf(xs, xs + sx * Lw)
		var xb := maxf(xs, xs + sx * Lw)
		if kind == "island":
			out.append([xa, xb, -3.0, 2.9] if sx > 0.0 else [xa, xb, -2.9, 3.0])
		else:
			out.append([xa, xb, sx * zc - 2.0, sx * zc + 2.0])
	return out

func _platform_level() -> void:
	var k := _kit
	var L := HALL_L
	var top := ceil_y              # underside of the platform ceiling
	# track bed, rails and sleepers in both tracks
	k.box(Vector3(0, -0.45, 0), Vector3(L, 0.3, hw * 2.0), "concrete")
	for sd: float in [-1.0, 1.0]:
		var tz := sd * o
		for r: float in [-0.7175, 0.7175]:
			k.box(Vector3(0, -0.22, tz + r), Vector3(L, 0.16, 0.07), "rail", false)
		var x := -L * 0.5 + 0.3
		while x < L * 0.5:
			k.box(Vector3(x, -0.27, tz), Vector3(0.24, 0.1, 2.4), "sleeper", false)
			x += 0.6
	# platforms
	var plats: Array = []   # [z0, z1, edge z, side]
	if kind == "island":
		plats.append([-ISLAND_W * 0.5, ISLAND_W * 0.5, 0.0, 0.0])
	else:
		var z0 := o + Metro.CAR_W * 0.5 + 0.12
		plats.append([z0, z0 + SIDE_W, z0, 1.0])
		plats.append([-z0 - SIDE_W, -z0, -z0, -1.0])
	for p: Array in plats:
		var z0: float = p[0]
		var z1: float = p[1]
		k.box(Vector3(0, (FLOOR - 0.3) * 0.5 - 0.15, (z0 + z1) * 0.5), Vector3(PLAT_L, FLOOR + 0.3, z1 - z0), "floor_dark", false, Basis.IDENTITY, 4)
		k.box(Vector3(0, FLOOR - 0.03, (z0 + z1) * 0.5), Vector3(PLAT_L, 0.06, z1 - z0), "floor_dark", false)
		k.solid(Vector3(0, (FLOOR - 0.3) * 0.5 - 0.15, (z0 + z1) * 0.5), Vector3(PLAT_L, FLOOR + 0.3, z1 - z0))
	# hall walls, end walls over the platforms, and the slab above
	for sd: float in [-1.0, 1.0]:
		k.box(Vector3(0, top * 0.5, sd * (hw + 0.15)), Vector3(L, top + 0.6, 0.3), "wall")
		# a band in the line colour along the wall at eye height, and the station name on it
		k.box(Vector3(0, FLOOR + 2.3, sd * (hw - 0.01)), Vector3(L - 4.0, 0.5, 0.02), col_name, false)
		var i := -2
		while i <= 2:
			var nx := i * 22.4
			var ny := FLOOR + 2.3
			var face := -sd
			k.box(Vector3(nx, ny, sd * (hw - 0.04)), Vector3(5.2, 1.3, 0.04), "sign_white", false)
			k.label("%s\n%s" % [zh, en], Vector3(nx, ny, sd * (hw - 0.07)), 0.0 if face > 0.0 else PI, 0.004, 96, Color(0.08, 0.08, 0.08))
			i += 1
	var ends_x := [-PLAT_L * 0.5 - 0.15, PLAT_L * 0.5 + 0.15]
	for ex: float in ends_x:
		for p: Array in plats:
			k.box(Vector3(ex, top * 0.5 + FLOOR * 0.5, (float(p[0]) + float(p[1])) * 0.5), Vector3(0.3, top - FLOOR + 0.3, float(p[1]) - float(p[0])), "wall_grey")
	# ceiling: the concourse slab seen from below, with the stair wells cut out
	_slab_with_holes(-L * 0.5, L * 0.5, -hw - 0.3, hw + 0.3, top - 0.3, top, "ceil", _openings())
	# light troughs over each platform
	for p: Array in plats:
		var zc := (float(p[0]) + float(p[1])) * 0.5
		var x := -PLAT_L * 0.5 + 4.0
		while x < PLAT_L * 0.5 - 2.0:
			var hole := false
			for op: Array in _openings():
				if x > float(op[0]) - 1.0 and x < float(op[1]) + 1.0 and zc > float(op[2]) - 1.0 and zc < float(op[3]) + 1.0:
					hole = true
			if not hole:
				k.box(Vector3(x, FLOOR + 3.9, zc), Vector3(3.6, 0.08, 0.5), "light", false)
			x += 4.8
		var lx := -PLAT_L * 0.5 + 6.0
		while lx < PLAT_L * 0.5 - 4.0:
			k.light(Vector3(lx, FLOOR + 3.5, zc), 1.15, 13.0)
			lx += 12.0
	# screen doors along each platform edge
	for p: Array in plats:
		if float(p[3]) == 0.0:
			_screen_doors(ISLAND_W * 0.5, 1.0, -1.0)
			_screen_doors(-ISLAND_W * 0.5, -1.0, 1.0)
		else:
			_screen_doors(float(p[2]), float(p[3]), float(p[3]))
	# stairs and escalators down from the concourse
	var drop := yc - FLOOR
	var ops := _openings()
	for wi in wells.size():
		var xs: float = wells[wi][0]
		var sx: float = wells[wi][1]
		var dir := Vector3(sx, 0, 0)
		if kind == "island":
			k.stairs(Vector3(xs, yc, -1.6 * sx), dir, drop, 2.4)
			k.escalator(Vector3(xs, yc, 0.55 * sx), dir, drop, sx > 0.0)
			k.escalator(Vector3(xs, yc, 2.05 * sx), dir, drop, sx < 0.0)
		else:
			var zc := o + Metro.CAR_W * 0.5 + 0.12 + SIDE_W * 0.5
			k.stairs(Vector3(xs, yc, sx * (zc - 0.75)), dir, drop, 2.2)
			k.escalator(Vector3(xs, yc, sx * (zc + 1.2)), dir, drop, true)
		_well_walls(ops[wi], FLOOR)
		# a deep station has a lower platform ceiling: the wells rise through shafts to the hall
		if top < yc - 0.6:
			var op: Array = ops[wi]
			var y0 := top
			var y1 := yc - 0.3
			var mx := (float(op[0]) + float(op[1])) * 0.5
			var mz := (float(op[2]) + float(op[3])) * 0.5
			var lx := float(op[1]) - float(op[0])
			var lz := float(op[3]) - float(op[2])
			for sd: float in [-1.0, 1.0]:
				k.box(Vector3(mx, (y0 + y1) * 0.5, mz + sd * (lz * 0.5 + 0.12)), Vector3(lx + 0.5, y1 - y0, 0.25), "wall")
				k.box(Vector3(mx + sd * (lx * 0.5 + 0.12), (y0 + y1) * 0.5, mz), Vector3(0.25, y1 - y0, lz), "wall")
			# lamps down the shaft so the long escalators are not a black hole
			var t := 0.2
			while t < 1.0:
				var px := lerpf(xs, xs + sx * (well_len() - 3.0), t)
				k.light(Vector3(px, lerpf(yc, FLOOR, t) + 3.2, mz), 1.0, 10.0)
				t += 0.3
	# platform direction signs hanging over each side
	for sd: float in [1.0, -1.0]:
		var zs := sd * (ISLAND_W * 0.5 - 1.2) if kind == "island" else sd * (o + Metro.CAR_W * 0.5 + 1.4)
		var to := String(ends[0 if sd > 0.0 else 1])
		for sx: float in [-30.0, 30.0]:
			k.sign(Vector3(sx, FLOOR + 3.0, zs), 4.2, 0.6, PI * 0.5, "往 %s　%s線" % [to, "紅" if col_name == "red" else "橘"], "sign", Color.WHITE, 72)

func _screen_doors(z: float, side: float, inward: float) -> void:
	# glass panels between steel posts, a header box with the next train board, and a pair of
	# sliding leaves in front of every train door
	var k := _kit
	var h := 2.4
	var y0 := FLOOR
	var doors: Array[float] = []
	for c in Metro.CARS:
		var cx := (c - 1) * (Metro.CAR_L + Metro.CAR_GAP)
		for d: float in Metro.DOORS:
			doors.append(cx + d)
	var x0 := -PLAT_L * 0.5
	var x1 := PLAT_L * 0.5
	var edges: Array[float] = [x0]
	for d in doors:
		edges.append(d - 0.8)
		edges.append(d + 0.8)
	edges.append(x1)
	k.box(Vector3(0, y0 + h + 0.3, z), Vector3(PLAT_L, 0.6, 0.3), "steel")
	var i := 0
	while i < edges.size():
		var a: float = edges[i]
		var b: float = edges[i + 1]
		if b - a > 0.05:
			k.box(Vector3((a + b) * 0.5, y0 + h * 0.5, z), Vector3(b - a, h, 0.03), "glass", false)
			k.solid(Vector3((a + b) * 0.5, y0 + h * 0.5, z), Vector3(b - a, h, 0.12))
			var px := a
			while px <= b + 0.01:
				k.box(Vector3(px, y0 + h * 0.5, z), Vector3(0.08, h, 0.12), "steel", false)
				px += maxf(1.0, (b - a) / maxf(1.0, roundf((b - a) / 1.6)))
		i += 2
	var list: Array = []
	for d in doors:
		k.box(Vector3(d, y0 + h + 0.3, z + inward * 0.16), Vector3(0.9, 0.18, 0.02), "screen", false)
		for leaf: float in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.8, h - 0.05, 0.03)
			bm.material = StationKit.mat("glass_tint")
			mi.mesh = bm
			mi.position = Vector3(d + leaf * 0.4, y0 + h * 0.5, z)
			add_child(mi)
			var cs := _kit.solid(Vector3(d + leaf * 0.4, y0 + h * 0.5, z), Vector3(0.8, h, 0.1))
			list.append([mi, d + leaf * 0.4, leaf, cs])
		# a yellow line on the floor in front of each door
		k.box(Vector3(d, y0 + 0.005, z + inward * 0.5), Vector3(1.6, 0.01, 0.3), "tactile", false)
	_doors[side] = list
	# tactile strip along the edge
	k.box(Vector3(0, y0 + 0.004, z + inward * 0.9), Vector3(PLAT_L - 2.0, 0.008, 0.3), "tactile", false)

## Opens the screen doors on one side (0 closed .. 1 open).
func set_doors(side: float, amt: float) -> void:
	for sd: float in _doors:
		var a := amt if sd == side else 0.0
		for e: Array in _doors[sd]:
			var mi: MeshInstance3D = e[0]
			mi.position.x = float(e[1]) + float(e[2]) * 0.78 * a
			(e[3] as CollisionShape3D).disabled = a > 0.6

func _well_walls(op: Array, floor_y: float) -> void:
	# glass railings around a stair well on the concourse
	var k := _kit
	var x0: float = op[0]
	var x1: float = op[1]
	var z0: float = op[2]
	var z1: float = op[3]
	var y := yc + 0.55
	var inner_x := x0 if absf(x0) < absf(x1) else x1   # the end where people step on
	for z: float in [z0, z1]:
		k.box(Vector3((x0 + x1) * 0.5, y, z), Vector3(x1 - x0, 1.1, 0.03), "glass", true)
		k.box(Vector3((x0 + x1) * 0.5, y + 0.56, z), Vector3(x1 - x0, 0.05, 0.08), "steel", false)
	var far_x := x1 if inner_x == x0 else x0
	k.box(Vector3(far_x, y, (z0 + z1) * 0.5), Vector3(0.03, 1.1, z1 - z0), "glass", true)
	k.box(Vector3(far_x, y + 0.56, (z0 + z1) * 0.5), Vector3(0.08, 0.05, z1 - z0), "steel", false)

func _slab_with_holes(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, m: String, ops: Array) -> void:
	# split along x at every opening edge, then fill each strip in z around the openings
	var xs: Array[float] = [x0, x1]
	for op: Array in ops:
		xs.append(clampf(float(op[0]), x0, x1))
		xs.append(clampf(float(op[1]), x0, x1))
	xs.sort()
	for i in xs.size() - 1:
		var a := xs[i]
		var b := xs[i + 1]
		if b - a < 0.01:
			continue
		var mid := (a + b) * 0.5
		var cuts: Array = []
		for op: Array in ops:
			if mid > float(op[0]) and mid < float(op[1]):
				cuts.append([float(op[2]), float(op[3])])
		cuts.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
		var z := z0
		for c: Array in cuts:
			if float(c[0]) > z + 0.01:
				_kit.box(Vector3(mid, (y0 + y1) * 0.5, (z + float(c[0])) * 0.5), Vector3(b - a, y1 - y0, float(c[0]) - z), m)
			z = maxf(z, float(c[1]))
		if z1 > z + 0.01:
			_kit.box(Vector3(mid, (y0 + y1) * 0.5, (z + z1) * 0.5), Vector3(b - a, y1 - y0, z1 - z), m)

# ------------------------------------------------------------ concourse
func _concourse() -> void:
	var k := _kit
	var h := 4.0
	_rooms.append([cx0, cx1, -wc * 0.5, wc * 0.5, yc, h, "conc"])
	# floor with the stair wells cut out (the walls, ceiling and their gaps come with the rooms)
	_slab_with_holes(cx0, cx1, -wc * 0.5, wc * 0.5, yc - 0.3, yc, "floor", _openings())
	# fare gates across the hall at both ends of the paid area, glass fences beside them
	var mid := (cx0 + cx1) * 0.5
	for gv: Variant in gate_xs:
		var gx: float = gv
		var sx := signf(gx - mid) if absf(gx - mid) > 0.1 else 1.0
		gates.append_array(k.gates(gx, -4.0, 4.0, yc, 8))
		for zz: Array in [[-wc * 0.5, -4.0], [4.0, wc * 0.5]]:
			k.box(Vector3(gx, yc + 0.55, (float(zz[0]) + float(zz[1])) * 0.5), Vector3(0.04, 1.1, float(zz[1]) - float(zz[0])), "glass")
			k.box(Vector3(gx, yc + 1.1, (float(zz[0]) + float(zz[1])) * 0.5), Vector3(0.08, 0.05, float(zz[1]) - float(zz[0])), "steel", false)
		k.sign(Vector3(gx + sx * 2.0, yc + 3.1, 0), 6.0, 0.7, PI * 0.5, "← 出口 Exit　　往月台 To Platforms →" if sx < 0.0 else "← 往月台 To Platforms　　出口 Exit →", "sign", Color.WHITE, 64)
		# ticket machines and a service counter in the free area
		var mx := clampf(gx + sx * 16.0, cx0 + 4.0, cx1 - 4.0)
		for j in 4:
			var tz := -wc * 0.5 + 0.5
			k.box(Vector3(mx + (j - 1.5) * 1.3, yc + 0.9, tz), Vector3(1.0, 1.8, 0.7), "gate")
			k.box(Vector3(mx + (j - 1.5) * 1.3, yc + 1.25, tz + 0.36), Vector3(0.5, 0.4, 0.02), "screen", false)
		k.label("售票機 Ticket Machines", Vector3(mx, yc + 2.3, -wc * 0.5 + 0.04), 0.0, 0.004, 72, Color(0.1, 0.1, 0.1))
		k.box(Vector3(mx, yc + 2.3, -wc * 0.5 + 0.02), Vector3(5.6, 0.5, 0.02), "sign_white", false)
	k.box(Vector3(mid, yc + 0.55, wc * 0.5 - 1.6), Vector3(5.0, 1.1, 1.2), "gate")
	k.label("詢問處 Information", Vector3(mid, yc + 1.6, wc * 0.5 - 2.25), PI, 0.004, 72)
	# light troughs and a few lamps
	var x := cx0 + 3.0
	while x < cx1 - 2.0:
		for z: float in [-wc * 0.25, wc * 0.25]:
			k.box(Vector3(x, yc + h - 0.05, z), Vector3(3.6, 0.06, 0.6), "light", false)
		x += 6.0
	var lx := cx0 + 6.0
	while lx < cx1 - 4.0:
		k.light(Vector3(lx, yc + h - 0.5, 0), 1.3, 14.0)
		lx += 12.0
	# the station name on the long walls
	for sd: float in [1.0, -1.0]:
		k.box(Vector3(mid, yc + 2.6, sd * (wc * 0.5 - 0.02)), Vector3(14.0, 1.6, 0.03), col_name, false)
		k.label("%s站\n%s" % [zh, en], Vector3(mid, yc + 2.6, sd * (wc * 0.5 - 0.05)), 0.0 if sd < 0.0 else PI, 0.005, 110)

# ------------------------------------------------------------ exits
## How many points of a shelter footprint (top of the stairs, running along d) land inside buildings.
func _blocked(E: Vector2, d: Vector2) -> int:
	if not TWWorld.active() or not is_inside_tree():
		return 0
	var sd := Vector2(-d.y, d.x)
	var n := 0
	for a: float in [-1.8, 0.8, 3.4, 6.0, 8.6]:
		for b: float in [-2.4, 0.0, 2.4]:
			var q := E + d * a + sd * b
			if TWWorld.inst.in_building(to_global(Vector3(q.x, street, q.y)), 0.3):
				n += 1
	return n

## Mapped exits often sit at a building line; slide the shelter out onto the pavement.
func _free_spot(E: Vector2) -> Vector2:
	if not TWWorld.active() or not is_inside_tree():
		return E
	if _blocked(E, Vector2(1, 0)) + _blocked(E, Vector2(-1, 0)) + _blocked(E, Vector2(0, 1)) + _blocked(E, Vector2(0, -1)) == 0:
		return E
	var best := E
	var best_n := 99
	for r: float in [2.0, 4.0, 6.0, 8.0, 11.0, 14.0]:
		for i in 12:
			var a := TAU * i / 12.0
			var q := E + Vector2(cos(a), sin(a)) * r
			var n := mini(mini(_blocked(q, Vector2(1, 0)), _blocked(q, Vector2(-1, 0))), mini(_blocked(q, Vector2(0, 1)), _blocked(q, Vector2(0, -1))))
			if n < best_n:
				best_n = n
				best = q
		if best_n == 0:
			break
	return best

## One street exit: a glass shelter, stairs and an up escalator side by side running down to a landing
## at concourse level, then a passage to the hall.
func _exit(e: Dictionary) -> void:
	var E := _free_spot(Vector2(float(e["x"]), float(e["z"])))
	var ref := String(e.get("ref", ""))
	var drop := street - yc
	var run := drop / tan(deg_to_rad(30.0)) + 2.4 + 0.6
	# try the four directions; prefer one that lands outside the hall and close to it
	var best := Vector2.ZERO
	var best_cost := INF
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var B := E + d * run
		var inside := B.x > cx0 - 2.6 and B.x < cx1 + 2.6 and absf(B.y) < wc * 0.5 + 2.6
		var shelter_in := E.x > cx0 - 1.0 and E.x < cx1 + 1.0 and absf(E.y) < wc * 0.5 + 1.0
		var cost := _route_len(B) + (1000.0 if inside else 0.0) + (0.0 if shelter_in else 0.0) + 300.0 * _blocked(E, d)
		if _first_leg(B + d * 1.9).dot(d) < -0.5:
			cost += 500.0
		# stairs that run along the street read better than ones that dive under the traffic
		if d.y != 0.0 and absf(E.y) > wc * 0.5:
			cost += 2.0
		if cost < best_cost:
			best_cost = cost
			best = d
	var dir := Vector3(best.x, 0, best.y)
	var side := dir.cross(Vector3.UP).normalized()
	var top := Vector3(E.x, street, E.y)
	var k := _kit
	# stairs on one side, the up escalator on the other
	var srun := k.stairs(top + side * 0.95, dir, drop, 2.0)
	k.box(top + dir * ((srun + run) * 0.5) - Vector3(0, drop + 0.15, 0), Vector3(run - srun + 0.2, 0.3, 4.4) if dir.x != 0.0 else Vector3(4.4, 0.3, run - srun + 0.2), "floor")
	k.escalator(top - side * 1.15, dir, drop, true)
	var B3 := top + dir * run - Vector3(0, drop, 0)
	var Bc := Vector2(B3.x, B3.z)
	# side walls of the stair well, from the landing up to the street
	var wl := run + 2.0
	for sd: float in [-1.0, 1.0]:
		var wcp := top + dir * (run * 0.5 - 1.0) + side * (sd * 2.25)
		wcp.y = (yc - 0.3 + street - 0.02) * 0.5
		var wh := street - 0.02 - (yc - 0.3)
		k.box(wcp, Vector3(wl, wh, 0.25) if dir.x != 0.0 else Vector3(0.25, wh, wl), "wall", true, Basis.IDENTITY)
	# the part under the street gets a ceiling just below the ground slab
	var open_len := 1.8 + 9.0
	var cl := run - (open_len - 1.8)
	var cc := top + dir * ((open_len - 1.8) + cl * 0.5) - Vector3(0, 2.3, 0)
	k.box(cc, Vector3(cl, 0.3, 4.4) if dir.x != 0.0 else Vector3(4.4, 0.3, cl), "ceil")
	# the wall above the doorway into the landing
	var lin_h := street - 2.15 - (yc + 3.2)
	if lin_h > 0.05:
		var lp := top + dir * (run - 0.6)
		lp.y = yc + 3.2 + lin_h * 0.5
		k.box(lp, Vector3(0.2, lin_h, 4.4) if dir.x != 0.0 else Vector3(4.4, lin_h, 0.2), "wall")
	# top landing and the back of the shelter
	var land_c := top - dir * 0.9
	k.box(land_c - Vector3(0, 0.15, 0), Vector3(1.8, 0.3, 4.4) if dir.x != 0.0 else Vector3(4.4, 0.3, 1.8), "paving")
	# landing at the bottom, then the passage
	var lsz := 5.0
	var lc := Bc + best * (lsz * 0.5 - 0.6)
	_rooms.append([lc.x - lsz * 0.5, lc.x + lsz * 0.5, lc.y - lsz * 0.5, lc.y + lsz * 0.5, yc, 3.2, "land"])
	# the opening at the stair side of the landing
	_rooms.append([minf(Bc.x, Bc.x - best.x * 3.0) - (2.2 if best.x == 0.0 else 0.0), maxf(Bc.x, Bc.x - best.x * 3.0) + (2.2 if best.x == 0.0 else 0.0),
		minf(Bc.y, Bc.y - best.y * 3.0) - (2.2 if best.y == 0.0 else 0.0), maxf(Bc.y, Bc.y - best.y * 3.0) + (2.2 if best.y == 0.0 else 0.0), yc, 3.2, "stair"])
	_route(lc, best, lsz)
	_shelter(top, dir, side, ref)
	holes.append([Vector2(top.x, top.z) + best * ((open_len - 1.8) * 0.5 - 0.9), Vector2(open_len * 0.5, 2.35) if best.x != 0.0 else Vector2(2.35, open_len * 0.5), 0.0])
	exits.append({"ref": ref, "top": top, "dir": dir})
	# a sign at the bottom pointing up
	k.sign(B3 + Vector3(0, 2.6, 0) + dir * 1.5, 3.0, 0.5, atan2(dir.x, dir.z), "出口 %s Exit" % ref, "sign_yellow", Color(0.05, 0.05, 0.05), 72)

## The direction a passage leaves a landing at p in, toward the concourse.
func _first_leg(p: Vector2) -> Vector2:
	var cz1 := wc * 0.5
	if p.x > cx0 + 2.6 and p.x < cx1 - 2.6:
		return Vector2(0, -signf(p.y))
	if absf(p.y) < cz1 - 2.6:
		return Vector2(-signf(p.x - (cx0 + cx1) * 0.5), 0)
	var tx := _free_x(clampf(p.x, cx0 + 4.0, cx1 - 4.0), p.x)
	return Vector2(signf(tx - p.x), 0)

## A point along the concourse outside the paid area, nearest to x, on the side of from.
func _free_x(x: float, from: float) -> float:
	if gate_xs.size() < 2:
		return x
	var g0 := INF
	var g1 := -INF
	for g: Variant in gate_xs:
		g0 = minf(g0, float(g))
		g1 = maxf(g1, float(g))
	if x > g0 - 4.0 and x < g1 + 4.0:
		var a := g0 - 8.0
		var b := g1 + 8.0
		if a < cx0 + 3.0:
			return b
		if b > cx1 - 3.0:
			return a
		return a if absf(from - a) < absf(from - b) else b
	return x

func _route_len(B: Vector2) -> float:
	var x := clampf(B.x, cx0, cx1)
	var z := clampf(B.y, -wc * 0.5, wc * 0.5)
	return absf(B.x - x) + absf(B.y - z)

## Passages from a landing to the concourse, along x then z, as rooms joined edge to edge.
func _route(lc: Vector2, came: Vector2, lsz: float) -> void:
	var w := 5.0
	var cz0 := -wc * 0.5
	var cz1 := wc * 0.5
	var p := lc
	var half := lsz * 0.5
	var inside_x := p.x > cx0 + 2.6 and p.x < cx1 - 2.6
	var inside_z := p.y > cz0 + 2.6 and p.y < cz1 - 2.6
	if inside_x:
		# straight across to the long wall
		if p.y > cz1:
			_rooms.append([p.x - w * 0.5, p.x + w * 0.5, cz1, p.y - half, yc, 3.2, "pass"])
		elif p.y < cz0:
			_rooms.append([p.x - w * 0.5, p.x + w * 0.5, p.y + half, cz0, yc, 3.2, "pass"])
		return
	if inside_z:
		if p.x > cx1:
			_rooms.append([cx1, p.x - half, p.y - w * 0.5, p.y + w * 0.5, yc, 3.2, "pass"])
		elif p.x < cx0:
			_rooms.append([p.x + half, cx0, p.y - w * 0.5, p.y + w * 0.5, yc, 3.2, "pass"])
		return
	# off a corner: along x to a point over the free area, then along z
	var tx := _free_x(clampf(p.x, cx0 + 4.0, cx1 - 4.0), p.x)
	var x0 := minf(p.x, tx)
	var x1 := maxf(p.x, tx)
	if p.x > tx:
		x1 = p.x - half
		x0 = tx - w * 0.5
	else:
		x0 = p.x + half
		x1 = tx + w * 0.5
	_rooms.append([x0, x1, p.y - w * 0.5, p.y + w * 0.5, yc, 3.2, "pass"])
	if p.y > cz1:
		_rooms.append([tx - w * 0.5, tx + w * 0.5, cz1, p.y - w * 0.5, yc, 3.2, "pass"])
	else:
		_rooms.append([tx - w * 0.5, tx + w * 0.5, p.y + w * 0.5, cz0, yc, 3.2, "pass"])

## The glass shelter over an exit, in Kaohsiung MRT style: a steel frame, glass sides, a sloping roof,
## and the exit number in the line colour.
func _shelter(top: Vector3, dir: Vector3, side: Vector3, ref: String) -> void:
	var k := _kit
	var L := 10.8
	var c := top + dir * (L * 0.5 - 1.8)
	var along_x := dir.x != 0.0
	var sz := func(a: float, b: float, cc: float) -> Vector3: return Vector3(a, b, cc) if along_x else Vector3(cc, b, a)
	var h0 := 3.2
	var h1 := 2.4
	# glass sides on both long faces and the front end, open at the back
	for sd: float in [-1.0, 1.0]:
		var wp := c + side * (sd * 2.4) + Vector3(0, (h0 + h1) * 0.25, 0)
		k.box(wp, sz.call(L, (h0 + h1) * 0.5, 0.03), "glass_tint", true)
		var px := -L * 0.5
		while px <= L * 0.5 + 0.01:
			var t := (px + L * 0.5) / L
			var hh := lerpf(h0, h1, t)
			k.box(c + dir * px + side * (sd * 2.4) + Vector3(0, hh * 0.5, 0), Vector3(0.1, hh, 0.1), "steel_dark", false)
			px += L / 6.0
	k.box(c + dir * (L * 0.5) + Vector3(0, h1 * 0.5, 0), sz.call(0.03, h1, 4.8), "glass_tint", true)
	# roof, sloping down toward the stairs, with a light under it
	var roof_b := StationKit._flat(dir).rotated(side, -atan2(h0 - h1, L))
	k.box(c + Vector3(0, (h0 + h1) * 0.5 + 0.1, 0), Vector3(L + 0.6, 0.18, 5.4), "steel_dark", false, roof_b)
	k.box(c + Vector3(0, (h0 + h1) * 0.5 - 0.02, 0), Vector3(L - 0.4, 0.04, 0.4), "light", false, roof_b)
	k.light(c + Vector3(0, 2.2, 0), 1.2, 10.0, Color(1.0, 0.95, 0.88))
	# the exit sign over the open end: line roundel, station name and number
	var sp := top - dir * 1.8 + Vector3(0, h0 + 0.55, 0)
	var yaw := atan2(-dir.x, -dir.z)
	k.box(sp, sz.call(0.12, 0.9, 4.8), "sign", false)
	k.box(sp - dir * 0.07 + side * 1.7, sz.call(0.02, 0.6, 0.6), col_name, false)
	k.label("%s站　%s號出口\n%s  Exit %s" % [zh, ref, en, ref], sp - dir * 0.075 - side * 0.3, yaw, 0.0032, 84)
	k.label("M", sp - dir * 0.085 + side * 1.7, yaw, 0.005, 96)
	# a low curb so traffic and people keep out of the open well
	for sd: float in [-1.0, 1.0]:
		k.box(c + side * (sd * 2.4) + Vector3(0, 0.08, 0), sz.call(L, 0.16, 0.3), "steel_dark", false)

# ------------------------------------------------------------ rooms
## Builds floors, ceilings and walls of every room; a wall gets a doorway wherever another room meets it.
func _build_rooms() -> void:
	var k := _kit
	for i in _rooms.size():
		var r: Array = _rooms[i]
		var x0 := minf(float(r[0]), float(r[1]))
		var x1 := maxf(float(r[0]), float(r[1]))
		var z0 := minf(float(r[2]), float(r[3]))
		var z1 := maxf(float(r[2]), float(r[3]))
		var fy: float = r[4]
		var h: float = r[5]
		var tag: String = r[6]
		if tag == "stair" or tag == "ghost":
			continue
		if x1 - x0 < 0.05 or z1 - z0 < 0.05:
			continue
		var cx := (x0 + x1) * 0.5
		var cz := (z0 + z1) * 0.5
		if tag != "conc":
			k.box(Vector3(cx, fy - 0.15, cz), Vector3(x1 - x0, 0.3, z1 - z0), "floor")
			k.box(Vector3(cx, fy + h + 0.15, cz), Vector3(x1 - x0, 0.3, z1 - z0), "ceil")
			var lx := x1 - x0
			var lz := z1 - z0
			if lx >= lz:
				k.box(Vector3(cx, fy + h - 0.03, cz), Vector3(lx - 1.0, 0.04, 0.4), "light", false)
			else:
				k.box(Vector3(cx, fy + h - 0.03, cz), Vector3(0.4, 0.04, lz - 1.0), "light", false)
			if maxf(lx, lz) > 12.0:
				k.light(Vector3(cx, fy + h - 0.5, cz), 1.2, maxf(lx, lz) * 0.8)
		else:
			k.box(Vector3(cx, fy + h + 0.15, cz), Vector3(x1 - x0, 0.3, z1 - z0), "ceil")
		# walls: +x, -x run along z; +z, -z run along x
		for wall: Array in [["x", x1, z0, z1, 1.0], ["x", x0, z0, z1, -1.0], ["z", z1, x0, x1, 1.0], ["z", z0, x0, x1, -1.0]]:
			var axis: String = wall[0]
			var at: float = wall[1]
			var a0: float = wall[2]
			var a1: float = wall[3]
			var out: float = wall[4]
			var gaps: Array = []
			for j in _rooms.size():
				if j == i:
					continue
				var q: Array = _rooms[j]
				var qx0 := minf(float(q[0]), float(q[1]))
				var qx1 := maxf(float(q[0]), float(q[1]))
				var qz0 := minf(float(q[2]), float(q[3]))
				var qz1 := maxf(float(q[2]), float(q[3]))
				if absf(float(q[4]) - fy) > 0.5:
					continue
				var touch := false
				var g0 := 0.0
				var g1 := 0.0
				if axis == "x":
					touch = (at > qx0 - 0.05 and at < qx1 + 0.05) and (absf(at - qx0) < 0.06 or absf(at - qx1) < 0.06 or (at > qx0 and at < qx1))
					g0 = maxf(a0, qz0)
					g1 = minf(a1, qz1)
				else:
					touch = (at > qz0 - 0.05 and at < qz1 + 0.05) and (absf(at - qz0) < 0.06 or absf(at - qz1) < 0.06 or (at > qz0 and at < qz1))
					g0 = maxf(a0, qx0)
					g1 = minf(a1, qx1)
				if touch and g1 - g0 > 0.8:
					gaps.append([g0, g1, minf(h, float(q[5]))])
			gaps.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
			var s := a0
			for g: Array in gaps:
				if float(g[0]) > s:
					_wall_piece(axis, at + out * 0.1, s, float(g[0]), fy, h)
				# lintel over a doorway into a taller room
				if float(g[2]) < h - 0.05:
					_wall_piece(axis, at + out * 0.1, float(g[0]), float(g[1]), fy + float(g[2]), h - float(g[2]))
				s = maxf(s, float(g[1]))
			if a1 > s:
				_wall_piece(axis, at + out * 0.1, s, a1, fy, h)

func _wall_piece(axis: String, at: float, a: float, b: float, fy: float, h: float) -> void:
	if b - a < 0.02:
		return
	var m := (a + b) * 0.5
	if axis == "x":
		_kit.box(Vector3(at, fy + h * 0.5, m), Vector3(0.2, h, b - a), "wall")
	else:
		_kit.box(Vector3(m, fy + h * 0.5, at), Vector3(b - a, h, 0.2), "wall")

# ------------------------------------------------------------ live parts
func _process(dt: float) -> void:
	if _player == null:
		return
	var lp := to_local(_player.global_position)
	if absf(lp.y - yc) > 3.0:
		return
	_beep -= dt
	for fl: Node3D in gates:
		var d := Vector2(lp.x - fl.position.x, lp.z - fl.position.z)
		var want := 1.0 if d.length() < 1.6 else 0.0
		var cur := float(fl.get_meta("open", 0.0))
		var nv := move_toward(cur, want, dt * 4.0)
		fl.set_meta("open", nv)
		for mi: MeshInstance3D in fl.get_children():
			var sd := float(mi.get_meta("sd"))
			var gap := float(mi.get_meta("gap"))
			mi.position.z = sd * (gap * 0.25 + gap * 0.25 * nv)
			mi.scale.z = maxf(0.05, 1.0 - nv)

## The side of the platform p (local) stands on: +1 or -1, or 0 when off the platforms.
func platform_side(lp: Vector3) -> float:
	if absf(lp.x) > PLAT_L * 0.5 or lp.y < FLOOR - 0.6 or lp.y > FLOOR + 3.0:
		return 0.0
	if kind == "island":
		if absf(lp.z) < ISLAND_W * 0.5:
			return 1.0 if lp.z > 0.0 else -1.0
		return 0.0
	var z0 := o + Metro.CAR_W * 0.5 + 0.12
	if absf(lp.z) > z0 and absf(lp.z) < z0 + SIDE_W:
		return signf(lp.z)
	return 0.0

## Whether p (local) is inside the station's spaces, for the indoor camera and sound.
func contains(lp: Vector3) -> bool:
	if absf(lp.x) < HALL_L * 0.5 and absf(lp.z) < wc * 0.5 + 1.0 and lp.y > -1.0 and lp.y < yc + 4.5:
		return true
	if not hall.is_empty():
		var hc: Vector2 = hall["c"]
		if Vector2(lp.x, lp.z).distance_to(hc) < float(hall["r"]) + 0.5 and lp.y > yc - 1.0 and lp.y < street - 0.3:
			return true
	for r: Array in _rooms:
		if lp.x > minf(float(r[0]), float(r[1])) and lp.x < maxf(float(r[0]), float(r[1])) and lp.z > minf(float(r[2]), float(r[3])) and lp.z < maxf(float(r[2]), float(r[3])) and lp.y > float(r[4]) - 0.5 and lp.y < float(r[4]) + 4.0:
			return true
	for e: Dictionary in exits:
		var t: Vector3 = e["top"]
		var dv: Vector3 = e["dir"]
		var rel := lp - t
		var along := rel.dot(dv)
		var acr := absf(rel.dot(dv.cross(Vector3.UP)))
		if along > -2.0 and along < 16.0 and acr < 2.4 and lp.y < street + 0.5:
			return true
	return false
