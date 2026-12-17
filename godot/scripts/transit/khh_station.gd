class_name KHHStation
extends Node3D
## 高雄車站 above ground: the big white canopy over the plaza with its round skylights and tree columns,
## the two glass halls under it, and the 1941 帝冠式 station building back on the central axis.
## The plain map blocks that stood here are cleared from the world (TWWorld.CLEAR), and this node is
## built in their place. All coordinates below are in the node's frame: x along the tracks, z towards
## the south (the old station's front).

const CENTRE := Vector2(-548.0, -3628.0)          # geo x, z
const YAW := -0.079                                # the track axis here
const CANOPY_HALF := Vector2(104.0, 62.0)
const CANOPY_Y := 22.5
const SITE := Rect2(-660.0, -3672.0, 215.0, 137.0)  # geo box whose map blocks this node replaces

var kit: StationKit
var _holes: Array = []
var _canopy_mat: ShaderMaterial
var _glass_mat: ShaderMaterial
var _t := 0.0

static func near(px: float, pz: float, r: float) -> bool:
	return absf(px - CENTRE.x) < r and absf(pz - CENTRE.y) < r

func _ready() -> void:
	kit = StationKit.new(self)
	_holes = [
		Vector3(14.0, 4.0, 9.0), Vector3(-58.0, -50.0, 7.0), Vector3(48.0, -52.0, 8.0),
		Vector3(-92.0, 40.0, 6.0), Vector3(80.0, 44.0, 7.5), Vector3(-30.0, 52.0, 5.5),
		Vector3(-12.0, -46.0, 6.0), Vector3(92.0, -12.0, 5.0),
	]
	_plaza()
	_park()
	_canopy()
	_columns()
	_trees()
	_halls()
	_old_station()
	_signs()
	kit.commit()

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or TWWorld.inst == null:
		return
	_t = 1.0
	var d := clampf(TWWorld.inst.daylight, 0.0, 1.0)
	if _canopy_mat:
		_canopy_mat.set_shader_parameter("lit", lerpf(0.42, 0.04, d))
	if _glass_mat:
		_glass_mat.set_shader_parameter("glow", lerpf(0.7, 0.12, d))

## A geo point in this node's frame.
func local_of(gx: float, gz: float) -> Vector3:
	return Basis(Vector3.UP, YAW).inverse() * Vector3(gx - CENTRE.x, 0, gz - CENTRE.y)

# ------------------------------------------------------------ plaza
func _plaza() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := 108.0
	var z0 := -64.0
	var z1 := 88.0
	# cut into strips so the lights near the player reach it
	var n := 12
	for i in n:
		var a := -hx + 2.0 * hx * i / n
		var b := -hx + 2.0 * hx * (i + 1) / n
		for p: Vector3 in [Vector3(a, 0.03, z0), Vector3(b, 0.03, z0), Vector3(b, 0.03, z1), Vector3(a, 0.03, z0), Vector3(b, 0.03, z1), Vector3(a, 0.03, z1)]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x, p.z))
			st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = StationKit.mat("granite")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## North of the halls the old rail yard is now a long park over the sunken tracks.
func _park() -> void:
	var a := local_of(-632.0, -3858.0)
	var b := local_of(-458.0, -3706.0)
	var x0 := minf(a.x, b.x)
	var x1 := maxf(a.x, b.x)
	var z0 := minf(a.z, b.z)
	var z1 := maxf(a.z, b.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	for i in n:
		var xa := lerpf(x0, x1, float(i) / n)
		var xb := lerpf(x0, x1, float(i + 1) / n)
		for p: Vector3 in [Vector3(xa, 0.028, z0), Vector3(xb, 0.028, z1), Vector3(xb, 0.028, z0), Vector3(xa, 0.028, z0), Vector3(xa, 0.028, z1), Vector3(xb, 0.028, z1)]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x, p.z))
			st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = U.mat(Color(0.34, 0.5, 0.26), 0.95)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# a paved walk down the middle and rows of trees either side
	var cx := (x0 + x1) * 0.5
	kit.box(Vector3(cx, 0.035, (z0 + z1) * 0.5), Vector3(8.0, 0.02, z1 - z0), "paving", false)
	var trunk := U.mat(Color(0.33, 0.25, 0.18), 0.9)
	var leaf := U.mat(Color(0.19, 0.34, 0.16), 0.85)
	var z := z0 + 6.0
	var i := 0
	while z < z1 - 4.0:
		for sx: float in [-9.0, 9.0, -40.0, 40.0]:
			var p := Vector3(cx + sx + sin(i * 1.7 + sx) * 2.0, 0, z)
			var t := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.18
			cm.bottom_radius = 0.26
			cm.height = 4.0
			t.mesh = cm
			t.material_override = trunk
			t.position = p + Vector3(0, 2.0, 0)
			add_child(t)
			var c := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 2.2
			sm.height = 3.4
			c.mesh = sm
			c.material_override = leaf
			c.position = p + Vector3(0, 5.0, 0)
			add_child(c)
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = 0.3
			sh.height = 4.0
			cs.shape = sh
			cs.position = p + Vector3(0, 2.0, 0)
			kit.body.add_child(cs)
		z += 14.0
		i += 1

# ------------------------------------------------------------ canopy
func _canopy_y(x: float, z: float) -> float:
	var y := CANOPY_Y + 1.6 * sin(x * 0.043 + 0.7) * cos(z * 0.061) + 0.8 * sin(z * 0.09 + x * 0.02)
	# the skin dips gently into each skylight, like a cloud sagging round a hole
	for h: Vector3 in _holes:
		var d := Vector2(x - h.x, z - h.y).length() - h.z
		y -= 2.2 * exp(-maxf(d, 0.0) * 0.18)
	return y

func _canopy() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell := 2.0
	var nx := int(CANOPY_HALF.x * 2.2 / cell)
	var nz := int(CANOPY_HALF.y * 2.2 / cell)
	var x0 := -CANOPY_HALF.x * 1.1
	var z0 := -CANOPY_HALF.y * 1.1
	for i in nx:
		for j in nz:
			var xa := x0 + i * cell
			var za := z0 + j * cell
			var c := [Vector2(xa, za), Vector2(xa + cell, za), Vector2(xa + cell, za + cell), Vector2(xa, za + cell)]
			# skip cells that lie wholly outside the outline (the shader trims the rest)
			var mid := Vector2(xa + cell * 0.5, za + cell * 0.5) / CANOPY_HALF
			if pow(pow(absf(mid.x), 4.0) + pow(absf(mid.y), 4.0), 0.25) > 1.12:
				continue
			var p: Array = []
			for v: Vector2 in c:
				p.append(Vector3(v.x, _canopy_y(v.x, v.y), v.y))
			for k: int in [0, 2, 1, 0, 3, 2]:
				var q: Vector3 = p[k]
				var e := 0.5
				var nrm := Vector3(_canopy_y(q.x - e, q.z) - _canopy_y(q.x + e, q.z), 2.0 * e, _canopy_y(q.x, q.z - e) - _canopy_y(q.x, q.z + e)).normalized()
				# the face we mostly look at is the underside
				st.set_normal(-nrm)
				st.set_uv(Vector2(q.x, q.z))
				st.add_vertex(q)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/khh_canopy.gdshader")
	var hv := PackedVector4Array()
	for h: Vector3 in _holes:
		hv.append(Vector4(h.x, h.y, h.z, 0))
	m.set_shader_parameter("holes", hv)
	m.set_shader_parameter("hole_n", _holes.size())
	m.set_shader_parameter("half_size", CANOPY_HALF)
	_canopy_mat = m
	var mi := MeshInstance3D.new()
	mi.name = "canopy"
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)
	# the skin is far above anyone's head, but it keeps the rain and its splashes off the plaza
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	sb.add_child(cs)
	add_child(sb)

# ------------------------------------------------------------ white tree columns
func _columns() -> void:
	var white := "plaster"
	for z: float in [-52.0, 50.0]:
		for x: float in [-84.0, -50.0, -16.0, 18.0, 52.0, 86.0]:
			var top := 15.0
			kit.column(Vector3(x, 0, z), 0.75, top, white, 16, true)
			# four arms spread up to the skin
			for a in 4:
				var ang := PI * 0.25 + a * PI * 0.5
				var tip := Vector3(x + cos(ang) * 6.5, 0, z + sin(ang) * 6.5)
				tip.y = _canopy_y(tip.x, tip.z) - 0.2
				kit._bar(Vector3(x, top - 0.3, z), tip, 0.32, white)
			kit.light(Vector3(x, 10.0, z), 1.2, 22.0, Color(1.0, 0.95, 0.88))

func _trees() -> void:
	var trunk := U.mat(Color(0.33, 0.25, 0.18), 0.9)
	var leaf := U.mat(Color(0.2, 0.36, 0.17), 0.85)
	for h: Vector3 in _holes:
		var n := 1 if h.z < 6.5 else 3
		for i in n:
			var ang := i * TAU / n + h.x
			var p := Vector3(h.x, 0, h.y) + (Vector3(cos(ang), 0, sin(ang)) * h.z * 0.4 if n > 1 else Vector3.ZERO)
			var t := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.22
			cm.bottom_radius = 0.32
			cm.height = 6.0
			t.mesh = cm
			t.material_override = trunk
			t.position = p + Vector3(0, 3.0, 0)
			add_child(t)
			for k in 3:
				var c := MeshInstance3D.new()
				var sm := SphereMesh.new()
				var r := 2.4 - k * 0.4
				sm.radius = r
				sm.height = r * 1.6
				c.mesh = sm
				c.material_override = leaf
				c.position = p + Vector3(sin(k * 2.1) * 1.2, 6.5 + k * 1.2, cos(k * 2.1) * 1.2)
				add_child(c)
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = 0.35
			sh.height = 6.0
			cs.shape = sh
			cs.position = p + Vector3(0, 3.0, 0)
			kit.body.add_child(cs)
			# a ring bench round the trunk
			kit.column(p, 1.6, 0.45, "granite_dark", 20, true)

# ------------------------------------------------------------ glass halls
func _halls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ceil := SurfaceTool.new()
	ceil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for b: Array in site_blocks():
		var h: float = b[0]
		if h < 12.0:
			continue
		var pts: PackedVector2Array = b[1]
		var sg := TWMesh.wind(pts)
		var lp := PackedVector2Array()
		var cen := Vector2.ZERO
		for p: Vector2 in pts:
			var l := local_of(p.x, p.y)
			lp.append(Vector2(l.x, l.z))
			cen += Vector2(l.x, l.z)
		cen /= maxf(1.0, lp.size())
		h = minf(h, CANOPY_Y - 6.0)
		# perimeter distance of each corner, and two doors: one onto the walk between the halls, one
		# onto the plaza in front
		var cum := PackedFloat32Array([0.0])
		for i in lp.size():
			cum.append(cum[i] + lp[i].distance_to(lp[(i + 1) % lp.size()]))
		var doors: Array = []
		for T: Vector2 in [Vector2(8.0, cen.y), cen + Vector2(0, 60.0)]:
			var bs := 0.0
			var bd := INF
			for i in lp.size():
				var a := lp[i]
				var e := lp[(i + 1) % lp.size()]
				var q := Geometry2D.get_closest_point_to_segment(T, a, e)
				if q.distance_to(T) < bd:
					bd = q.distance_to(T)
					bs = cum[i] + a.distance_to(q)
			doors.append(bs)
		for i in lp.size():
			var a := lp[i]
			var e := lp[(i + 1) % lp.size()]
			var L := a.distance_to(e)
			if L < 0.05:
				continue
			# winding is kept from the geo footprint; the turn into the node frame does not mirror it
			var u := (e - a) / L
			var nn := Vector2(u.y, -u.x) * sg
			var n3 := Vector3(nn.x, 0, nn.y)
			# cut the edge at the doors: full height elsewhere, only a lintel over each doorway
			var cuts: Array = [[0.0, L, 0.0]]
			for ds: float in doors:
				var d0 := ds - 3.2 - cum[i]
				var d1 := ds + 3.2 - cum[i]
				var nxt: Array = []
				for c: Array in cuts:
					var c0: float = c[0]
					var c1: float = c[1]
					if c[2] > 0.0 or d1 <= c0 or d0 >= c1:
						nxt.append(c)
						continue
					if d0 > c0:
						nxt.append([c0, d0, 0.0])
					nxt.append([maxf(d0, c0), minf(d1, c1), 3.6])
					if d1 < c1:
						nxt.append([d1, c1, 0.0])
				cuts = nxt
			for c: Array in cuts:
				var pa := a + u * float(c[0])
				var pb := a + u * float(c[1])
				var y0: float = c[2]
				var q := [Vector3(pa.x, y0, pa.y), Vector3(pb.x, y0, pb.y), Vector3(pb.x, h, pb.y), Vector3(pa.x, h, pa.y)]
				var idx := [0, 1, 2, 0, 2, 3] if n3.dot((q[1] - q[0]).cross(q[2] - q[0])) < 0.0 else [0, 2, 1, 0, 3, 2]
				for k: int in idx:
					st.set_normal(n3)
					st.add_vertex(q[k])
					faces.append(q[k])
				if y0 > 0.0:
					# a steel frame round the doorway
					var m := (pa + pb) * 0.5
					var w := pa.distance_to(pb)
					var bb := Basis(Vector3.UP, atan2(-u.y, u.x))
					kit.box(Vector3(m.x, y0 - 0.1, m.y), Vector3(w, 0.2, 0.3), "steel_dark", false, bb)
					for pe: Vector2 in [pa, pb]:
						kit.box(Vector3(pe.x, y0 * 0.5, pe.y), Vector3(0.25, y0, 0.3), "steel_dark", true, bb)
		var tri := Geometry2D.triangulate_polygon(lp)
		for t in range(0, tri.size(), 3):
			var A := lp[tri[t]]
			var B := lp[tri[t + 1]]
			var C := lp[tri[t + 2]]
			var tp := [Vector3(A.x, h, A.y), Vector3(B.x, h, B.y), Vector3(C.x, h, C.y)]
			var up := ((tp[1] - tp[0]) as Vector3).cross(tp[2] - tp[0]).y > 0.0
			for k: int in ([0, 2, 1] if up else [0, 1, 2]):
				roof.set_normal(Vector3.UP)
				roof.set_uv(Vector2(tp[k].x, tp[k].z))
				roof.add_vertex(tp[k])
			# the hall ceiling, seen from inside
			for k: int in ([0, 1, 2] if up else [0, 2, 1]):
				ceil.set_normal(Vector3.DOWN)
				ceil.set_uv(Vector2(tp[k].x, tp[k].z))
				ceil.add_vertex(tp[k] - Vector3(0, 0.05, 0))
		# warm hall lights
		kit.light(Vector3(cen.x, h - 3.0, cen.y), 2.4, maxf(24.0, h * 2.0), Color(1.0, 0.93, 0.82))
		kit.label("高雄車站 Kaohsiung Station", Vector3(cen.x, h * 0.55, cen.y), 0.0, 0.006, 96, Color(1, 1, 1))
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/khh_glass.gdshader")
	_glass_mat = gm
	var mi := MeshInstance3D.new()
	mi.name = "halls"
	mi.mesh = st.commit()
	mi.material_override = gm
	add_child(mi)
	var rm := MeshInstance3D.new()
	rm.mesh = roof.commit()
	rm.material_override = StationKit.mat("steel")
	add_child(rm)
	var cm := MeshInstance3D.new()
	cm.mesh = ceil.commit()
	cm.material_override = StationKit.mat("ceil")
	cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cm)
	if faces.size() > 0:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(faces)
		sh.backface_collision = true
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)

## The map footprints on the site: [height, PackedVector2Array of geo points].
static func site_blocks() -> Array:
	var out: Array = []
	if not TWData.available:
		return out
	var T := TWData.tile_size()
	var seen := {}
	for c: Vector2 in [SITE.position, SITE.end, Vector2(SITE.position.x, SITE.end.y), Vector2(SITE.end.x, SITE.position.y)]:
		var k := TWData.tile_of(c.x, c.y)
		if seen.has(k) or not TWData.has_tile(k):
			continue
		seen[k] = true
		var off := Vector2((k.x + 0.5) * T, (k.y + 0.5) * T)
		var d := TWData.load_tile(k)
		for b: Array in d.get("blds", []):
			if not SITE.has_point(off + (b[2] as Vector2)):
				continue
			var g := PackedVector2Array()
			for p: Vector2 in (b[5] as PackedVector2Array):
				g.append(off + p)
			out.append([b[0], g])
	return out

# ------------------------------------------------------------ the 1941 station building
func _old_station() -> void:
	var o := local_of(-551.0, -3553.0)
	var beige := "khh_beige"
	var tile := "khh_roof"
	# the two wings, two storeys
	for sd: float in [-1.0, 1.0]:
		kit.box(o + Vector3(sd * 19.0, 4.5, 0), Vector3(22.0, 9.0, 14.0), beige)
		_hip(o + Vector3(sd * 19.0, 9.0, 0), 23.5, 15.5, 3.2, tile)
		# a row of tall windows on each floor, front and back
		for fz: float in [7.02, -7.02]:
			for wi in 5:
				var wx := sd * (10.5 + wi * 3.6)
				for fy: float in [2.6, 6.6]:
					kit.box(o + Vector3(wx, fy, fz), Vector3(1.4, 2.2, 0.1), "glass_tint", false)
					kit.box(o + Vector3(wx, fy - 1.2, fz + signf(fz) * 0.12), Vector3(1.8, 0.18, 0.25), "plaster", false)
	# the tall centre hall with the crown roof
	kit.box(o + Vector3(0, 6.5, 0), Vector3(16.0, 13.0, 18.0), beige)
	_hip(o + Vector3(0, 13.0, 0), 18.0, 20.0, 7.5, tile)
	# a little ridge cap on top
	kit.box(o + Vector3(0, 20.6, 0), Vector3(2.4, 0.5, 2.4), tile, false)
	# the front porch with three arches
	kit.box(o + Vector3(0, 3.6, 11.0), Vector3(14.0, 0.8, 4.0), beige)
	_hip(o + Vector3(0, 4.0, 11.0), 15.0, 5.0, 1.6, tile)
	for ax: float in [-4.6, 0.0, 4.6]:
		kit.box(o + Vector3(ax, 1.6, 9.02), Vector3(3.2, 3.2, 0.1), "dark", false)
	for px: float in [-7.0, -2.3, 2.3, 7.0]:
		kit.box(o + Vector3(px, 1.6, 12.6), Vector3(0.7, 3.2, 0.7), beige)
	# clerestory windows in the centre hall
	for wx: float in [-5.0, -1.7, 1.7, 5.0]:
		kit.box(o + Vector3(wx, 9.2, 9.02), Vector3(1.6, 4.6, 0.1), "glass_tint", false)
	kit.box(o + Vector3(0, 0.15, 13.5), Vector3(18.0, 0.3, 3.0), "granite")
	# name over the porch, the way it was lettered
	kit.label("高 雄 車 站", o + Vector3(0, 5.4, 13.06), 0.0, 0.006, 120, Color(0.25, 0.2, 0.14))
	kit.label("Kaohsiung Station", o + Vector3(0, 4.7, 13.06), 0.0, 0.004, 64, Color(0.3, 0.25, 0.18))

## A hipped roof: base rectangle w by d at c (its centre), rising rh to a ridge along x.
func _hip(c: Vector3, w: float, d: float, rh: float, m: String) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var r := maxf(hw - hd, 0.0)
	var t := c.y + rh
	var A := Vector3(c.x - hw, c.y, c.z + hd)
	var B := Vector3(c.x + hw, c.y, c.z + hd)
	var C := Vector3(c.x + hw, c.y, c.z - hd)
	var D := Vector3(c.x - hw, c.y, c.z - hd)
	var R1 := Vector3(c.x - r, t, c.z)
	var R2 := Vector3(c.x + r, t, c.z)
	kit.quad(A, B, R2, R1, m)
	kit.quad(C, D, R1, R2, m)
	kit.quad(B, C, R2, R2, m)
	kit.quad(D, A, R1, R1, m)
	# the eaves, seen from below
	kit.quad(D, C, B, A, m)

# ------------------------------------------------------------ signs
func _signs() -> void:
	var fz := CANOPY_HALF.y * 0.86
	var y := _canopy_y(0, fz) - 3.2
	kit.box(Vector3(0, y, fz), Vector3(34.0, 3.4, 0.3), "sign", false)
	kit.label("高雄車站", Vector3(-6.0, y, fz + 0.17), 0.0, 0.012, 160, Color.WHITE)
	kit.label("Kaohsiung Main Station", Vector3(9.0, y - 0.2, fz + 0.17), 0.0, 0.006, 96, Color(0.85, 0.86, 0.88))
	# poles that hold the sign up to the skin
	for sx: float in [-15.0, 15.0]:
		kit._bar(Vector3(sx, y + 1.7, fz), Vector3(sx, _canopy_y(sx, fz), fz), 0.08, "steel")
