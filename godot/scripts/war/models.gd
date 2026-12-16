class_name Models
## Procedural models for the war: ROC and PLA ships, aircraft, helicopters, launch vehicles,
## re-entry vehicles and munitions. Local axes: +X is the bow / nose, +Y is up.

static var M := {}

static func mats() -> Dictionary:
	if not M.is_empty():
		return M
	M["roc"] = U.mat(Color(0.47, 0.51, 0.55), 0.55, 0.35)
	M["pla"] = U.mat(Color(0.6, 0.63, 0.65), 0.5, 0.35)
	M["camo"] = U.mat(Color(0.3, 0.37, 0.33), 0.7, 0.2)
	M["deck"] = U.mat(Color(0.2, 0.21, 0.22), 0.85, 0.1)
	M["red"] = U.mat(Color(0.42, 0.12, 0.1), 0.8, 0.1)
	M["dark"] = U.mat(Color(0.08, 0.085, 0.09), 0.6, 0.4)
	M["white"] = U.mat(Color(0.86, 0.86, 0.84), 0.45, 0.2)
	M["panel"] = U.mat(Color(0.33, 0.37, 0.4), 0.35, 0.6)
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.05, 0.08, 0.09)
	g.metallic = 0.9
	g.roughness = 0.08
	g.emission_enabled = true
	g.emission = Color(0.1, 0.22, 0.2)
	g.emission_energy_multiplier = 0.8
	M["glass"] = g
	M["jet_roc"] = U.mat(Color(0.5, 0.55, 0.6), 0.45, 0.5)
	M["jet_roc2"] = U.mat(Color(0.4, 0.45, 0.5), 0.48, 0.5)
	M["jet_pla"] = U.mat(Color(0.47, 0.51, 0.55), 0.45, 0.5)
	M["stealth"] = U.mat(Color(0.2, 0.22, 0.25), 0.4, 0.55)
	M["uav"] = U.mat(Color(0.62, 0.65, 0.68), 0.5, 0.35)
	M["army"] = U.mat(Color(0.25, 0.29, 0.21), 0.78, 0.2)
	M["army2"] = U.mat(Color(0.16, 0.18, 0.13), 0.8, 0.2)
	M["tire"] = U.mat(Color(0.05, 0.05, 0.055), 0.95, 0.0)
	M["canopy"] = g
	var gold := g.duplicate() as StandardMaterial3D
	gold.albedo_color = Color(0.36, 0.28, 0.08)
	gold.emission = Color(0.3, 0.22, 0.05)
	M["gold"] = gold
	var wake := StandardMaterial3D.new()
	wake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wake.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	wake.albedo_texture = U.glow_texture()
	wake.albedo_color = Color(0.7, 0.75, 0.78, 0.45)
	wake.cull_mode = BaseMaterial3D.CULL_DISABLED
	M["wake"] = wake
	return M

# ---------------------------------------------------------------- mesh helpers

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, flat := true) -> void:
	var fn := (b - a).cross(c - a)
	if fn.dot(out) > 0.0:
		var t := b
		b = c
		c = t
		fn = -fn
	if flat:
		var n := out.normalized() if fn.length() < 1e-9 else (-fn).normalized()
		st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, center: Vector3, flat := true) -> void:
	var mid := (a + b + c + d) * 0.25
	var out := mid - center
	_tri(st, a, b, c, out, flat)
	_tri(st, a, c, d, out, flat)

static func _inst(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func box(p: Node3D, sx: float, sy: float, sz: float, x: float, y: float, z: float, mat: Material, shadow := true) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return _inst(p, b, mat, Vector3(x, y + sy * 0.5, z), shadow)

static func cyl(p: Node3D, r0: float, r1: float, h: float, pos: Vector3, rot: Vector3, mat: Material, segs := 10) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	var mi := _inst(p, c, mat, pos)
	mi.rotation = rot
	return mi

## Trapezoid-section block (stealthy superstructure), raked top.
static func slab(p: Node3D, length: float, h: float, w: float, x: float, y: float, mat: Material, taper := 0.74, z := 0.0, rake := 0.9) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b0 := Vector3(-length * 0.5, 0, -w * 0.5)
	var b1 := Vector3(length * 0.5, 0, -w * 0.5)
	var b2 := Vector3(length * 0.5, 0, w * 0.5)
	var b3 := Vector3(-length * 0.5, 0, w * 0.5)
	var tl := length * rake * 0.5
	var tw := w * taper * 0.5
	var t0 := Vector3(-tl, h, -tw)
	var t1 := Vector3(tl, h, -tw)
	var t2 := Vector3(tl, h, tw)
	var t3 := Vector3(-tl, h, tw)
	var c := Vector3(0, h * 0.5, 0)
	_quad(st, t0, t1, t2, t3, c)
	_quad(st, b0, b1, t1, t0, c)
	_quad(st, b1, b2, t2, t1, c)
	_quad(st, b2, b3, t3, t2, c)
	_quad(st, b3, b0, t0, t3, c)
	_quad(st, b0, b3, b2, b1, c)
	_inst(p, st.commit(), mat, Vector3(x, y, z))

## Revolve a profile [[x, r], ...] around the X axis.
static func lathe(p: Node3D, pts: Array, segs: int, mat: Material, pos := Vector3.ZERO, sy := 1.0, sz := 1.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var xa: float = pts[i][0]
		var ra: float = maxf(0.001, pts[i][1])
		var xb: float = pts[i + 1][0]
		var rb: float = maxf(0.001, pts[i + 1][1])
		for s in segs:
			var a0 := TAU * s / segs
			var a1 := TAU * (s + 1) / segs
			var v0 := Vector3(xa, cos(a0) * ra * sy, sin(a0) * ra * sz)
			var v1 := Vector3(xa, cos(a1) * ra * sy, sin(a1) * ra * sz)
			var v2 := Vector3(xb, cos(a1) * rb * sy, sin(a1) * rb * sz)
			var v3 := Vector3(xb, cos(a0) * rb * sy, sin(a0) * rb * sz)
			var mid := (v0 + v2) * 0.5
			_quad(st, v0, v1, v2, v3, Vector3(mid.x, 0, 0), false)
	st.index()
	st.generate_normals()
	return _inst(p, st.commit(), mat, pos)

## Horizontal plate from an outline in (x, z), thickness along Y.
static func plate(p: Node3D, pts: PackedVector2Array, thick: float, y: float, mat: Material) -> MeshInstance3D:
	return _extrude(p, pts, thick, mat, Vector3(0, y, 0), false)

## Vertical fin from an outline in (x, y), thickness along Z.
static func fin(p: Node3D, pts: PackedVector2Array, thick: float, mat: Material, pos := Vector3.ZERO, roll := 0.0) -> MeshInstance3D:
	var mi := _extrude(p, pts, thick, mat, pos, true)
	mi.rotation.x = roll
	return mi

static func _extrude(p: Node3D, pts: PackedVector2Array, thick: float, mat: Material, pos: Vector3, vertical: bool) -> MeshInstance3D:
	var idx := Geometry2D.triangulate_polygon(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := thick * 0.5
	var f := func(v: Vector2, s: float) -> Vector3:
		return Vector3(v.x, v.y, s) if vertical else Vector3(v.x, s, v.y)
	var up := Vector3(0, 0, 1) if vertical else Vector3(0, 1, 0)
	for k in range(0, idx.size(), 3):
		var a: Vector2 = pts[idx[k]]
		var b: Vector2 = pts[idx[k + 1]]
		var c: Vector2 = pts[idx[k + 2]]
		_tri(st, f.call(a, h), f.call(b, h), f.call(c, h), up)
		_tri(st, f.call(a, -h), f.call(b, -h), f.call(c, -h), -up)
	var cen := Vector2.ZERO
	for v in pts:
		cen += v
	cen /= maxf(1.0, pts.size())
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var e := (a + b) * 0.5 - cen
		_quad(st, f.call(a, h), f.call(b, h), f.call(b, -h), f.call(a, -h), f.call(cen - e * 0.01, 0.0))
	return _inst(p, st.commit(), mat, pos)

static func mirror(half: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in half:
		out.append(Vector2(v[0], v[1]))
	for i in range(half.size() - 1, -1, -1):
		out.append(Vector2(half[i][0], -half[i][1]))
	return out

static func pts(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in arr:
		out.append(Vector2(v[0], v[1]))
	return out

static func glow(p: Node3D, pos: Vector3, size: float, c: Color, energy := 3.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := _inst(p, q, U.glow_material(c, energy), pos, false)
	return mi

static func _smooth(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

# ---------------------------------------------------------------- ships

const SHIP := {
	"kangding": {"L": 125.0, "B": 15.4, "F": 6.2, "D": 4.0, "sheer": 0.5},
	"tuojiang": {"L": 60.0, "B": 14.0, "F": 3.6, "D": 2.3, "sheer": 0.3},
	"t054a": {"L": 134.0, "B": 16.0, "F": 6.6, "D": 5.0, "sheer": 0.45},
	"t052d": {"L": 157.0, "B": 18.0, "F": 7.0, "D": 6.0, "sheer": 0.45},
	"t055": {"L": 180.0, "B": 20.0, "F": 8.0, "D": 6.6, "sheer": 0.4},
	"t075": {"L": 232.0, "B": 36.0, "F": 15.0, "D": 7.0, "sheer": 0.08, "transom": 0.96, "entry": 0.2},
	"boxship": {"L": 220.0, "B": 32.0, "F": 10.0, "D": 9.0, "sheer": 0.15, "transom": 0.92, "entry": 0.18},
}

static func half_beam(L: float, B: float, x: float, transom: float, entry: float) -> float:
	var hb := B * 0.5
	if x < -L * 0.3:
		return lerpf(hb * transom, hb, (x + L * 0.5) / (L * 0.2))
	if x <= L * entry:
		return hb
	var k := (x - L * entry) / (L * (0.5 - entry))
	return hb * maxf(0.03, 1.0 - k * k)

static func deck_at(s: Dictionary, x: float) -> float:
	var F: float = s["F"]
	return F + float(s.get("sheer", 0.45)) * F * _smooth(s["L"] * 0.05, s["L"] * 0.5, x)

static func hull(p: Node3D, s: Dictionary, mat: Material, B_override := 0.0, z := 0.0) -> void:
	var L: float = s["L"]
	var B: float = B_override if B_override > 0.0 else s["B"]
	var D: float = s["D"]
	var transom: float = s.get("transom", 0.86)
	var entry: float = s.get("entry", 0.12)
	var N := 30
	var rings: Array = []
	var decks: Array = []
	for i in N + 1:
		var x := -L * 0.5 + L * i / N
		var hb := half_beam(L, B, x, transom, entry)
		var dk := deck_at(s, x)
		var ky := -D
		if x > L * 0.3:
			ky += (x - L * 0.3) / (L * 0.2) * D * 0.75
		var prof := [Vector2(hb, dk), Vector2(hb * 0.99, 0.0), Vector2(hb * 0.93, ky * 0.45), Vector2(hb * 0.72, ky * 0.85), Vector2(hb * 0.18, ky)]
		var ring: Array = []
		for v: Vector2 in prof:
			ring.append(Vector3(x, v.y, v.x))
		for j in range(prof.size() - 1, -1, -1):
			var v2: Vector2 = prof[j]
			ring.append(Vector3(x, v2.y, -v2.x))
		rings.append(ring)
		decks.append(dk)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cnt: int = rings[0].size()
	for i in N:
		var ra: Array = rings[i]
		var rb: Array = rings[i + 1]
		var axis := Vector3((ra[0].x + rb[0].x) * 0.5, (decks[i] - D) * 0.35, 0)
		for j in cnt - 1:
			if j == 4:
				continue  # keel joint between the two halves: closed by the bottom
			_quad(st, ra[j], ra[j + 1], rb[j + 1], rb[j], axis, false)
		_quad(st, ra[4], ra[5], rb[5], rb[4], axis + Vector3(0, 50, 0), false)
	st.index()
	st.generate_normals()
	_inst(p, st.commit(), mat, Vector3(0, 0, z))
	# deck and transom, flat shaded
	var dst := SurfaceTool.new()
	dst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in N:
		var ra: Array = rings[i]
		var rb: Array = rings[i + 1]
		_quad(dst, ra[0], ra[cnt - 1], rb[cnt - 1], rb[0], (ra[0] + rb[0]) * 0.5 - Vector3(0, 10, ra[0].z), true)
	var r0: Array = rings[0]
	var cen := Vector3(r0[0].x, decks[0] * 0.3 - D * 0.3, 0)
	for j in cnt:
		_tri(dst, cen, r0[j], r0[(j + 1) % cnt], Vector3(-1, 0, 0))
	_inst(p, dst.commit(), mats()["deck"], Vector3(0, 0, z))

static func gun(p: Node3D, x: float, y: float, cal: int, mat: Material) -> void:
	var k := 1.3 if cal >= 100 else 1.0
	slab(p, 4.2 * k, 2.0 * k, 3.2 * k, x, y, mat, 0.6, 0.0, 0.7)
	cyl(p, 0.14 * k, 0.2 * k, 5.5 * k, Vector3(x + 4.4 * k, y + 1.2 * k, 0), Vector3(0, 0, -PI / 2 + 0.06), mat, 8)

static func ciws(p: Node3D, x: float, y: float, z: float) -> void:
	var m := mats()
	cyl(p, 0.9, 1.0, 1.2, Vector3(x, y + 0.6, z), Vector3.ZERO, m["white"])
	var dome := SphereMesh.new()
	dome.radius = 0.95
	dome.height = 2.4
	dome.radial_segments = 12
	dome.rings = 6
	_inst(p, dome, m["white"], Vector3(x, y + 2.2, z))
	cyl(p, 0.18, 0.18, 2.6, Vector3(x + 1.6, y + 1.7, z), Vector3(0, 0, -PI / 2), m["dark"], 6)

static func canisters(p: Node3D, x: float, y: float, z: float, rows: int, cols: int, length: float, r: float, yaw: float, tilt: float, mat: Material) -> void:
	var g := Node3D.new()
	g.position = Vector3(x, y, z)
	g.rotation = Vector3(0, yaw, tilt)
	p.add_child(g)
	for a in rows:
		for b in cols:
			box(g, length, r, r, 0, a * r * 1.05, (b - (cols - 1) * 0.5) * r * 1.05, mat)

static func vls(p: Node3D, x: float, y: float, nx: int, nz: int, cell: float) -> void:
	var m := mats()
	box(p, nx * cell + 0.6, 0.35, nz * cell + 0.6, x, y, 0, m["deck"])
	for i in nx:
		for j in nz:
			box(p, cell * 0.8, 0.06, cell * 0.8, x + (i - (nx - 1) * 0.5) * cell, y + 0.35, (j - (nz - 1) * 0.5) * cell, m["dark"], false)

static func aesa(p: Node3D, x: float, y: float, z: float, size: float, yaw: float) -> void:
	var b := BoxMesh.new()
	b.size = Vector3(0.25, size, size * 0.9)
	var mi := _inst(p, b, mats()["panel"], Vector3(x, y, z))
	mi.rotation = Vector3(0, yaw, 0.18)

static func mast(p: Node3D, x: float, y: float, h: float, base: float, top: float, mat: Material) -> void:
	cyl(p, top, base, h, Vector3(x, y + h * 0.5, 0), Vector3.ZERO, mat, 4)

static func radar(p: Node3D, x: float, y: float, w: float, h: float) -> Node3D:
	var r := Node3D.new()
	r.position = Vector3(x, y, 0)
	p.add_child(r)
	box(r, 0.3, h, w, 0, 0, 0, mats()["dark"])
	return r

static func helipad(p: Node3D, x: float, y: float, r: float) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = 0.04
	c.radial_segments = 24
	_inst(p, c, U.mat(Color(0.32, 0.34, 0.3), 0.9), Vector3(x, y, 0), false)
	var q := box(p, r * 1.2, 0.05, 0.5, x, y + 0.02, 0, mats()["white"], false)
	q.rotation.y = 0.0

static func numbers(p: Node3D, s: Dictionary, txt: String, x: float) -> void:
	for side: float in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = txt
		l.font_size = 160
		l.pixel_size = float(s["F"]) * 0.004
		l.outline_size = 0
		l.modulate = Color(0.92, 0.92, 0.9)
		l.shaded = true
		var hb := half_beam(s["L"], s["B"], x, s.get("transom", 0.86), s.get("entry", 0.12))
		l.position = Vector3(x, float(s["F"]) * 0.62, side * (hb + 0.08))
		l.rotation.y = 0.0 if side > 0 else PI
		p.add_child(l)

static func nav(p: Node3D, pos: Vector3, c: Color, size := 1.6) -> void:
	glow(p, pos, size, c, 4.0)

static func wake(p: Node3D, L: float, B: float) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(L * 1.6, B * 2.2)
	var mi := _inst(p, pm, mats()["wake"], Vector3(-L * 0.75, 0.25, 0), false)
	return mi

static func vessel(cls: String, hostile: bool) -> Node3D:
	var m := mats()
	var s: Dictionary = SHIP[cls]
	var g := Node3D.new()
	var F: float = s["F"]
	var L: float = s["L"]
	var B: float = s["B"]
	var sm: Material = m["pla"] if hostile else m["roc"]
	g.set_meta("L", L)
	g.set_meta("H", F + 20.0)
	var rad: Node3D = null
	match cls:
		"tuojiang":
			hull(g, s, m["camo"], 4.6, -4.6)
			hull(g, s, m["camo"], 4.6, 4.6)
			box(g, L * 0.86, 1.4, B, -L * 0.04, F - 0.2, 0, m["camo"])
			slab(g, 30, 6.8, 12.6, 2, F + 0.5, m["camo"], 0.66, 0, 0.78)
			box(g, 0.2, 1.1, 8.8, 15.6, F + 5.0, 0, m["glass"], false)
			mast(g, 4, F + 7.2, 5, 1.6, 0.3, m["camo"])
			gun(g, 22, F + 1.2, 76, m["camo"])
			canisters(g, -9, F + 1.0, -3.6, 2, 2, 6.4, 0.9, PI + 0.35, 0.3, m["camo"])
			canisters(g, -9, F + 1.0, 3.6, 2, 2, 6.4, 0.9, PI - 0.35, 0.3, m["camo"])
			ciws(g, -20, F + 1.2, 0)
			rad = radar(g, 4, F + 13.0, 3.0, 0.8)
			numbers(g, {"L": L, "B": 14.0, "F": F}, "6%02d" % (randi() % 20 + 18), 18)
		"kangding":
			hull(g, s, sm)
			slab(g, 50, 7.2, B * 0.84, -3, F, sm, 0.72, 0, 0.9)
			slab(g, 12, 4.0, 10, 15, F + 7.2, sm, 0.7, 0, 0.8)
			box(g, 0.2, 1.1, 7.2, 19.7, F + 9.4, 0, m["glass"], false)
			mast(g, 9, F + 11.2, 13, 3.2, 0.5, sm)
			slab(g, 7, 5.2, 6.2, -8, F + 7.2, sm, 0.58, 0, 0.8)
			gun(g, 36, deck_at(s, 36), 76, sm)
			canisters(g, -1, F + 7.3, -2.8, 2, 2, 6.2, 0.95, 0.5, 0.26, sm)
			canisters(g, -1, F + 7.3, 2.8, 2, 2, 6.2, 0.95, -0.5, 0.26, sm)
			slab(g, 16, 6.2, 11, -36, F, sm, 0.8, 0, 0.95)
			ciws(g, -38, F + 6.2, 0)
			helipad(g, -51, F + 0.3, 5.2)
			rad = radar(g, 9, F + 25.2, 4.2, 1.2)
			numbers(g, s, "12%02d" % (randi() % 9 + 1), 44)
		"t054a":
			hull(g, s, sm)
			gun(g, 50, deck_at(s, 50), 76, sm)
			vls(g, 39, deck_at(s, 39), 8, 4, 0.9)
			slab(g, 40, 7.6, B * 0.82, 8, F, sm, 0.74, 0, 0.9)
			slab(g, 11, 3.6, 10.4, 20, F + 7.6, sm, 0.72, 0, 0.8)
			box(g, 0.2, 1.1, 7.6, 24.4, F + 9.7, 0, m["glass"], false)
			mast(g, 14, F + 11.2, 9, 2.8, 0.6, sm)
			canisters(g, -14, F + 0.2, -3.2, 2, 2, 6.6, 0.95, 0.45, 0.26, sm)
			canisters(g, -14, F + 0.2, 3.2, 2, 2, 6.6, 0.95, -0.45, 0.26, sm)
			slab(g, 8, 6.2, 7.0, -4, F + 7.6, sm, 0.62, 0, 0.8)
			slab(g, 20, 6.4, B * 0.8, -30, F, sm, 0.78, 0, 0.94)
			ciws(g, -24, F + 6.4, -4.2)
			ciws(g, -24, F + 6.4, 4.2)
			helipad(g, -54, F + 0.3, 5.4)
			rad = radar(g, 14, F + 21.6, 5.6, 1.6)
			numbers(g, s, "5%02d" % (randi() % 80 + 10), 48)
		"t052d":
			hull(g, s, sm)
			gun(g, 58, deck_at(s, 58), 130, sm)
			vls(g, 45, deck_at(s, 45), 8, 4, 1.0)
			slab(g, 38, 9.6, B * 0.84, 18, F, sm, 0.76, 0, 0.9)
			slab(g, 12, 3.4, 12, 30, F + 9.6, sm, 0.72, 0, 0.8)
			box(g, 0.2, 1.2, 8.6, 34.8, F + 11.8, 0, m["glass"], false)
			aesa(g, 33.5, F + 6.6, -5.8, 5.2, -PI / 4)
			aesa(g, 33.5, F + 6.6, 5.8, 5.2, PI / 4)
			mast(g, 22, F + 13, 12, 3.4, 0.6, sm)
			slab(g, 10, 7, 8, -4, F, sm, 0.6, 0, 0.8)
			slab(g, 24, 9.0, B * 0.8, -22, F, sm, 0.76, 0, 0.9)
			aesa(g, -33.6, F + 6.2, -5.4, 4.8, -PI * 0.75)
			aesa(g, -33.6, F + 6.2, 5.4, 4.8, PI * 0.75)
			vls(g, -40, F, 8, 4, 1.0)
			slab(g, 14, 6.6, B * 0.8, -52, F, sm, 0.8, 0, 0.94)
			ciws(g, 38, deck_at(s, 38), 0)
			helipad(g, -68, F + 0.3, 5.6)
			rad = radar(g, 22, F + 27, 3.6, 1.2)
			numbers(g, s, "1%02d" % (randi() % 60 + 10), 58)
		"t055":
			hull(g, s, sm)
			gun(g, 72, deck_at(s, 72), 130, sm)
			vls(g, 56, deck_at(s, 56), 8, 8, 0.95)
			slab(g, 64, 11.5, B * 0.88, 14, F, sm, 0.78, 0, 0.9)
			var tower := cyl(g, 2.4, 6.2, 22, Vector3(20, F + 22.5, 0), Vector3(0, PI / 4, 0), sm, 4)
			tower.rotation.y = PI / 4
			for yaw: float in [PI / 4, -PI / 4, PI * 0.75, -PI * 0.75]:
				aesa(g, 20 + cos(yaw) * 3.6, F + 18.5, sin(yaw) * 3.6, 4.2, yaw)
			box(g, 0.2, 1.3, 10, 46.2, F + 10.2, 0, m["glass"], false)
			slab(g, 12, 6.2, 9, -24, F, sm, 0.6, 0, 0.8)
			vls(g, -42, F, 8, 6, 0.95)
			slab(g, 18, 7.4, B * 0.82, -60, F, sm, 0.8, 0, 0.94)
			ciws(g, 50, deck_at(s, 50), 0)
			helipad(g, -79, F + 0.3, 6.2)
			numbers(g, s, "10%d" % (randi() % 8 + 1), 74)
		"t075":
			hull(g, s, sm)
			box(g, L * 0.98, 1.0, B, -L * 0.01, F + 0.5, 0, m["deck"])
			slab(g, 44, 16, 8.5, 14, F + 1, sm, 0.72, B * 0.5 - 5.2, 0.86)
			box(g, 0.2, 1.4, 6, 36.3, F + 13, B * 0.5 - 5.2, m["glass"], false)
			for i in 6:
				helipad(g, -96 + i * 34, F + 1.55, 6.4)
			ciws(g, 102, F + 1.5, -B * 0.5 + 3)
			ciws(g, -108, F + 1.5, B * 0.5 - 3)
			for i in 3:
				var h := heli("z8", true)
				h.position = Vector3(-70 + i * 40, F + 1.5 + 2.2, -4)
				h.rotation.y = PI
				g.add_child(h)
			rad = radar(g, 18, F + 31.5, 4.8, 1.3)
			numbers(g, s, "3%d" % (randi() % 3 + 1), 96)
		"boxship":
			hull(g, s, U.mat(Color(0.2, 0.22, 0.3), 0.6, 0.2))
			slab(g, 16, 20, B * 0.9, -88, F, m["white"], 0.96, 0, 0.98)
			box(g, 0.2, 2, B * 0.8, -79.8, F + 17, 0, m["glass"], false)
			var cols := [Color(0.6, 0.15, 0.12), Color(0.12, 0.3, 0.5), Color(0.75, 0.6, 0.2), Color(0.3, 0.45, 0.3), Color(0.55, 0.55, 0.55)]
			var x := -70.0
			while x < 92.0:
				var hgt := 2 + randi() % 4
				box(g, 12.2, 2.6 * hgt, B * 0.86, x, F, 0, U.mat(cols[randi() % cols.size()], 0.6, 0.3))
				x += 13.4
	if rad:
		g.set_meta("radar", rad)
	g.set_meta("wake", wake(g, L, B))
	var mt := F + 22.0
	nav(g, Vector3(L * 0.1, mt, 0), Color(1, 1, 1), 2.0)
	nav(g, Vector3(-L * 0.45, F + 3, 0), Color(1, 1, 1), 1.6)
	nav(g, Vector3(L * 0.05, F + 8, B * 0.45), Color(0.1, 1, 0.2), 1.6)
	nav(g, Vector3(L * 0.05, F + 8, -B * 0.45), Color(1, 0.1, 0.05), 1.6)
	g.set_meta("muzzle", Vector3(L * 0.15, F + 8.0, 0))
	return g

# ---------------------------------------------------------------- aircraft

static func store(p: Node3D, x: float, y: float, z: float, length: float, r: float, mat: Material = null) -> void:
	var mm: Material = mat if mat else mats()["white"]
	lathe(p, [[x + length * 0.5 + r * 3.0, 0.0], [x + length * 0.5, r], [x - length * 0.5, r], [x - length * 0.5 - 0.01, 0.0]], 6, mm)

static func aircraft(type: String, hostile: bool) -> Node3D:
	var m := mats()
	var g := Node3D.new()
	var body := Node3D.new()
	g.add_child(body)
	var engines: Array = []
	var tip := 4.7
	var tip_x := -3.6
	var sc := 1.25
	match type:
		"f16v":
			var mm: Material = m["jet_roc"]
			lathe(body, [[7.6, 0.0], [7.0, 0.22], [5.6, 0.5], [3.6, 0.74], [0.0, 0.84], [-5.0, 0.84], [-6.8, 0.6], [-7.4, 0.52]], 14, mm)
			box(body, 2.8, 0.9, 1.1, 2.6, -1.25, 0, mm)
			plate(body, mirror([[4.4, 0.0], [0.6, 1.2], [-1.2, 1.3]]), 0.12, 0.1, mm)
			plate(body, mirror([[0.4, 0.8], [-3.3, 4.7], [-4.4, 4.7], [-3.6, 0.8]]), 0.16, 0.0, mm)
			plate(body, mirror([[-5.2, 0.6], [-6.9, 2.8], [-7.6, 2.8], [-7.3, 0.6]]), 0.12, -0.1, mm)
			fin(body, pts([[-4.4, 0.7], [-6.6, 4.2], [-7.5, 4.2], [-7.3, 0.7]]), 0.14, mm)
			lathe(body, [[5.4, 0.0], [4.6, 0.48], [3.6, 0.5], [2.8, 0.0]], 10, m["canopy"], Vector3(0, 0.62, 0), 1.0, 0.85)
			for z: float in [4.75, -4.75, 3.0, -3.0]:
				store(body, -3.0, -0.3 if absf(z) < 4.0 else 0.0, z, 3.2, 0.1)
			engines.append(Vector3(-7.7, 0, 0))
		"m2000":
			var mm2: Material = m["jet_roc2"]
			lathe(body, [[7.4, 0.0], [6.6, 0.22], [5.0, 0.55], [3.0, 0.78], [-4.0, 0.8], [-6.4, 0.62], [-6.9, 0.55]], 14, mm2)
			plate(body, mirror([[1.6, 0.7], [-5.3, 4.5], [-6.1, 4.5], [-6.1, 0.7]]), 0.16, -0.05, mm2)
			fin(body, pts([[-2.6, 0.7], [-6.0, 4.6], [-6.9, 4.6], [-6.7, 0.7]]), 0.14, mm2)
			lathe(body, [[5.2, 0.0], [4.4, 0.46], [3.4, 0.48], [2.6, 0.0]], 10, m["canopy"], Vector3(0, 0.6, 0), 1.0, 0.85)
			store(body, -4.4, -0.2, 3.6, 2.9, 0.1)
			store(body, -4.4, -0.2, -3.6, 2.9, 0.1)
			tip = 4.5
			tip_x = -5.6
			engines.append(Vector3(-7.1, 0, 0))
		"idf":
			var mm3: Material = m["jet_roc"]
			lathe(body, [[7.2, 0.0], [6.4, 0.24], [4.8, 0.55], [2.8, 0.82], [-4.0, 0.95], [-6.4, 0.8]], 14, mm3)
			for z: float in [1.05, -1.05]:
				box(body, 3.4, 1.0, 0.7, 1.6, -0.65, z, mm3)
			plate(body, mirror([[0.8, 0.9], [-2.9, 4.3], [-3.9, 4.3], [-3.6, 0.9]]), 0.16, 0.0, mm3)
			plate(body, mirror([[-4.6, 0.7], [-6.1, 2.6], [-6.8, 2.6], [-6.6, 0.7]]), 0.12, 0.0, mm3)
			fin(body, pts([[-3.8, 0.8], [-5.8, 3.8], [-6.6, 3.8], [-6.5, 0.8]]), 0.14, mm3)
			lathe(body, [[5.0, 0.0], [4.2, 0.48], [3.2, 0.5], [2.4, 0.0]], 10, m["canopy"], Vector3(0, 0.68, 0), 1.0, 0.85)
			store(body, -2.6, -0.4, 2.6, 4.2, 0.24, m["jet_roc2"])
			store(body, -2.6, -0.4, -2.6, 4.2, 0.24, m["jet_roc2"])
			tip = 4.3
			tip_x = -3.3
			engines.append(Vector3(-6.6, 0, 0.42))
			engines.append(Vector3(-6.6, 0, -0.42))
		"j16":
			var mm4: Material = m["jet_pla"]
			lathe(body, [[11.0, 0.0], [10.0, 0.3], [8.0, 0.68], [5.0, 0.95], [2.0, 1.0], [-5.0, 0.85], [-8.0, 0.5]], 14, mm4)
			for z: float in [1.3, -1.3]:
				lathe(body, [[3.4, 0.62], [0.0, 0.74], [-9.2, 0.7], [-10.0, 0.58]], 12, mm4, Vector3(0, -0.5, z))
				fin(body, pts([[-5.0, 0.9], [-7.9, 4.6], [-9.0, 4.6], [-8.6, 0.9]]), 0.16, mm4, Vector3(0, 0, z * 1.45))
			plate(body, mirror([[7.0, 0.0], [3.6, 1.5], [0.4, 1.8]]), 0.14, 0.1, mm4)
			plate(body, mirror([[2.8, 1.6], [-5.4, 7.4], [-6.6, 7.4], [-6.0, 1.6]]), 0.18, 0.0, mm4)
			plate(body, mirror([[-7.4, 2.0], [-9.6, 4.6], [-10.4, 4.6], [-10.2, 2.0]]), 0.14, -0.45, mm4)
			lathe(body, [[8.4, 0.0], [7.4, 0.56], [5.6, 0.6], [4.6, 0.0]], 10, m["canopy"], Vector3(0, 0.8, 0), 1.0, 0.85)
			store(body, -1.6, -0.5, 4.2, 4.6, 0.26, m["stealth"])
			store(body, -1.6, -0.5, -4.2, 4.6, 0.26, m["stealth"])
			store(body, -4.8, 0.0, 7.4, 3.6, 0.1)
			store(body, -4.8, 0.0, -7.4, 3.6, 0.1)
			tip = 7.4
			tip_x = -5.8
			sc = 1.2
			engines.append(Vector3(-10.2, -0.5, 1.3))
			engines.append(Vector3(-10.2, -0.5, -1.3))
		"j20":
			var mm5: Material = m["stealth"]
			lathe(body, [[10.5, 0.0], [9.4, 0.3], [7.0, 0.75], [4.0, 1.0], [-6.0, 1.05], [-9.2, 0.7]], 6, mm5)
			for z: float in [1.2, -1.2]:
				box(body, 3.0, 0.9, 1.0, 3.4, -0.65, z, mm5)
			plate(body, mirror([[4.6, 0.9], [2.6, 3.3], [1.7, 3.3], [2.0, 0.9]]), 0.12, 0.25, mm5)
			plate(body, mirror([[1.4, 1.2], [-5.6, 6.6], [-6.8, 6.6], [-6.8, 1.2]]), 0.16, 0.0, mm5)
			for z: float in [1.5, -1.5]:
				fin(body, pts([[-5.0, 0.6], [-7.6, 3.0], [-8.4, 3.0], [-8.2, 0.6]]), 0.14, mm5, Vector3(0, 0, z), -0.4 if z > 0 else 0.4)
			lathe(body, [[8.0, 0.0], [7.0, 0.55], [5.2, 0.58], [4.2, 0.0]], 10, m["gold"], Vector3(0, 0.85, 0), 1.0, 0.8)
			tip = 6.6
			tip_x = -6.2
			sc = 1.2
			engines.append(Vector3(-9.4, 0, 0.7))
			engines.append(Vector3(-9.4, 0, -0.7))
		"wl2":
			var mm6: Material = m["uav"]
			lathe(body, [[5.6, 0.0], [5.1, 0.42], [3.6, 0.62], [-1.5, 0.55], [-4.8, 0.25]], 12, mm6)
			plate(body, mirror([[0.7, 0.4], [0.3, 10.2], [-0.6, 10.2], [-0.9, 0.4]]), 0.14, 0.45, mm6)
			for z: float in [1.0, -1.0]:
				fin(body, pts([[-3.0, 0.0], [-4.4, 2.6], [-5.0, 2.6], [-4.8, 0.0]]), 0.1, mm6, Vector3(0, 0.3, 0), z * 0.75)
			for z: float in [3.2, -3.2, 5.6, -5.6]:
				store(body, -0.6, -0.35, z, 1.6, 0.09, m["stealth"])
			var prop := glow(body, Vector3(-5.0, 0, 0), 2.4, Color(0.6, 0.62, 0.65, 0.25), 0.6)
			g.set_meta("prop", prop)
			tip = 10.2
			tip_x = -0.4
			sc = 1.3
	nav(body, Vector3(tip_x, 0.05, tip), Color(0.1, 1, 0.2), 0.9)
	nav(body, Vector3(tip_x, 0.05, -tip), Color(1, 0.1, 0.05), 0.9)
	if hostile:
		nav(body, Vector3(-2, 1.0, 0), Color(1, 0.1, 0.05), 0.7)
	body.scale = Vector3.ONE * sc
	var glows: Array = []
	for e: Vector3 in engines:
		glows.append(glow(body, e, 2.2, Color(1.0, 0.55, 0.25, 0.9), 3.2))
	g.set_meta("engines", glows)
	return g

static func flight(type: String, n: int, hostile: bool) -> Node3D:
	var root := Node3D.new()
	var spacing := 34.0 if type == "wl2" else 30.0 if type == "j16" or type == "j20" else 24.0
	var members: Array = []
	for i in n:
		var j := aircraft(type, hostile)
		var side := 0 if i == 0 else (1 if i % 2 else -1) * ceili(i / 2.0)
		j.position = Vector3(-absf(side) * spacing * 0.7, randf_range(-2, 2), side * spacing)
		root.add_child(j)
		members.append(j)
	root.set_meta("members", members)
	root.set_meta("L", spacing * 2.0)
	root.set_meta("H", 10.0)
	root.set_meta("muzzle", Vector3(0, -1, 0))
	return root

static func heli(type: String, hostile: bool) -> Node3D:
	var m := mats()
	var g := Node3D.new()
	var mm: Material = m["jet_pla"] if hostile else m["jet_roc"]
	var k := 1.45 if type == "z8" else 1.0
	lathe(g, [[3.8 * k, 0.0], [3.3 * k, 0.9 * k], [1.4 * k, 1.35 * k], [-1.8 * k, 1.25 * k], [-3.6 * k, 0.6 * k]], 12, mm)
	cyl(g, 0.22 * k, 0.5 * k, 7.5 * k, Vector3(-6.8 * k, 0.5 * k, 0), Vector3(0, 0, PI / 2), mm, 8)
	fin(g, pts([[-9.6 * k, 0.3 * k], [-10.6 * k, 2.6 * k], [-11.2 * k, 2.6 * k], [-10.6 * k, 0.3 * k]]), 0.12, mm)
	lathe(g, [[3.9 * k, 0.0], [3.2 * k, 0.8 * k], [2.0 * k, 0.85 * k], [1.4 * k, 0.0]], 10, m["canopy"], Vector3(0, 0.3 * k, 0))
	box(g, 2.6 * k, 0.7 * k, 1.4 * k, -0.4 * k, 1.2 * k, 0, mm)
	for z: float in [1.0, -1.0]:
		box(g, 4.6 * k, 0.12, 0.12, 0.2, -1.75 * k, z * 1.1 * k, m["dark"], false)
	var rotor := Node3D.new()
	rotor.position = Vector3(-0.2 * k, 2.15 * k, 0)
	g.add_child(rotor)
	var nb := 6 if type == "z8" else 4
	for i in nb:
		var piv := Node3D.new()
		piv.rotation.y = TAU * i / nb
		rotor.add_child(piv)
		box(piv, 8.0 * k, 0.06, 0.45, 4.0 * k, 0, 0, m["dark"], false)
	g.set_meta("rotor", rotor)
	nav(g, Vector3(0, -1.5 * k, 0), Color(1, 0.08, 0.04), 1.0)
	g.set_meta("L", 18.0 * k)
	g.set_meta("H", 5.0)
	g.set_meta("muzzle", Vector3(0, -1.5, 0))
	return g

static func rv_cluster(n: int) -> Node3D:
	var root := Node3D.new()
	var members: Array = []
	for i in n:
		var mnode := Node3D.new()
		var cone := ConeMesh_make()
		_inst(mnode, cone, mats()["dark"])
		glow(mnode, Vector3.ZERO, 9.0, Color(1.0, 0.55, 0.25), 5.0)
		mnode.position = Vector3(randf_range(-60, 60), randf_range(-20, 20), randf_range(-60, 60))
		root.add_child(mnode)
		members.append(mnode)
	root.set_meta("members", members)
	root.set_meta("L", 120.0)
	root.set_meta("H", 20.0)
	root.set_meta("muzzle", Vector3.ZERO)
	return root

static func ConeMesh_make() -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = 0.6
	c.height = 3.2
	c.radial_segments = 10
	return c

# ---------------------------------------------------------------- army vehicles on the quay

static func wheels(p: Node3D, xs: Array, z: float, r: float) -> void:
	var m := mats()
	for x: float in xs:
		for s: float in [1.0, -1.0]:
			cyl(p, r, r, 0.6, Vector3(x, r, s * z), Vector3(PI / 2, 0, 0), m["tire"], 14)

static func ground(type: String) -> Node3D:
	var m := mats()
	var g := Node3D.new()
	box(g, 12.4, 1.2, 2.7, -0.6, 1.3, 0, m["army"])
	slab(g, 2.8, 2.5, 2.8, 5.2, 1.3, m["army"], 0.86, 0, 0.82)
	box(g, 0.1, 0.8, 2.2, 6.48, 2.6, 0, m["glass"], false)
	wheels(g, [-4.6, -2.8, 1.8, 3.8], 1.3, 0.62)
	nav(g, Vector3(6.6, 1.7, 1.0), Color(1, 0.95, 0.8), 0.6)
	nav(g, Vector3(6.6, 1.7, -1.0), Color(1, 0.95, 0.8), 0.6)
	var piv := Node3D.new()
	g.add_child(piv)
	var muzzle := Vector3.ZERO
	match type:
		"hf":
			piv.position = Vector3(-6.2, 2.6, 0)
			for r in 2:
				for c in 2:
					box(piv, 9.6, 0.86, 0.86, 4.8, r * 0.92, (c - 0.5) * 0.92, m["army"])
			piv.rotation.z = 0.52
			muzzle = Vector3(-6.2 + cos(0.52) * 9.7, 2.6 + sin(0.52) * 9.7, 0)
		"tk3":
			piv.position = Vector3(-6.2, 2.6, 0)
			for r in 2:
				for c in 2:
					box(piv, 7.2, 1.1, 1.1, 3.6, r * 1.16, (c - 0.5) * 1.16, m["army"])
			piv.rotation.z = 1.2
			muzzle = Vector3(-6.2 + cos(1.2) * 7.3, 2.6 + sin(1.2) * 7.3, 0)
			var rd := Node3D.new()
			rd.position = Vector3(0, 0, -9)
			g.add_child(rd)
			box(rd, 9, 1.2, 2.6, 0, 1.3, 0, m["army"])
			wheels(rd, [-3.0, 3.0], 1.2, 0.6)
			var pv := Node3D.new()
			pv.position = Vector3(-1, 2.6, 0)
			rd.add_child(pv)
			var panel := box(pv, 0.4, 4.2, 5.4, 0, 0, 0, m["panel"])
			panel.rotation.z = -0.2
			g.set_meta("radar", pv)
		_:
			piv.position = Vector3(-5.8, 2.6, 0)
			box(piv, 4.4, 1.7, 2.5, 2.2, 0, 0, m["army"])
			box(piv, 0.05, 1.5, 2.3, 4.42, 0.1, 0, m["dark"], false)
			piv.rotation.z = 0.62
			muzzle = Vector3(-5.8 + cos(0.62) * 4.5, 2.6 + sin(0.62) * 4.5, 0)
	g.set_meta("muzzle", muzzle)
	g.set_meta("L", 14.0)
	g.set_meta("H", 4.0)
	return g

# ---------------------------------------------------------------- munitions

static func munition(look: String) -> Node3D:
	var m := mats()
	var g := Node3D.new()
	var length := 5.0
	var r := 0.28
	var mat: Material = m["white"]
	match look:
		"hf2", "harpoon":
			length = 4.8
			r = 0.3
		"hf3":
			length = 6.1
			r = 0.32
		"tk":
			length = 5.3
			r = 0.3
		"aim120":
			length = 3.7
			r = 0.09
		"torpedo":
			length = 2.6
			r = 0.16
			mat = m["dark"]
		"rocket":
			length = 3.0
			r = 0.12
			mat = m["army"]
		"yj":
			length = 6.0
			r = 0.32
			mat = m["pla"]
		"df":
			length = 9.0
			r = 0.5
			mat = m["dark"]
		"shell":
			length = 0.7
			r = 0.07
			mat = m["dark"]
	var k := 2.2  # drawn a little larger so they read from the battle camera
	lathe(g, [[length * 0.5 * k + r * 3.0 * k, 0.0], [length * 0.5 * k, r * k], [-length * 0.5 * k, r * k], [-length * 0.5 * k - 0.01, 0.0]], 8, mat)
	if look != "shell":
		for i in 4:
			var piv := Node3D.new()
			piv.rotation.x = TAU * i / 4.0
			g.add_child(piv)
			box(piv, length * 0.16 * k, r * 2.2 * k, 0.05 * k, -length * 0.42 * k, r * k * 0.5, 0, mat, false)
	return g
