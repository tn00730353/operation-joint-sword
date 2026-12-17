class_name FormosaHall
extends RefCounted
## The round ticket hall of 美麗島 station, under the roundabout where the Red and Orange lines cross:
## a ring of granite under a stained glass dome thirty metres across, four glass pillars round it,
## long escalators down to the Red line island below, an opening east into the Orange line concourse,
## an opening north into the Red line's north concourse, and the four corner exits of the roundabout
## with their leaning glass entrances.
##
## Everything is built in the frame of the Red line station that owns it (see StationUnder).

const H := 6.5               # hall floor to ceiling
const SEG := 96              # wall pieces round the circle

## h: c (Vector2 centre, local xz), r (radius), dome_r, dome_h, bands ([[o Vector2, d Vector2, half width, door height]]).
static func build(su: StationUnder, k: StationKit, h: Dictionary) -> void:
	var C: Vector2 = h["c"]
	var R := float(h["r"])
	var yc := su.yc
	var dr := float(h.get("dome_r", 15.0))
	var dh := float(h.get("dome_h", 3.5))
	var ops := su._openings()
	# floor in strips across x, cut to the circle, with the stair wells open; a hair above the
	# concourse floors it meets so the two never fight
	var x := C.x - R - 0.6
	while x < C.x + R + 0.6:
		var x1 := minf(x + 2.0, C.x + R + 0.6)
		var dx := maxf(0.0, maxf(C.x - x1, x - C.x))
		var hz := sqrt(maxf(0.0, (R + 0.6) * (R + 0.6) - dx * dx))
		if hz > 0.05:
			su._slab_with_holes(x, x1, C.y - hz, C.y + hz, yc - 0.29, yc + 0.01, "granite", ops)
		x = x1
	# dark granite rings: one under the dome rim, one round the edge
	for rr: Array in [[dr + 0.2, 0.9], [R - 1.6, 0.6]]:
		_ring(k, C, float(rr[0]), float(rr[1]), yc + 0.012, "granite_dark", ops)
	# ceiling with the dome opening
	x = C.x - R - 0.6
	while x < C.x + R + 0.6:
		var x1 := minf(x + 2.0, C.x + R + 0.6)
		var dx := maxf(0.0, maxf(C.x - x1, x - C.x))
		var hz := sqrt(maxf(0.0, (R + 0.6) * (R + 0.6) - dx * dx))
		var dxi := minf(absf(x - C.x), absf(x1 - C.x)) if (x - C.x) * (x1 - C.x) > 0.0 else 0.0
		var hi := sqrt(maxf(0.0, dr * dr - dxi * dxi)) if dxi < dr else 0.0
		var dxo := maxf(absf(x - C.x), absf(x1 - C.x))
		var ho := sqrt(maxf(0.0, dr * dr - dxo * dxo)) if dxo < dr else 0.0
		var cut := ho if hi > 0.0 else 0.0   # keep the ceiling just outside the round opening
		if hi <= 0.0:
			k.box(Vector3((x + x1) * 0.5, yc + H + 0.15, C.y), Vector3(x1 - x, 0.3, hz * 2.0), "ceil_dark", false)
		else:
			for sd: float in [-1.0, 1.0]:
				var za := C.y + sd * cut
				var zb := C.y + sd * hz
				k.box(Vector3((x + x1) * 0.5, yc + H + 0.15, (za + zb) * 0.5), Vector3(x1 - x, 0.3, absf(zb - za)), "ceil_dark", false)
		x = x1
	_dome(su, C, dr, dh, yc + H)
	# a steel ring holds the dome, four glass pillars stand round it
	for i in 48:
		var a0 := TAU * i / 48.0
		var a1 := TAU * (i + 1) / 48.0
		var p0 := C + Vector2(cos(a0), sin(a0)) * dr
		var p1 := C + Vector2(cos(a1), sin(a1)) * dr
		var m := (p0 + p1) * 0.5
		var t := (p1 - p0)
		k.box(Vector3(m.x, yc + H - 0.2, m.y), Vector3(t.length() + 0.05, 0.4, 0.5), "steel_dark", false, StationKit._flat(Vector3(t.x, 0, t.y).normalized()))
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var p := C + Vector2(cos(a), sin(a)) * (dr + 2.6)
		_pillar(su, k, Vector3(p.x, yc, p.y), C)
	# the hall wall, with doorways into the two concourses and the four exit passages
	var gaps: Array = h.get("gaps", [])
	for i in SEG:
		var a0 := TAU * i / SEG
		var a1 := TAU * (i + 1) / SEG
		var am := (a0 + a1) * 0.5
		var p := C + Vector2(cos(am), sin(am)) * (R + 0.2)
		var door := H
		for g: Array in gaps:
			var dA := absf(wrapf(am - float(g[0]), -PI, PI))
			if dA < float(g[1]):
				door = minf(door, float(g[2]))
		# the Red line's north concourse, in this frame
		if p.x > su.cx0 - 0.6 and absf(p.y) < su.wc * 0.5 - 0.1 and su.cx1 > su.cx0:
			door = minf(door, 4.0)
		for b: Array in h.get("bands", []):
			var bo: Vector2 = b[0]
			var bd: Vector2 = b[1]
			var rel := p - bo
			if rel.dot(bd) > 0.0 and absf(rel.cross(bd)) < float(b[2]) - 0.1:
				door = minf(door, float(b[3]))
		var p0 := C + Vector2(cos(a0), sin(a0)) * (R + 0.2)
		var p1 := C + Vector2(cos(a1), sin(a1)) * (R + 0.2)
		var t := p1 - p0
		var bas := StationKit._flat(Vector3(t.x, 0, t.y).normalized())
		var ln := t.length() + 0.06
		if door >= H:
			k.box(Vector3(p.x, yc + H * 0.5, p.y), Vector3(ln, H, 0.4), "wall", true, bas)
			# a grey dado and a line of warm light along the top
			var pin := C + Vector2(cos(am), sin(am)) * (R - 0.02)
			k.box(Vector3(pin.x, yc + 0.6, pin.y), Vector3(ln, 1.2, 0.02), "wall_grey", false, bas)
		else:
			k.box(Vector3(p.x, yc + door + (H - door) * 0.5, p.y), Vector3(ln, H - door, 0.4), "wall", false, bas)
	# light: warm lamps round the ring, colour from the glass above
	# the mobile renderer gives each piece of the hall at most eight lights, so keep it to seven:
	# six warm lamps round the ring, and the dome's own glow from above the middle
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var p := C + Vector2(cos(a), sin(a)) * (dr + (R - dr) * 0.5)
		k.light(Vector3(p.x, yc + H - 0.8, p.y), 1.5, 19.0, Color(1.0, 0.93, 0.82))
	for i in 24:
		var a := TAU * (i + 0.5) / 24.0
		var p := C + Vector2(cos(a), sin(a)) * (dr + (R - dr) * 0.5)
		k.box(Vector3(p.x, yc + H - 0.01, p.y), Vector3(0.5, 0.02, 0.5), "light_warm", false)
	k.light(Vector3(C.x, yc + H - 0.5, C.y), 2.4, 24.0, Color(1.0, 0.86, 0.62))
	# gates across the head of each Red line well, so the platforms sit in the paid area
	for wi in su.wells.size():
		var xs: float = su.wells[wi][0]
		var sx: float = su.wells[wi][1]
		var gx := xs - sx * 2.2
		if Vector2(gx, 0).distance_to(C) < R - 1.0:
			su.gates.append_array(k.gates(gx, -3.7, 3.7, yc, 5))
			k.sign(Vector3(gx - sx * 1.0, yc + 3.4, 0), 5.4, 0.7, PI * 0.5 if sx > 0.0 else -PI * 0.5, "紅線月台 Red Line　往 %s" % String(su.ends[0 if sx > 0.0 else 1]), "red", Color.WHITE, 64)
	# the station name on the wall, facing the dome
	var nm_a := float(h.get("name_at", PI))
	var np := C + Vector2(cos(nm_a), sin(nm_a)) * (R - 0.05)
	var face := Vector3(C.x - np.x, 0, C.y - np.y).normalized()
	var nb := StationKit._flat(face.cross(Vector3.UP))
	k.box(Vector3(np.x, yc + 3.6, np.y), Vector3(9.0, 1.6, 0.04), "sign", false, nb)
	k.label("美麗島站\nFormosa Boulevard", Vector3(np.x, yc + 3.6, np.y) + face * 0.04, atan2(face.x, face.z), 0.0052, 110)

## A flat ring of boxes on the floor (an inlay), leaving the wells open.
static func _ring(k: StationKit, C: Vector2, r: float, w: float, y: float, m: String, ops: Array) -> void:
	var n := maxi(24, int(r * 4.0))
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := C + Vector2(cos(a0), sin(a0)) * r
		var p1 := C + Vector2(cos(a1), sin(a1)) * r
		var mm := (p0 + p1) * 0.5
		var skip := false
		for op: Array in ops:
			if mm.x > float(op[0]) - w and mm.x < float(op[1]) + w and mm.y > float(op[2]) - w and mm.y < float(op[3]) + w:
				skip = true
		if skip:
			continue
		var t := p1 - p0
		k.box(Vector3(mm.x, y, mm.y), Vector3(t.length() + 0.02, 0.004, w), m, false, StationKit._flat(Vector3(t.x, 0, t.y).normalized()))

## The dome: a shallow spherical cap of stained glass over the round opening.
static func _dome(su: StationUnder, C: Vector2, dr: float, dh: float, y0: float) -> void:
	var Rs := (dr * dr + dh * dh) / (2.0 * dh)
	var cy := y0 + dh - Rs
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 18
	var segs := 96
	var amax := asin(dr / Rs)
	for i in rings:
		var t0 := amax * i / rings
		var t1 := amax * (i + 1) / rings
		for j in segs:
			var p0 := TAU * j / segs
			var p1 := TAU * (j + 1) / segs
			var q := [[t0, p0], [t1, p0], [t1, p1], [t0, p1]]
			var v: Array = []
			for e: Array in q:
				var th: float = e[0]
				var ph: float = e[1]
				v.append(Vector3(C.x + Rs * sin(th) * cos(ph), cy + Rs * cos(th), C.y + Rs * sin(th) * sin(ph)))
			for idx: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector3 = v[idx]
				st.set_normal((Vector3(C.x, cy, C.y) - p).normalized())
				st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/dome.gdshader")
	mi.material_override = m
	mi.name = "dome"
	m.set_shader_parameter("centre", Vector3(C.x, y0, C.y))
	su.add_child(mi)

static func _pillar(su: StationUnder, k: StationKit, base: Vector3, C: Vector2) -> void:
	# a round column wrapped in the same glass, on a steel foot, under a steel cap
	var cy := CylinderMesh.new()
	cy.top_radius = 0.9
	cy.bottom_radius = 0.9
	cy.height = H - 0.6
	cy.radial_segments = 32
	var mi := MeshInstance3D.new()
	mi.mesh = cy
	mi.position = base + Vector3(0, 0.3 + cy.height * 0.5, 0)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/dome.gdshader")
	m.set_shader_parameter("pillar", 1.0)
	m.set_shader_parameter("glow", 1.3)
	mi.material_override = m
	su.add_child(mi)
	k.column(base, 1.0, 0.3, "steel_dark", 24, true)
	k.column(base + Vector3(0, H - 0.3, 0), 1.0, 0.3, "steel_dark", 24, false)
	k.solid(base + Vector3(0, H * 0.5, 0), Vector3(1.6, H, 1.6))

# ------------------------------------------------------------ the corner exits
## One of the four roundabout exits: stairs and an up escalator run straight toward the hall, then a
## short passage opens into it. The entrance is a pair of leaning glass wings that meet overhead.
static func exit(su: StationUnder, k: StationKit, e: Dictionary) -> void:
	var h: Dictionary = su.hall
	var C: Vector2 = h["c"]
	var R := float(h["r"])
	var E := Vector2(float(e["x"]), float(e["z"]))
	var ref := String(e.get("ref", ""))
	var rh := (E - C).normalized()
	var drop := su.street - su.yc
	var run := drop / tan(deg_to_rad(30.0)) + 3.0
	var dist := E.distance_to(C)
	if dist - run < R + 3.0:
		E += rh * (R + 3.0 + run - dist)
		dist = E.distance_to(C)
	# a mapped exit point can fall inside a block on the map; walk it a little further out, or round the
	# roundabout, until the glass wings and stairs stand clear on the pavement
	var bn := su._blocked(E, -rh)
	if bn > 0:
		var best := E
		for step: float in [0.0, 2.0, 4.0, 6.0, 8.0, 11.0, 14.0]:
			for da: float in [0.0, 0.05, -0.05, 0.1, -0.1, 0.16, -0.16]:
				var q := C + (E - C).rotated(da) * ((dist + step) / dist)
				var n := su._blocked(q, -(q - C).normalized())
				if n < bn:
					bn = n
					best = q
				if bn == 0:
					break
			if bn == 0:
				break
		E = best
		rh = (E - C).normalized()
		dist = E.distance_to(C)
	var dir := Vector3(-rh.x, 0, -rh.y)
	var side := dir.cross(Vector3.UP).normalized()
	var b := StationKit._flat(dir)
	var top := Vector3(E.x, su.street, E.y)
	var at := func(al: float, y: float, ac: float) -> Vector3: return Vector3(E.x, 0, E.y) + dir * al + side * ac + Vector3(0, y, 0)
	var yc := su.yc
	var srun := k.stairs(top + side * 0.95, dir, drop, 2.0)
	k.escalator(top - side * 1.15, dir, drop, true)
	k.box(at.call((srun + run) * 0.5, yc - 0.15, 0.0), Vector3(run - srun + 0.2, 0.3, 4.4), "granite", true, b)
	# stair well walls, a ceiling once the stairs are under the road, the lintel over the bottom
	for sd: float in [-1.0, 1.0]:
		k.box(at.call(run * 0.5 - 1.0, (yc - 0.3 + su.street - 0.02) * 0.5, sd * 2.25), Vector3(run + 2.0, su.street - 0.02 - (yc - 0.3), 0.25), "wall", true, b)
	var open_len := 10.8
	var cl := run - (open_len - 1.8)
	k.box(at.call((open_len - 1.8) + cl * 0.5, su.street - 2.3, 0.0), Vector3(cl, 0.3, 4.4), "ceil", false, b)
	var lin_h := su.street - 2.15 - (yc + 3.4)
	if lin_h > 0.05:
		k.box(at.call(run - 0.6, yc + 3.4 + lin_h * 0.5, 0.0), Vector3(0.2, lin_h, 4.4), "wall", false, b)
	k.box(at.call(-0.9, su.street - 0.15, 0.0), Vector3(1.8, 0.3, 4.4), "paving", true, b)
	# passage from the foot of the stairs through the hall wall
	var pl := dist - R - run + 0.8
	var pc := run + pl * 0.5
	k.box(at.call(pc, yc - 0.15, 0.0), Vector3(pl, 0.3, 5.2), "granite", true, b)
	k.box(at.call(pc, yc + 3.4 + 0.15, 0.0), Vector3(pl, 0.3, 5.2), "ceil", false, b)
	k.box(at.call(pc, yc + 3.4 - 0.02, 0.0), Vector3(pl - 0.6, 0.04, 0.5), "light", false, b)
	for sd: float in [-1.0, 1.0]:
		k.box(at.call(pc, yc + 1.7, sd * 2.7), Vector3(pl, 3.4, 0.2), "wall", true, b)
	k.light(at.call(pc, yc + 2.8, 0.0), 1.1, maxf(8.0, pl + 4.0))
	k.sign(at.call(run + 1.0, yc + 2.7, 0.0), 3.2, 0.5, atan2(dir.x, dir.z), "出口 %s Exit" % ref, "sign_yellow", Color(0.05, 0.05, 0.05), 72)
	# the sign seen from the hall, over the passage mouth
	var mouth: Vector3 = at.call(dist - R + 0.3, yc + 3.0, 0.0)
	k.sign(mouth, 3.6, 0.55, atan2(-dir.x, -dir.z), "%s號出口 Exit %s" % [ref, ref], "sign_yellow", Color(0.05, 0.05, 0.05), 72)
	(h["gaps"] as Array).append([atan2(rh.y, rh.x), asin(minf(1.0, 2.9 / R)), 3.4])
	_wings(su, k, E, dir, side, b, ref)
	su.holes.append([E + rh * -1.0 * ((open_len - 1.8) * 0.5 - 0.9), Vector2(open_len * 0.5, 2.35), atan2(-dir.z, dir.x)])
	su.exits.append({"ref": ref, "top": top, "dir": dir})

## Two glass wings leaning in over the stairs, high at the open end and low where the stairs go under.
static func _wings(su: StationUnder, k: StationKit, E: Vector2, dir: Vector3, side: Vector3, b: Basis, ref: String) -> void:
	var g := Vector3(E.x, su.street, E.y)
	var a0 := -1.8
	var a1 := 10.8
	var hi := 5.6
	var lo := 2.7
	for sd: float in [-1.0, 1.0]:
		var p0 := g + dir * a0 + side * (sd * 2.7)
		var p1 := g + dir * a1 + side * (sd * 2.7)
		var p2 := g + dir * a1 + side * (sd * 0.15) + Vector3(0, lo, 0)
		var p3 := g + dir * a0 + side * (sd * 0.15) + Vector3(0, hi, 0)
		if sd > 0.0:
			k.quad(p0, p1, p2, p3, "glass_tint")
		else:
			k.quad(p1, p0, p3, p2, "glass_tint")
		# steel ribs from the ground to the ridge
		var n := 7
		for i in n + 1:
			var t := float(i) / n
			var foot := p0.lerp(p1, t)
			var head := p3.lerp(p2, t)
			k._bar(foot, head, 0.06, "steel")
		k._bar(p0, p1, 0.08, "steel_dark")
		k.solid((p0 + p1) * 0.5 + Vector3(0, 1.0, 0), Vector3(a1 - a0, 2.0, 0.2), b)
	k._bar(g + dir * a0 + Vector3(0, hi, 0), g + dir * a1 + Vector3(0, lo, 0), 0.1, "steel_dark")
	# the low end is closed with a glass triangle
	var t0 := g + dir * a1 + side * 2.7
	var t1 := g + dir * a1 - side * 2.7
	var t2 := g + dir * a1 + Vector3(0, lo, 0)
	k.quad(t0, t1, t2, t2, "glass_tint")
	k.light(g + dir * 2.0 + Vector3(0, 2.6, 0), 1.2, 10.0, Color(1.0, 0.95, 0.88))
	# a standing sign by the open end: line roundel, station name, exit number
	var sp := g + dir * (a0 - 0.6) + side * 3.6
	k.box(sp + Vector3(0, 1.4, 0), Vector3(0.12, 2.8, 0.12), "steel_dark", true)
	k.box(sp + Vector3(0, 2.6, 0), Vector3(0.14, 1.0, 1.4), "sign", false, b)
	var yaw := atan2(-dir.x, -dir.z)
	k.label("美麗島站\n%s號出口" % ref, sp + Vector3(0, 2.7, 0) - dir * 0.08, yaw, 0.0034, 72)
	k.box(sp + Vector3(0, 3.35, 0), Vector3(0.14, 0.5, 0.5), su.col_name, false, b)
	k.label("M", sp + Vector3(0, 3.35, 0) - dir * 0.08, yaw, 0.004, 80)
