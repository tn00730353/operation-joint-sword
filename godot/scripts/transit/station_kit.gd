class_name StationKit
extends RefCounted
## Building blocks for walkable stations: boxes, stairs, escalators, fare gates, glass and signs.
## Everything of one finish is merged into a single mesh, and solid parts get matching collision.
## UVs are in metres in the station's own frame, so floor tiles and wall panels keep their real size.

static var _m := {}

var root: Node3D
var body: StaticBody3D
var _st := {}
var lights := 0

func _init(r: Node3D) -> void:
	root = r
	body = StaticBody3D.new()
	body.collision_layer = 1
	root.add_child(body)

# ------------------------------------------------------------ finishes
static func mat(n: String) -> Material:
	if _m.is_empty():
		_init_mats()
	if not _m.has(n):
		return _m["wall"]
	return _m[n]

static func _tile(base: Color, grout: Color, tile: Vector2, rough: float, metal := 0.0, line := 0.006, speckle := 0.08, vary := 0.05) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/tile.gdshader")
	m.set_shader_parameter("base", Vector3(base.r, base.g, base.b))
	m.set_shader_parameter("grout", Vector3(grout.r, grout.g, grout.b))
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("line_w", line)
	m.set_shader_parameter("speckle", speckle)
	m.set_shader_parameter("vary", vary)
	return m

static func _std(c: Color, rough: float, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m

static func _init_mats() -> void:
	# polished grey granite on the concourse, a darker one on platforms
	_m["floor"] = _tile(Color(0.66, 0.65, 0.62), Color(0.45, 0.45, 0.44), Vector2(0.8, 0.8), 0.22, 0.0, 0.004, 0.18)
	_m["floor_dark"] = _tile(Color(0.36, 0.37, 0.38), Color(0.24, 0.24, 0.25), Vector2(0.6, 0.6), 0.28, 0.0, 0.004, 0.22)
	_m["paving"] = _tile(Color(0.55, 0.5, 0.46), Color(0.36, 0.33, 0.3), Vector2(0.3, 0.3), 0.7, 0.0, 0.01, 0.2, 0.15)
	# vitreous enamel wall panels and a band in the line colour
	_m["wall"] = _tile(Color(0.86, 0.87, 0.86), Color(0.62, 0.63, 0.63), Vector2(1.2, 0.6), 0.3, 0.0, 0.003, 0.02, 0.02)
	_m["wall_grey"] = _tile(Color(0.55, 0.56, 0.57), Color(0.4, 0.4, 0.41), Vector2(1.2, 0.6), 0.35, 0.1, 0.003, 0.03, 0.02)
	# aluminium slat ceiling
	_m["ceil"] = _tile(Color(0.62, 0.63, 0.64), Color(0.08, 0.08, 0.09), Vector2(0.2, 50.0), 0.4, 0.6, 0.02, 0.0, 0.0)
	_m["concrete"] = _tile(Color(0.46, 0.46, 0.45), Color(0.38, 0.38, 0.37), Vector2(1.5, 1.2), 0.92, 0.0, 0.004, 0.25, 0.08)
	_m["tactile"] = _tile(Color(0.93, 0.74, 0.08), Color(0.75, 0.58, 0.05), Vector2(0.3, 0.3), 0.6, 0.0, 0.01, 0.1)
	_m["steel"] = _std(Color(0.74, 0.75, 0.77), 0.22, 0.9)
	_m["steel_dark"] = _std(Color(0.3, 0.31, 0.33), 0.35, 0.8)
	_m["dark"] = _std(Color(0.06, 0.06, 0.065), 0.9)
	_m["rubber"] = _std(Color(0.04, 0.04, 0.045), 0.55)
	_m["rail"] = _std(Color(0.5, 0.48, 0.46), 0.3, 0.9)
	_m["sleeper"] = _std(Color(0.42, 0.41, 0.39), 0.9)
	_m["light"] = _std(Color(0.96, 0.97, 1.0), 0.5, 0.0, 3.0)
	_m["light_warm"] = _std(Color(1.0, 0.9, 0.75), 0.5, 0.0, 2.6)
	_m["sign"] = _std(Color(0.13, 0.14, 0.15), 0.4, 0.2)
	_m["sign_yellow"] = _std(Color(0.98, 0.76, 0.0), 0.4, 0.0, 0.35)
	_m["sign_white"] = _std(Color(0.95, 0.95, 0.95), 0.4, 0.0, 0.6)
	_m["gate"] = _std(Color(0.78, 0.79, 0.8), 0.3, 0.7)
	_m["gate_top"] = _std(Color(0.12, 0.12, 0.13), 0.2, 0.2)
	_m["flap"] = _std(Color(0.85, 0.1, 0.1, 0.8), 0.2, 0.0, 0.4)
	_m["screen"] = _std(Color(0.1, 0.35, 0.8), 0.3, 0.0, 1.6)
	_m["red"] = _std(Color(0.89, 0.0, 0.17), 0.4, 0.0, 0.3)
	_m["orange"] = _std(Color(0.98, 0.55, 0.1), 0.4, 0.0, 0.3)
	var g := StandardMaterial3D.new()
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.62, 0.72, 0.74, 0.16)
	g.roughness = 0.04
	g.metallic = 0.3
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m["glass"] = g
	var g2 := g.duplicate() as StandardMaterial3D
	g2.albedo_color = Color(0.3, 0.42, 0.45, 0.4)
	_m["glass_tint"] = g2
	# big polished granite slabs in the ticket hall of 美麗島
	_m["granite"] = _tile(Color(0.74, 0.71, 0.66), Color(0.55, 0.53, 0.5), Vector2(1.2, 1.2), 0.3, 0.0, 0.003, 0.3, 0.06)
	_m["granite_dark"] = _tile(Color(0.2, 0.19, 0.19), Color(0.12, 0.12, 0.12), Vector2(1.2, 1.2), 0.12, 0.0, 0.003, 0.3, 0.05)
	_m["ceil_dark"] = _tile(Color(0.16, 0.16, 0.17), Color(0.09, 0.09, 0.1), Vector2(1.2, 1.2), 0.6, 0.3, 0.004, 0.02, 0.02)
	_m["plaster"] = _tile(Color(0.9, 0.89, 0.86), Color(0.9, 0.89, 0.86), Vector2(4.0, 4.0), 0.8, 0.0, 0.001, 0.02, 0.0)
	# the 1941 Kaohsiung station: warm beige render and dark glazed roof tiles
	_m["khh_beige"] = _tile(Color(0.84, 0.77, 0.62), Color(0.72, 0.66, 0.53), Vector2(2.4, 0.9), 0.85, 0.0, 0.003, 0.08, 0.04)
	_m["khh_roof"] = _tile(Color(0.22, 0.25, 0.25), Color(0.14, 0.15, 0.15), Vector2(0.35, 0.3), 0.45, 0.2, 0.02, 0.1, 0.06)
	var esc := ShaderMaterial.new()
	esc.shader = load("res://shaders/escalator.gdshader")
	_m["esc_up"] = esc
	var esc2 := esc.duplicate() as ShaderMaterial
	esc2.set_shader_parameter("speed", -0.5)
	_m["esc_down"] = esc2

# ------------------------------------------------------------ geometry
## The mobile renderer lights each mesh with at most 8 lights, so geometry is
## kept in cells about one light apart and every cell gets its own lights.
const CELL := 12.0
func _tool(m: String, at := Vector3.ZERO) -> SurfaceTool:
	var key := "%s|%d|%d|%d" % [m, floori(at.x / CELL), floori(at.y / 5.0), floori(at.z / CELL)]
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[key] = st
	return _st[key]

static func _uv(v: Vector3, n: Vector3) -> Vector2:
	var a := n.abs()
	if a.y >= a.x and a.y >= a.z:
		return Vector2(v.x, v.z)
	if a.x >= a.z:
		return Vector2(v.z, -v.y)
	return Vector2(v.x, -v.y)

## A box centred at c with size s, turned by b. faces skips sides: bit 0 +x, 1 -x, 2 +y, 3 -y, 4 +z, 5 -z.
func box(c: Vector3, s: Vector3, m: String, collide := true, b := Basis.IDENTITY, skip := 0) -> void:
	var h := s * 0.5
	var ax := [b.x, b.y, b.z]
	var dirs := [[0, 1.0], [0, -1.0], [1, 1.0], [1, -1.0], [2, 1.0], [2, -1.0]]
	for fi in 6:
		if skip & (1 << fi):
			continue
		var k: int = dirs[fi][0]
		var sg: float = dirs[fi][1]
		var n: Vector3 = (ax[k] as Vector3) * sg
		var u: Vector3 = ax[(k + 1) % 3]
		var w: Vector3 = ax[(k + 2) % 3]
		var hn: float = h[k]
		var hu: float = h[(k + 1) % 3]
		var hw: float = h[(k + 2) % 3]
		var cc := c + n * hn
		# Godot's front faces are the clockwise ones seen from outside
		var idx := [0, 2, 1, 0, 3, 2] if sg > 0.0 else [0, 1, 2, 0, 2, 3]
		# long faces are cut into pieces so the lights along them all reach
		var nu := maxi(1, ceili(hu * 2.0 / CELL))
		var nw := maxi(1, ceili(hw * 2.0 / CELL))
		for iu in nu:
			for iw in nw:
				var u0 := -hu + hu * 2.0 * iu / nu
				var u1 := -hu + hu * 2.0 * (iu + 1) / nu
				var w0 := -hw + hw * 2.0 * iw / nw
				var w1 := -hw + hw * 2.0 * (iw + 1) / nw
				var p := [cc + u * u0 + w * w0, cc + u * u1 + w * w0, cc + u * u1 + w * w1, cc + u * u0 + w * w1]
				var st := _tool(m, cc + u * (u0 + u1) * 0.5 + w * (w0 + w1) * 0.5)
				for i: int in idx:
					st.set_normal(n)
					st.set_uv(_uv(p[i], n))
					st.add_vertex(p[i])
	if collide:
		solid(c, s, b)

## Collision only.
func solid(c: Vector3, s: Vector3, b := Basis.IDENTITY, on: StaticBody3D = null) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	cs.transform = Transform3D(b, c)
	(on if on else body).add_child(cs)
	return cs

## A flat quad (one sided) with corners a, b, c, d counter-clockwise seen from the front.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, m: String) -> void:
	var st := _tool(m, (a + b + c + d) * 0.25)
	var n := (b - a).cross(c - a).normalized()
	# Godot draws clockwise faces as the front, so wind the corners the other way round
	for p: Vector3 in [a, c, b, a, d, c]:
		st.set_normal(n)
		st.set_uv(_uv(p, n))
		st.add_vertex(p)

## A vertical cylinder (columns): centre of the base, radius, height.
func column(base: Vector3, r: float, h: float, m: String, seg := 16, collide := true) -> void:
	var st := _tool(m, base)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var p := [base + d0 * r, base + d1 * r, base + d1 * r + Vector3(0, h, 0), base + d0 * r + Vector3(0, h, 0)]
		var ns := [d0, d1, d1, d0]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(ns[k])
			st.set_uv(Vector2(r * (a0 if k in [0, 3] else a1), -(p[k] as Vector3).y))
			st.add_vertex(p[k])
	if collide:
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = r
		cy.height = h
		cs.shape = cy
		cs.position = base + Vector3(0, h * 0.5, 0)
		body.add_child(cs)

static func _flat(dir: Vector3) -> Basis:
	var x := Vector3(dir.x, 0, dir.z).normalized()
	return Basis(x, Vector3.UP, x.cross(Vector3.UP).normalized())

## Fixed stairs from top (middle of the top edge) going down along dir. Returns the run length.
## Steps are 16 cm by 30 cm like Taiwan's metro stairs, with a dark anti-slip nosing on each.
func stairs(top: Vector3, dir: Vector3, drop: float, width: float, m := "floor", rails := true) -> float:
	var n := maxi(1, ceili(drop / 0.165))
	var rise := drop / n
	var tread := 0.3
	var run := n * tread
	var b := _flat(dir)
	var fx := b.x
	var side := b.z
	for i in n:
		var y := top.y - (i + 1) * rise
		var c := top + fx * (tread * (i + 0.5)) + Vector3(0, 0, 0)
		c.y = y - 0.2
		box(c, Vector3(tread, 0.4, width), m, false, b, 0)
		var nose := top + fx * (tread * i + 0.03)
		nose.y = y + 0.004
		box(nose, Vector3(0.05, 0.012, width - 0.02), "rubber", false, b)
	# one smooth ramp for walking; its top face runs along the step noses
	var slope := atan2(drop, run)
	var rb := b.rotated(side.normalized(), -slope)
	var mid := top + fx * (run * 0.5) - Vector3(0, drop * 0.5 + rise * 0.5, 0)
	solid(mid - rb.y * 0.25, Vector3(sqrt(run * run + drop * drop) + 0.2, 0.5, width), rb)
	if rails:
		for sd: float in [-1.0, 1.0]:
			var a := top + side * (sd * (width * 0.5 - 0.05)) + Vector3(0, 0.9, 0)
			var e := a + fx * run - Vector3(0, drop, 0)
			_bar(a, e, 0.025, "steel")
	return run

func _bar(a: Vector3, e: Vector3, r: float, m: String) -> void:
	var d := e - a
	var L := d.length()
	if L < 0.01:
		return
	var x := d / L
	var up := Vector3.UP if absf(x.y) < 0.95 else Vector3.RIGHT
	var z := x.cross(up).normalized()
	var y := z.cross(x).normalized()
	box((a + e) * 0.5, Vector3(L, r * 2.0, r * 2.0), m, false, Basis(x, y, z))

## An escalator from top going down along dir: 30 degrees, a flat 1.2 m at each end,
## glass balustrades with black handrails. Its moving steps carry you at 0.5 m/s.
func escalator(top: Vector3, dir: Vector3, drop: float, up: bool) -> float:
	var b := _flat(dir)
	var fx := b.x
	var side := b.z
	var slope := deg_to_rad(30.0)
	var inc := drop / tan(slope)
	var flat := 1.2
	var run := inc + flat * 2.0
	var w := 1.0
	var sm := "esc_up" if up else "esc_down"
	var len_inc := drop / sin(slope)
	var rb := b.rotated(side.normalized(), -slope)
	var a0 := top
	var a1 := top + fx * flat
	var a2 := a1 + fx * inc - Vector3(0, drop, 0)
	var a3 := a2 + fx * flat
	# moving tread: a scrolling grooved surface
	box(a0 + fx * (flat * 0.5) - Vector3(0, 0.02, 0), Vector3(flat, 0.04, w), sm, false, b)
	box((a1 + a2) * 0.5 - rb.y * 0.02, Vector3(len_inc, 0.04, w), sm, false, rb)
	box(a2 + fx * (flat * 0.5) - Vector3(0, 0.02, 0), Vector3(flat, 0.04, w), sm, false, b)
	# truss and skirts
	box((a1 + a2) * 0.5 - rb.y * 0.55, Vector3(len_inc + 1.0, 1.0, w + 0.5), "steel", false, rb)
	for sd: float in [-1.0, 1.0]:
		var o := side * (sd * (w * 0.5 + 0.1))
		box(a0 + o + fx * (flat * 0.5) + Vector3(0, 0.45, 0), Vector3(flat, 0.9, 0.02), "glass", false, b)
		box((a1 + a2) * 0.5 + o + rb.y * 0.45, Vector3(len_inc, 0.9, 0.02), "glass", false, rb)
		box(a2 + o + fx * (flat * 0.5) + Vector3(0, 0.45, 0), Vector3(flat, 0.9, 0.02), "glass", false, b)
		box(a0 + o + fx * (flat * 0.5) + Vector3(0, 0.05, 0), Vector3(flat, 0.1, 0.12), "steel", false, b)
		box((a1 + a2) * 0.5 + o + rb.y * 0.05, Vector3(len_inc, 0.1, 0.12), "steel", false, rb)
		box(a2 + o + fx * (flat * 0.5) + Vector3(0, 0.05, 0), Vector3(flat, 0.1, 0.12), "steel", false, b)
		var h := Vector3(0, 0.95, 0)
		_bar(a0 - fx * 0.4 + o + h, a1 + o + h, 0.04, "rubber")
		_bar(a1 + o + h, a2 + o + h, 0.04, "rubber")
		_bar(a2 + o + h, a3 + fx * 0.4 + o + h, 0.04, "rubber")
		solid((a1 + a2) * 0.5 + o * 1.6 + rb.y * 0.5, Vector3(len_inc, 1.0, 0.1), rb)
		solid(a0 + o * 1.6 + fx * (flat * 0.5) + Vector3(0, 0.5, 0), Vector3(flat, 1.0, 0.1), b)
		solid(a2 + o * 1.6 + fx * (flat * 0.5) + Vector3(0, 0.5, 0), Vector3(flat, 1.0, 0.1), b)
	# its own body so the steps can carry you along
	var mov := StaticBody3D.new()
	mov.collision_layer = 1
	root.add_child(mov)
	var spd := 0.5 * (1.0 if up else -1.0)
	mov.constant_linear_velocity = (-(a2 - a1).normalized()) * spd
	solid((a1 + a2) * 0.5 - rb.y * 0.25, Vector3(len_inc, 0.5, w), rb, mov)
	solid(a0 + fx * (flat * 0.5) - Vector3(0, 0.25, 0), Vector3(flat, 0.5, w), b, mov)
	solid(a2 + fx * (flat * 0.5) - Vector3(0, 0.25, 0), Vector3(flat, 0.5, w), b, mov)
	return run

## A row of fare gates across a walkway at x, from z0 to z1 (local), facing along x.
## Returns the flap nodes so the station can open them as you walk up.
func gates(x: float, z0: float, z1: float, y: float, n: int) -> Array:
	var out: Array = []
	var span := z1 - z0
	var pitch := span / n
	for i in n + 1:
		var z := z0 + pitch * i
		box(Vector3(x, y + 0.5, z), Vector3(1.6, 1.0, 0.22), "gate")
		box(Vector3(x, y + 1.02, z), Vector3(1.6, 0.04, 0.24), "gate_top", false)
		# the card reader glows blue on top of each cabinet
		box(Vector3(x - 0.45, y + 1.05, z), Vector3(0.18, 0.02, 0.16), "screen", false)
	for i in n:
		var z := z0 + pitch * (i + 0.5)
		var fl := Node3D.new()
		fl.position = Vector3(x, y, z)
		root.add_child(fl)
		var gap := pitch - 0.22
		for sd: float in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.04, 0.55, gap * 0.5 - 0.02)
			bm.material = mat("flap")
			mi.mesh = bm
			mi.position = Vector3(0, 0.65, sd * (gap * 0.25))
			mi.set_meta("sd", sd)
			mi.set_meta("gap", gap)
			fl.add_child(mi)
		out.append(fl)
	return out

func light(p: Vector3, energy := 2.0, rng := 18.0, col := Color(0.95, 0.97, 1.0)) -> void:
	var l := OmniLight3D.new()
	l.position = p
	l.light_energy = energy
	l.omni_range = rng
	l.light_color = col
	l.shadow_enabled = false
	root.add_child(l)
	lights += 1

func label(text: String, p: Vector3, yaw: float, px := 0.004, size := 96, col := Color.WHITE, outline := 0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UIStyle.font()
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = outline
	l.position = p
	l.rotation.y = yaw
	l.double_sided = false
	root.add_child(l)
	return l

## A hanging sign: a dark panel with text on both faces. yaw turns its front.
func sign(p: Vector3, w: float, h: float, yaw: float, text: String, bg := "sign", fg := Color.WHITE, size := 80) -> void:
	var b := Basis(Vector3.UP, yaw)
	box(p, Vector3(w, h, 0.08), bg, false, b)
	for sd: float in [1.0, -1.0]:
		var f := b.z * (0.045 * sd)
		label(text, p + f, yaw + (0.0 if sd > 0.0 else PI), 0.0035, size, fg)

func commit() -> void:
	for key: String in _st:
		var st: SurfaceTool = _st[key]
		var k := key.get_slice("|", 0)
		var mesh := st.commit()
		if mesh.get_surface_count() == 0:
			continue
		mesh.surface_set_material(0, mat(k))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.name = "m_" + key.replace("|", "_")
		if k.begins_with("glass") or k.begins_with("light"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_st.clear()
