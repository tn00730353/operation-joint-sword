class_name Interiors
extends Node3D
## Opens up the building next to the player: walls with real window openings, floors,
## a switchback stairwell to the roof, a shop or lobby on the ground floor and homes above.
## Far buildings stay as solid shells so the phone keeps its frame rate.

const FLOOR_H := 3.2
const WALL := 0.25

var city: City
var target: Node3D
var current: Dictionary = {}
var node: Node3D
var _t := 0.0
var _solid: StandardMaterial3D
var _glass: StandardMaterial3D
var _lamp_w: StandardMaterial3D
var _lamp_c: StandardMaterial3D
var _screen: StandardMaterial3D
var _bmat: ShaderMaterial

func _ready() -> void:
	_solid = StandardMaterial3D.new()
	_solid.vertex_color_use_as_albedo = true
	_solid.roughness = 0.75
	_solid.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glass = StandardMaterial3D.new()
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_color = Color(0.25, 0.32, 0.36, 0.28)
	_glass.roughness = 0.04
	_glass.metallic = 0.3
	_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lamp_w = U.emissive(Color(1.0, 0.88, 0.7), 3.0)
	_lamp_c = U.emissive(Color(0.85, 0.95, 1.0), 4.0)
	_screen = U.emissive(Color(0.35, 0.55, 0.9), 2.0)
	_bmat = ShaderMaterial.new()
	_bmat.shader = load("res://shaders/building.gdshader")

func _process(dt: float) -> void:
	_t -= dt
	var real := TWWorld.active() and TWWorld.inst.visible
	if _t > 0.0 or (city == null and not real) or target == null:
		return
	_t = 0.4
	var p := target.global_position
	if not current.is_empty():
		if (current.get("kind") == "tw") != real or (current.get("kind") != "tw" and not is_instance_valid(current.get("mm"))):
			_restore()
			current = {}
			if node:
				node.queue_free()
				node = null
		else:
			if inside(current, p, 3.0, false):
				return
	var near := TWWorld.inst.buildings_near(p, 14.0) if real else city.buildings_near(p, 14.0)
	if near.is_empty():
		return
	var best: Dictionary = near[0]
	if not current.is_empty() and best.get("kind") == "tw" and best.get("id") == current.get("id"):
		return
	if not current.is_empty() and best.get("kind") != "tw" and best.get("i") == current.get("i") and best.get("mm") == current.get("mm"):
		return
	open_building(best)

## Is p inside the building's footprint (plus margin), and below its roof when check_h.
static func inside(rec: Dictionary, p: Vector3, margin: float, check_h: bool) -> bool:
	if rec.is_empty():
		return false
	var pos: Vector3 = rec["pos"]
	var sz: Vector3 = rec["size"]
	var d := p - pos
	var lx := d.x
	var lz := d.z
	if rec.get("kind") == "tw":
		var yaw: float = rec["tw_yaw"]
		lx = d.x * cos(yaw) + d.z * sin(yaw)
		lz = -d.x * sin(yaw) + d.z * cos(yaw)
	if check_h and p.y > sz.y:
		return false
	return absf(lx) < sz.x * 0.5 + margin and absf(lz) < sz.z * 0.5 + margin

func _restore() -> void:
	if current.is_empty():
		return
	if current.get("kind") == "tw":
		if TWWorld.inst and is_instance_valid(TWWorld.inst):
			TWWorld.inst.unhide()
	elif is_instance_valid(current.get("mm")):
		var mm: MultiMesh = current["mm"]
		var sz: Vector3 = current["size"]
		var pos: Vector3 = current["pos"]
		mm.set_instance_transform(int(current["i"]), Transform3D(Basis.IDENTITY.scaled(sz), pos + Vector3(0, sz.y * 0.5, 0)))
		var cs: CollisionShape3D = current["cs"]
		if is_instance_valid(cs):
			cs.disabled = false
	if node:
		node.queue_free()
		node = null
	current = {}

func open_building(rec: Dictionary) -> void:
	_restore()
	current = rec
	if rec.get("kind") == "tw":
		TWWorld.inst.hide_building(rec)
	else:
		var mm: MultiMesh = rec["mm"]
		mm.set_instance_transform(int(rec["i"]), Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0, -800, 0)))
		(rec["cs"] as CollisionShape3D).disabled = true
	node = _build(rec)
	add_child(node)

# ---------- geometry helpers ----------
func _box(st: SurfaceTool, xf: Transform3D, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h
		var uu := u * h
		var vv := v * h
		var pts := [c - uu - vv, c + uu - vv, c + uu + vv, c - uu + vv]
		var wn := (xf.basis * n).normalized()
		var tris := [0, 2, 1, 0, 3, 2]
		for ti in tris:
			st.set_normal(wn)
			st.set_color(col)
			var lp: Vector3 = pts[ti]
			st.set_uv(Vector2(lp.dot(u), lp.dot(v)) * 0.5)
			st.add_vertex(xf * lp)

func _xf(center: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, center)

func _build(rec: Dictionary) -> Node3D:
	var pos: Vector3 = rec["pos"]
	var size: Vector3 = rec["size"]
	var blk: Vector2 = rec["block"]
	var bseed: float = rec["seed"]
	var root := Node3D.new()
	root.name = "interior"
	# door faces the street the lot is closest to
	var ox := pos.x - blk.x
	var oz := pos.z - blk.y
	var n := Vector3(0, 0, -1)
	if absf(ox) > absf(oz) + 1.0:
		n = Vector3(signf(ox), 0, 0)
	elif absf(oz) > 1.0:
		n = Vector3(0, 0, signf(oz))
	elif bseed > 0.5:
		n = Vector3(0, 0, 1)
	var yaw := 0.0
	var W := size.x
	var D := size.z
	if n.z > 0.5:
		yaw = PI
	elif n.x > 0.5:
		yaw = -PI * 0.5
		W = size.z
		D = size.x
	elif n.x < -0.5:
		yaw = PI * 0.5
		W = size.z
		D = size.x
	root.position = pos
	root.rotation.y = yaw - float(rec.get("tw_yaw", 0.0))
	var tall := size.y >= 40.0
	var floors := clampi(int(size.y / FLOOR_H), 2, 3 if tall else 8)
	var shell_h := floors * FLOOR_H
	var shop := bseed < 0.55
	var tones := [Color(0.78, 0.74, 0.66), Color(0.62, 0.6, 0.56), Color(0.7, 0.62, 0.5), Color(0.55, 0.58, 0.6), Color(0.82, 0.8, 0.76)]
	var facade: Color = tones[int(bseed * 97.0) % tones.size()]
	var inner := Color(0.86, 0.84, 0.8)
	var floor_col := Color(0.55, 0.5, 0.44)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gl := SurfaceTool.new()
	gl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := SurfaceTool.new()   # invisible ramps for walking up stairs
	col.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lamps := SurfaceTool.new()
	lamps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := W * 0.5
	var hz := D * 0.5
	# stairwell in the back right corner
	var sx1 := hx - 0.3
	var sx0 := sx1 - 2.6
	var sz1 := hz - 0.3
	var sz0 := sz1 - 5.4
	for f in range(floors + 1):
		var y := f * FLOOR_H
		var top := f == floors
		# floor slab (ground floor has no hole; the roof and floors above leave room for the stairs)
		if f == 0:
			_box(st, _xf(Vector3(0, 0.05, 0)), Vector3(W, 0.1, D), floor_col)
		else:
			var t := 0.22
			_box(st, _xf(Vector3(0, y, (-hz + sz0) * 0.5)), Vector3(W, t, sz0 + hz), floor_col)
			_box(st, _xf(Vector3((-hx + sx0) * 0.5, y, (sz0 + hz) * 0.5)), Vector3(sx0 + hx, t, hz - sz0), floor_col)
			_box(st, _xf(Vector3((sx0 + hx) * 0.5, y, (sz1 + hz) * 0.5)), Vector3(hx - sx0, t, hz - sz1), floor_col)
			_box(st, _xf(Vector3((sx1 + hx) * 0.5, y, (sz0 + sz1) * 0.5)), Vector3(hx - sx1, t, sz1 - sz0), floor_col)
		if top:
			# roof parapet
			for side: float in [-1.0, 1.0]:
				_box(st, _xf(Vector3(0, y + 0.55, side * (hz - 0.1))), Vector3(W, 1.1, 0.2), facade)
				_box(st, _xf(Vector3(side * (hx - 0.1), y + 0.55, 0)), Vector3(0.2, 1.1, D), facade)
			# railing round the stair opening
			_box(st, _xf(Vector3(sx0 - 0.05, y + 0.5, (sz0 + sz1) * 0.5 + 0.7)), Vector3(0.08, 1.0, sz1 - sz0 - 1.4), Color(0.2, 0.2, 0.2))
			break
		# outer walls with window openings
		_wall(st, gl, Vector3(-hx, y, -hz), Vector3(hx, y, -hz), f, true, shop, facade, inner)
		_wall(st, gl, Vector3(hx, y, -hz), Vector3(hx, y, hz), f, false, false, facade, inner)
		_wall(st, gl, Vector3(hx, y, hz), Vector3(-hx, y, hz), f, false, false, facade, inner)
		_wall(st, gl, Vector3(-hx, y, hz), Vector3(-hx, y, -hz), f, false, false, facade, inner)
		# stairs: flight one up the outer lane, a landing, flight two back down the inner lane
		_stairs(st, col, Vector3((sx1 - 0.65), y, sz0), 1.0, Vector3(1.3, 0, 4.0), inner)
		_box(st, _xf(Vector3((sx0 + sx1) * 0.5, y + 1.6 - 0.1, sz0 + 4.7)), Vector3(2.6, 0.2, 1.4), floor_col)
		_stairs(st, col, Vector3((sx0 + 0.65), y + 1.6, sz0 + 4.0), -1.0, Vector3(1.3, 0, 4.0), inner)
		_box(st, _xf(Vector3(sx0 - 0.1, y + 1.6, (sz0 + sz1) * 0.5 + 0.7)), Vector3(0.15, 3.2, sz1 - sz0 - 1.4), inner)
		# ceiling light panels
		for lx in range(-1, 2):
			_box(lamps, _xf(Vector3(lx * W * 0.28, y + FLOOR_H - 0.13, -hz * 0.3)), Vector3(1.2, 0.04, 0.3), Color.WHITE)
		if f == 0:
			if shop:
				_shop(st, W, D, sx0, sz0)
			else:
				_lobby(st, W, D, sx0, sz0)
		else:
			_home(st, W, D, sx0, sz0, y, bseed + f * 0.13)
	st.generate_tangents()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _solid
	root.add_child(mi)
	var gm := gl.commit()
	if gm.get_surface_count() > 0:
		var gi := MeshInstance3D.new()
		gi.mesh = gm
		gi.material_override = _glass
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gi)
	var lm := lamps.commit()
	var li := MeshInstance3D.new()
	li.mesh = lm
	li.material_override = _lamp_c if shop else _lamp_w
	root.add_child(li)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	var cm := col.commit()
	if cm.get_surface_count() > 0:
		var cs2 := CollisionShape3D.new()
		cs2.shape = cm.create_trimesh_shape()
		body.add_child(cs2)
	root.add_child(body)
	# lights: one per floor, nearest floors first
	for f in range(mini(floors, 5)):
		var l := OmniLight3D.new()
		l.position = Vector3(-W * 0.15, f * FLOOR_H + 2.6, -D * 0.1)
		l.light_color = Color(0.92, 0.97, 1.0) if (shop and f == 0) else Color(1.0, 0.85, 0.66)
		l.light_energy = 2.2 if (shop and f == 0) else 1.3
		l.omni_range = maxf(W, D) * 0.85
		l.shadow_enabled = false
		root.add_child(l)
	if shop:
		var sign_light := OmniLight3D.new()
		sign_light.position = Vector3(0, 3.0, -hz - 1.5)
		sign_light.light_color = Color(0.7, 0.95, 1.0)
		sign_light.light_energy = 2.0
		sign_light.omni_range = 9.0
		root.add_child(sign_light)
		var sg := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(minf(W - 2.0, 9.0), 0.8, 0.2)
		sg.mesh = sb
		sg.material_override = U.emissive([Color(0.2, 0.75, 0.45), Color(0.95, 0.55, 0.15), Color(0.25, 0.5, 0.95), Color(0.9, 0.2, 0.25)][int(bseed * 31.0) % 4], 3.2)
		sg.position = Vector3(0, 3.1, -hz - 0.25)
		root.add_child(sg)
	# tall buildings: the floors above the open ones stay a lit shell
	if tall and size.y > shell_h + 1.0:
		var up := MeshInstance3D.new()
		var ub := BoxMesh.new()
		ub.size = Vector3(W, size.y - shell_h, D)
		ub.material = _bmat
		up.mesh = ub
		up.position = Vector3(0, shell_h + (size.y - shell_h) * 0.5 + 0.12, 0)
		root.add_child(up)
		var c: Color = rec.get("custom", Color(0.5, 0.4, 0.5, 0.5))
		up.set_instance_shader_parameter("alt_custom", Vector4(c.r, c.g, c.b, c.a))
		var ubody := StaticBody3D.new()
		var ucs := CollisionShape3D.new()
		var ubs := BoxShape3D.new()
		ubs.size = ub.size
		ucs.shape = ubs
		ubody.position = up.position
		ubody.add_child(ucs)
		root.add_child(ubody)
	return root

## One storey of an outer wall from a to b: sill, lintel, piers, glass, and a door on the front.
func _wall(st: SurfaceTool, gl: SurfaceTool, a: Vector3, b: Vector3, f: int, front: bool, shop: bool, facade: Color, inner: Color) -> void:
	var y := a.y
	var dir := (b - a)
	var L := dir.length()
	dir /= L
	var nrm := Vector3(dir.z, 0, -dir.x)  # points outward for the counter-clockwise walk used above
	var basis := Basis(dir, Vector3.UP, -nrm).orthonormalized()
	var mid := (a + b) * 0.5
	var ground_front := front and f == 0
	var sill := 0.95
	var lintel := 2.45
	if ground_front and shop:
		sill = 0.35
		lintel = 2.95
	var openings: Array = []   # [center_along, width, is_door]
	if ground_front:
		if shop:
			openings.append([0.0, minf(L - 2.0, 2.0), true])
			var span := (L - 2.0) * 0.5 - 1.2
			if span > 1.0:
				openings.append([-(1.0 + 0.6 + span * 0.5) + 0.0, span, false])
				openings.append([(1.0 + 0.6 + span * 0.5), span, false])
		else:
			openings.append([0.0, 1.5, true])
			var k := int((L * 0.5 - 2.5) / 3.2)
			for i in range(k):
				openings.append([2.5 + 1.2 + i * 3.2, 1.6, false])
				openings.append([-(2.5 + 1.2 + i * 3.2), 1.6, false])
	else:
		var count := maxi(1, int((L - 1.2) / 3.2))
		var pitch := (L - 1.2) / count
		for i in range(count):
			openings.append([-L * 0.5 + 0.6 + pitch * (i + 0.5), minf(1.7, pitch - 0.9), false])
	openings.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var cur := -L * 0.5
	for o in openings:
		var c: float = o[0]
		var w: float = o[1]
		var door: bool = o[2]
		var l0 := c - w * 0.5
		var l1 := c + w * 0.5
		if l0 > cur + 0.01:
			_wseg(st, basis, mid, y, cur, l0, 0.0, FLOOR_H, facade, inner)
		var top := 2.3 if door and not shop else lintel
		var bot := 0.0 if door else sill
		if bot > 0.0:
			_wseg(st, basis, mid, y, l0, l1, 0.0, bot, facade, inner)
		_wseg(st, basis, mid, y, l0, l1, top, FLOOR_H, facade, inner)
		if not door:
			var gc := mid + basis * Vector3((l0 + l1) * 0.5, 0, 0) + Vector3(0, y + (bot + top) * 0.5, 0)
			_box(gl, Transform3D(basis, gc), Vector3(l1 - l0, top - bot, 0.03), Color.WHITE)
		cur = l1
	if cur < L * 0.5 - 0.01:
		_wseg(st, basis, mid, y, cur, L * 0.5, 0.0, FLOOR_H, facade, inner)
	# slab edge band, the stripe you see on Taiwanese walk-ups
	_box(st, Transform3D(basis, mid + Vector3(0, y + FLOOR_H - 0.05, 0) + basis * Vector3(0, 0, -0.18)), Vector3(L + 0.1, 0.22, 0.12), facade.darkened(0.25))

func _wseg(st: SurfaceTool, basis: Basis, mid: Vector3, y: float, l0: float, l1: float, h0: float, h1: float, facade: Color, inner: Color) -> void:
	var w := l1 - l0
	if w < 0.02 or h1 - h0 < 0.02:
		return
	var c := mid + basis * Vector3((l0 + l1) * 0.5, 0, 0) + Vector3(0, y + (h0 + h1) * 0.5, 0)
	# outside skin and a thin inside skin in a lighter plaster colour
	_box(st, Transform3D(basis, c + basis * Vector3(0, 0, -WALL * 0.25)), Vector3(w, h1 - h0, WALL * 0.5), facade)
	_box(st, Transform3D(basis, c + basis * Vector3(0, 0, WALL * 0.25)), Vector3(w, h1 - h0, WALL * 0.5), inner)

func _stairs(st: SurfaceTool, col: SurfaceTool, start: Vector3, dirz: float, span: Vector3, c: Color) -> void:
	var steps := 10
	var run := span.z / steps
	var rise := 1.6 / steps
	for i in range(steps):
		var zc := start.z + dirz * (i + 0.5) * run
		_box(st, _xf(Vector3(start.x, start.y + (i + 0.5) * rise, zc)), Vector3(span.x, rise, run), c.darkened(0.15))
	var flen := sqrt(span.z * span.z + 1.6 * 1.6)
	var ang := atan2(1.6, span.z)
	var b := Basis(Vector3.RIGHT, -ang * dirz)
	_box(col, Transform3D(b, Vector3(start.x, start.y + 0.8 + 0.05, start.z + dirz * span.z * 0.5)), Vector3(span.x, 0.1, flen), Color.WHITE)

func _shop(st: SurfaceTool, W: float, D: float, sx0: float, sz0: float) -> void:
	# a corner store: shelves, a counter, a drinks fridge along the side
	var shelf := Color(0.85, 0.86, 0.88)
	var rows := int((sx0 + W * 0.5 - 2.0) / 2.4)
	for r in range(rows):
		var x := -W * 0.5 + 2.2 + r * 2.4
		var z0 := -D * 0.5 + 4.0
		var z1 := minf(sz0 - 1.5, D * 0.5 - 2.0)
		if z1 - z0 < 2.0:
			continue
		_box(st, _xf(Vector3(x, 0.8, (z0 + z1) * 0.5)), Vector3(0.6, 1.6, z1 - z0), shelf)
		var k := int((z1 - z0) / 0.5)
		for i in range(k):
			for lv in range(3):
				var pc := Color.from_hsv(fmod(i * 0.17 + lv * 0.31 + r * 0.07, 1.0), 0.6, 0.85)
				_box(st, _xf(Vector3(x + 0.38, 0.35 + lv * 0.5, z0 + 0.25 + i * 0.5)), Vector3(0.16, 0.3, 0.4), pc)
				_box(st, _xf(Vector3(x - 0.38, 0.35 + lv * 0.5, z0 + 0.25 + i * 0.5)), Vector3(0.16, 0.3, 0.4), pc.darkened(0.1))
	_box(st, _xf(Vector3(W * 0.5 - 2.0, 0.55, -D * 0.5 + 2.2)), Vector3(2.6, 1.1, 0.8), Color(0.35, 0.3, 0.26))
	_box(st, _xf(Vector3(-W * 0.5 + 0.5, 1.0, 0)), Vector3(0.7, 2.0, minf(D - 6.0, 8.0)), Color(0.75, 0.85, 0.95))

func _lobby(st: SurfaceTool, W: float, D: float, sx0: float, sz0: float) -> void:
	# mailboxes, scooters parked inside, a guard desk
	_box(st, _xf(Vector3(-W * 0.5 + 0.35, 1.0, -D * 0.5 + 3.5)), Vector3(0.3, 1.4, 3.0), Color(0.55, 0.55, 0.52))
	for i in range(mini(6, int(W / 1.4))):
		var x := -W * 0.5 + 1.5 + i * 1.2
		_box(st, _xf(Vector3(x, 0.5, D * 0.2)), Vector3(0.6, 0.8, 1.7), Color.from_hsv(i * 0.13, 0.5, 0.6))
	_box(st, _xf(Vector3(W * 0.25, 0.55, -D * 0.5 + 2.5)), Vector3(2.0, 1.1, 0.7), Color(0.4, 0.32, 0.25))

func _home(st: SurfaceTool, W: float, D: float, sx0: float, sz0: float, y: float, s: float) -> void:
	# a living room at the front, a bedroom at the back, a dividing wall with a doorway
	var wood := Color(0.42, 0.3, 0.2)
	var fabric := Color.from_hsv(fmod(s * 3.7, 1.0), 0.35, 0.45)
	var zdiv := 0.0
	var gap0 := -W * 0.5 + 1.0
	_box(st, _xf(Vector3((gap0 + 1.0 + sx0) * 0.5 + 0.0, y + 1.5, zdiv)), Vector3(sx0 - gap0 - 1.0, 3.0, 0.12), Color(0.86, 0.84, 0.8))
	_box(st, _xf(Vector3(-W * 0.25, y + 0.4, -D * 0.25)), Vector3(2.4, 0.8, 0.9), fabric)                    # sofa
	_box(st, _xf(Vector3(-W * 0.25, y + 0.25, -D * 0.25 + 1.3)), Vector3(1.2, 0.5, 0.6), wood)               # tea table
	_box(st, _xf(Vector3(-W * 0.25, y + 0.9, -D * 0.5 + 0.4)), Vector3(1.6, 0.9, 0.08), Color(0.03, 0.03, 0.04)) # TV
	_box(st, _xf(Vector3(-W * 0.25, y + 0.3, -D * 0.5 + 0.5)), Vector3(1.8, 0.6, 0.45), wood)
	_box(st, _xf(Vector3(-W * 0.2, y + 0.3, D * 0.25)), Vector3(1.6, 0.5, 2.1), Color(0.8, 0.8, 0.78))        # bed
	_box(st, _xf(Vector3(W * 0.05, y + 1.0, D * 0.25)), Vector3(0.6, 2.0, 1.8), wood)                          # wardrobe
	_box(st, _xf(Vector3(W * 0.15, y + 0.4, -D * 0.2)), Vector3(1.4, 0.8, 0.9), wood)                          # dining table
