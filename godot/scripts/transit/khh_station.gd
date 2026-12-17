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
## The glass halls: {lp: footprint in this frame, cen, h, doors: the two doorway points}.
var halls: Array = []
## Fare gate flaps, bench seats, and the lifts down to the TRA platforms: {at, out, sid, yaw}.
var flaps: Array = []
var seats: Array[Marker3D] = []
var lifts: Array = []
var player: Node3D = null
var _rows: Array = []
var _folk: Array = []
var _bt := 0.0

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
	for H: Dictionary in halls:
		_furnish(H)
	_old_station()
	_signs()
	kit.commit()
	_fill_boards()

func _process(dt: float) -> void:
	_live(dt)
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
		var door_pts: Array[Vector2] = []
		for T: Vector2 in [Vector2(8.0, cen.y), cen + Vector2(0, 60.0)]:
			var bs := 0.0
			var bd := INF
			var bq := Vector2.ZERO
			for i in lp.size():
				var a := lp[i]
				var e := lp[(i + 1) % lp.size()]
				var q := Geometry2D.get_closest_point_to_segment(T, a, e)
				if q.distance_to(T) < bd:
					bd = q.distance_to(T)
					bs = cum[i] + a.distance_to(q)
					bq = q
			doors.append(bs)
			door_pts.append(bq)
		halls.append({"lp": lp, "cen": cen, "h": h, "doors": door_pts})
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
		kit.label("高雄車站 Kaohsiung Station", Vector3(cen.x, h * 0.72, cen.y), 0.0, 0.006, 96, Color(1, 1, 1))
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

# ------------------------------------------------------------ inside the halls
## The TRA ticket hall: ticket machines and the ticket office on the free side, a line of fare gates,
## lifts down to the platforms behind them, the departure board over the gates, benches, an
## information desk and a few shops. Each hall's paid side faces away from the walk between them.
const DEPS := [
	["區間車", "潮州", "2"], ["自強號", "臺北", "1"], ["區間車", "新左營", "2"], ["莒光號", "花蓮", "1"],
	["區間快", "屏東", "2"], ["自強號", "臺東", "1"], ["區間車", "嘉義", "2"], ["自強號", "樹林", "1"],
	["區間車", "岡山", "2"], ["普悠瑪", "花蓮", "1"],
]
const SHOPS := [
	["全日便利 24H", Color(0.1, 0.55, 0.32), "conv"], ["港都伴手禮", Color(0.72, 0.16, 0.14), "gift"],
	["南方咖啡 Café", Color(0.38, 0.24, 0.15), "cafe"], ["書報 Books & News", Color(0.13, 0.3, 0.6), "books"],
	["鐵道便當", Color(0.85, 0.5, 0.08), "bento"], ["藥妝 Pharmacy", Color(0.1, 0.45, 0.6), "conv"],
]

static func _inside(lp: PackedVector2Array, p: Vector2, m: float) -> bool:
	for o: Vector2 in [Vector2.ZERO, Vector2(m, 0), Vector2(-m, 0), Vector2(0, m), Vector2(0, -m), Vector2(m, m) * 0.7, Vector2(-m, m) * 0.7, Vector2(m, -m) * 0.7, Vector2(-m, -m) * 0.7]:
		if not Geometry2D.is_point_in_polygon(p + o, lp):
			return false
	return true

static func _yaw_to(f: Vector2) -> float:
	# the turn that points a box's +z (and a label's front) along f
	return atan2(f.x, f.y)

static func _mats() -> void:
	StationKit.mat("wall")
	if StationKit._m.has("shop_0"):
		return
	for i in SHOPS.size():
		StationKit._m["shop_%d" % i] = StationKit._std(SHOPS[i][1], 0.45, 0.0, 0.55)
	StationKit._m["goods_a"] = StationKit._tile(Color(0.85, 0.32, 0.2), Color(0.2, 0.45, 0.8), Vector2(0.11, 0.24), 0.5, 0.0, 0.03, 0.4, 0.4)
	StationKit._m["goods_b"] = StationKit._tile(Color(0.95, 0.82, 0.3), Color(0.3, 0.6, 0.3), Vector2(0.16, 0.2), 0.5, 0.0, 0.04, 0.4, 0.4)
	StationKit._m["wood"] = StationKit._tile(Color(0.55, 0.38, 0.24), Color(0.45, 0.3, 0.18), Vector2(0.12, 2.0), 0.6, 0.0, 0.002, 0.15, 0.08)
	StationKit._m["machine"] = StationKit._std(Color(0.12, 0.33, 0.62), 0.35, 0.3)
	StationKit._m["fridge"] = StationKit._std(Color(0.9, 0.95, 1.0), 0.2, 0.0, 1.4)
	StationKit._m["board"] = StationKit._std(Color(0.02, 0.02, 0.025), 0.95, 0.0)

func _furnish(H: Dictionary) -> void:
	_mats()
	var lp: PackedVector2Array = H["lp"]
	var cen: Vector2 = H["cen"]
	var h: float = H["h"]
	var s := signf(cen.x)                     # +x side is paid in the east hall, -x in the west one
	var P := func(t: float, z: float) -> Vector2: return Vector2(cen.x + s * t, cen.y + z)
	var fwd := Vector2(-s, 0)                  # towards the free side and the doors
	var yf := _yaw_to(fwd)
	var bf := Basis(Vector3.UP, yf)
	var bp := Basis(Vector3.UP, _yaw_to(-fwd))
	# fare gates across the hall
	var gx: float = (P.call(5.0, 0.0) as Vector2).x
	var gz0 := cen.y - 6.5
	var gz1 := cen.y + 6.5
	flaps.append_array(kit.gates(gx, gz0, gz1, 0.0, 6))
	H["gate_x"] = gx
	var lanes: Array = []
	for q in 6:
		lanes.append(gz0 + (gz1 - gz0) / 6.0 * (q + 0.5))
	H["lanes"] = lanes
	# glass railings run from the gate line to the walls so nobody walks round it
	for sd: float in [-1.0, 1.0]:
		var z := gz1 if sd > 0.0 else gz0
		var z2 := z
		for k in 60:
			if not Geometry2D.is_point_in_polygon(Vector2(gx, z2 + sd * 0.5), lp):
				break
			z2 += sd * 0.5
		var L := absf(z2 - z)
		if L < 0.6:
			continue
		var mz := (z + z2) * 0.5
		kit.box(Vector3(gx, 0.55, mz), Vector3(0.05, 1.1, L), "glass_tint", true)
		kit.box(Vector3(gx, 1.13, mz), Vector3(0.09, 0.06, L), "steel", false)
		var np := maxi(2, int(L / 2.0) + 1)
		for q in np:
			kit.box(Vector3(gx, 0.58, z + sd * L * q / (np - 1)), Vector3(0.07, 1.16, 0.07), "steel", false)
	kit.sign(Vector3(gx, 3.3, cen.y), 6.0, 0.7, yf, "剪票口 Ticket Gates", "sign", Color.WHITE, 72)
	# lifts down to the platforms on the paid side
	var li := 0
	for zz: float in [-4.5, 4.5]:
		var c: Vector2 = P.call(14.5, zz)
		if not _inside(lp, c, 2.2):
			continue
		var sid := "tra_local_ks" if li == 0 else "tra_west"
		var what := "區間車月台 Local Trains" if li == 0 else "自強號 莒光號月台 Express"
		li += 1
		kit.box(Vector3(c.x, 1.8, c.y), Vector3(3.2, 3.6, 2.6), "wall_grey", true, bf)
		kit.box(Vector3(c.x, 3.66, c.y), Vector3(3.4, 0.12, 2.8), "steel_dark", false, bf)
		var front := Vector3(fwd.x, 0, fwd.y)
		var fc := Vector3(c.x, 0, c.y) + front * 1.31
		kit.box(fc + Vector3(0, 1.15, 0), Vector3(1.9, 2.4, 0.04), "steel_dark", false, bf)
		for sd2: float in [-1.0, 1.0]:
			kit.box(fc + bf.x * (sd2 * 0.43) + Vector3(0, 1.1, 0.0) + front * 0.01, Vector3(0.84, 2.2, 0.03), "steel", false, bf)
		kit.box(fc + Vector3(0, 2.55, 0) + front * 0.02, Vector3(1.0, 0.18, 0.02), "light_warm", false, bf)
		kit.sign(fc + Vector3(0, 3.05, 0) + front * 0.06, 3.0, 0.62, yf, "往月台 ↓ To Platforms", "sign_yellow", Color(0.05, 0.05, 0.05), 64)
		kit.label(what, fc + Vector3(0, 2.75, 0) + front * 0.04, yf, 0.0028, 72, Color(1, 1, 1))
		var at := fc + front * 0.9
		lifts.append({"at": at, "out": fc + front * 1.6 + Vector3(0, 0.1, 0), "sid": sid, "yaw": yf})
	# departure board hung over the free side of the gates
	_board(Vector3((P.call(2.0, 0.0) as Vector2).x, 5.3, cen.y), yf)
	kit.light(Vector3((P.call(-6.0, 0.0) as Vector2).x, 3.2, cen.y), 1.6, 16.0, Color(0.95, 0.97, 1.0))
	# ticket machines in a row
	var nm := 0
	for q in 6:
		var c: Vector2 = P.call(-3.5, -15.5 + q * 1.3)
		if not _inside(lp, c, 1.0):
			continue
		nm += 1
		var b3 := Vector3(c.x, 0, c.y)
		var f3 := Vector3(fwd.x, 0, fwd.y)
		kit.box(b3 + Vector3(0, 0.9, 0), Vector3(1.0, 1.8, 0.62), "machine", true, bf)
		kit.box(b3 + f3 * 0.32 + Vector3(0, 1.22, 0), Vector3(0.62, 0.48, 0.03), "screen", false, bf)
		kit.box(b3 + f3 * 0.33 + Vector3(0.0, 0.78, 0), Vector3(0.5, 0.12, 0.04), "steel_dark", false, bf)
		kit.box(b3 + f3 * 0.32 + Vector3(0, 1.66, 0), Vector3(0.9, 0.14, 0.02), "sign_white", false, bf)
	if nm > 0:
		kit.sign(Vector3((P.call(-3.5, 0.0) as Vector2).x, 2.6, cen.y - 15.5 + (nm - 1) * 0.65) + Vector3(fwd.x, 0, fwd.y) * 0.4, 4.0, 0.55, yf, "自動售票機 Ticket Machines", "sign", Color.WHITE, 60)
	# the ticket office: a counter behind glass with three windows
	var tc: Vector2 = P.call(-3.5, 12.5)
	if _inside(lp, tc, 3.5):
		var t3 := Vector3(tc.x, 0, tc.y)
		var f3 := Vector3(fwd.x, 0, fwd.y)
		kit.box(t3 + Vector3(0, 0.55, 0), Vector3(6.4, 1.1, 0.7), "granite_dark", true, bf)
		kit.box(t3 + Vector3(0, 1.12, 0), Vector3(6.5, 0.05, 0.8), "steel", false, bf)
		kit.box(t3 - f3 * 0.2 + Vector3(0, 1.95, 0), Vector3(6.4, 1.6, 0.03), "glass", false, bf)
		kit.box(t3 - f3 * 2.2 + Vector3(0, 1.6, 0), Vector3(6.6, 3.2, 0.2), "wall", true, bf)
		for sd2: float in [-1.0, 1.0]:
			kit.box(t3 - f3 * 1.1 + bf.x * (sd2 * 3.3) + Vector3(0, 1.6, 0), Vector3(0.2, 3.2, 2.4), "wall_grey", true, bf)
		for w in 3:
			kit.box(t3 + bf.x * ((w - 1) * 2.1) + f3 * 0.02 + Vector3(0, 2.35, 0) - f3 * 0.2, Vector3(1.6, 0.22, 0.02), "screen", false, bf)
			kit.label("%d" % (w + 1), t3 + bf.x * ((w - 1) * 2.1) + Vector3(0, 2.35, 0) - f3 * 0.17, yf, 0.004, 48, Color.WHITE)
		kit.sign(t3 + Vector3(0, 3.45, 0) + f3 * 0.05, 5.0, 0.6, yf, "售票處 Ticket Office", "sign", Color.WHITE, 64)
		kit.light(t3 - f3 * 1.0 + Vector3(0, 2.8, 0), 1.1, 7.0, Color(1.0, 0.95, 0.85))
	# benches facing the board
	for row in 3:
		for half: float in [-1.0, 1.0]:
			var c: Vector2 = P.call(-11.0 - row * 2.6, half * 2.9)
			if _inside(lp, c, 2.6):
				_bench(Vector3(c.x, 0, c.y), Basis(Vector3.UP, _yaw_to(Vector2(s, 0))), 4.6)
	# an information desk
	var ic: Vector2 = P.call(-14.0, -13.0)
	if _inside(lp, ic, 2.5):
		var i3 := Vector3(ic.x, 0, ic.y)
		kit.box(i3 + Vector3(0, 0.55, 0), Vector3(3.2, 1.1, 1.2), "wood", true, bf)
		kit.box(i3 + Vector3(0, 1.12, 0), Vector3(3.3, 0.05, 1.3), "granite", false, bf)
		kit.sign(i3 + Vector3(0, 2.7, 0), 3.0, 0.6, yf, "服務台 Information", "sign_white", Color(0.1, 0.2, 0.45), 64)
	# shops along the far ends of the hall, fronts towards its middle
	var made := 0
	var base := 0 if s > 0.0 else 3
	for zz: float in [-1.0, 1.0]:
		for tt: float in [-12.0, -3.0, 12.0]:
			if made >= 3:
				break
			var span := 40.0
			var c := Vector2.ZERO
			var ok := false
			for k in 40:
				var zt := zz * (span - k)
				if absf(zt) < 19.5:
					break
				c = P.call(tt, zt)
				if _inside(lp, c, 4.2):
					ok = true
					break
			if ok:
				_shop(Vector3(c.x, 0, c.y), Vector2(0, -zz), base + made)
				made += 1
	# people
	_people(H)

func _bench(c: Vector3, b: Basis, L: float) -> void:
	var f := b.z
	kit.box(c + Vector3(0, 0.45, 0), Vector3(L, 0.06, 0.46), "wood", false, b)
	kit.box(c - f * 0.23 + Vector3(0, 0.78, 0), Vector3(L, 0.5, 0.05), "wood", false, b)
	for sd: float in [-1.0, 1.0]:
		kit.box(c + b.x * (sd * (L * 0.5 - 0.2)) + Vector3(0, 0.22, 0), Vector3(0.06, 0.44, 0.44), "steel_dark", false, b)
	kit.solid(c + Vector3(0, 0.25, 0), Vector3(L, 0.5, 0.5), b)
	var n := int(L / 0.6)
	for q in n:
		var m := Marker3D.new()
		m.position = c + b.x * (-L * 0.5 + (q + 0.5) * L / n) + f * 0.04
		# a seat marker's -Z is where you face
		m.basis = Basis(Vector3.UP, atan2(f.x, f.z) + PI)
		add_child(m)
		seats.append(m)

func _shop(c: Vector3, face: Vector2, i: int) -> void:
	var d: Array = SHOPS[i % SHOPS.size()]
	var b := Basis(Vector3.UP, _yaw_to(face))
	var f := b.z
	var W := 7.0
	var D := 5.0
	kit.box(c - f * (D * 0.5) + Vector3(0, 1.8, 0), Vector3(W, 3.6, 0.2), "wall", true, b)
	for sd: float in [-1.0, 1.0]:
		kit.box(c + b.x * (sd * W * 0.5) + Vector3(0, 1.8, 0), Vector3(0.2, 3.6, D), "wall_grey", true, b)
	kit.box(c + Vector3(0, 3.7, 0), Vector3(W + 0.2, 0.2, D + 0.2), "ceil_dark", false, b)
	kit.box(c + f * (D * 0.5) + Vector3(0, 3.25, 0), Vector3(W, 0.8, 0.14), "shop_%d" % (i % SHOPS.size()), false, b)
	kit.label(String(d[0]), c + f * (D * 0.5 + 0.08) + Vector3(0, 3.25, 0), _yaw_to(face), 0.0048, 96, Color.WHITE)
	# counter by the front, shelves or a fridge along the back
	kit.box(c + f * 1.4 + b.x * (-1.8) + Vector3(0, 0.52, 0), Vector3(2.6, 1.04, 0.7), "granite_dark", true, b)
	kit.box(c + f * 1.4 + b.x * (-1.8) + Vector3(0, 1.06, 0), Vector3(2.7, 0.04, 0.8), "steel", false, b)
	kit.box(c + f * 1.4 + b.x * (-2.4) + Vector3(0, 1.25, 0), Vector3(0.36, 0.3, 0.28), "dark", false, b)
	var kind := String(d[2])
	if kind == "conv" or kind == "bento":
		kit.box(c - f * 2.05 + Vector3(0, 1.0, 0), Vector3(W - 0.6, 2.0, 0.7), "fridge", true, b)
		for y: float in [0.5, 1.0, 1.5]:
			kit.box(c - f * 1.69 + Vector3(0, y, 0), Vector3(W - 0.7, 0.36, 0.02), "goods_a" if y != 1.0 else "goods_b", false, b)
	else:
		for y: float in [0.4, 1.0, 1.6, 2.2]:
			kit.box(c - f * 2.1 + Vector3(0, y, 0), Vector3(W - 0.6, 0.04, 0.5), "wood", false, b)
			kit.box(c - f * 2.1 + Vector3(0, y + 0.16, 0), Vector3(W - 0.8, 0.28, 0.36), "goods_b" if kind == "gift" else "goods_a", false, b)
		kit.solid(c - f * 2.1 + Vector3(0, 1.2, 0), Vector3(W - 0.6, 2.4, 0.5), b)
	# a middle display table
	kit.box(c + b.x * 1.6 + Vector3(0, 0.45, 0), Vector3(1.8, 0.9, 1.1), "wood", true, b)
	kit.box(c + b.x * 1.6 + Vector3(0, 1.0, 0), Vector3(1.6, 0.2, 0.9), "goods_b" if kind != "gift" else "goods_a", false, b)
	kit.box(c + Vector3(0, 3.55, 0), Vector3(W - 1.0, 0.05, 0.3), "light", false, b)
	kit.light(c + Vector3(0, 3.0, 0), 1.3, 8.0, Color(1.0, 0.94, 0.84))

func _board(p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var W := 9.0
	kit.box(p, Vector3(W, 3.4, 0.22), "board", false, b)
	kit.box(p + Vector3(0, 1.62, 0) + b.z * 0.12, Vector3(W, 0.16, 0.02), "orange", false, b)
	for sd: float in [-1.0, 1.0]:
		kit.box(p + b.x * (sd * W * 0.4) + Vector3(0, 2.6, 0), Vector3(0.05, 1.8, 0.05), "steel_dark", false, b)
	var face := p + b.z * 0.12
	var R := b.x
	var cols := [-4.25, -2.95, -1.75, -0.2, 1.65, 2.85]
	var heads := ["時間", "車次", "車種", "開往 To", "月台", "狀態"]
	var title := kit.label("臺鐵 高雄站　出發 Departures", face + Vector3(0, 1.32, 0) - R * 4.25, yaw, 0.0042, 64, Color(1.0, 0.82, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var clock := kit.label("", face + Vector3(0, 1.32, 0) + R * 4.25, yaw, 0.0042, 64, Color(1.0, 0.82, 0.3))
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for ci in cols.size():
		var l := kit.label(heads[ci], face + Vector3(0, 0.88, 0) + R * float(cols[ci]), yaw, 0.0036, 64, Color(0.7, 0.72, 0.75))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var rows: Array = []
	for r in 6:
		var row: Array = []
		for ci in cols.size():
			var l := kit.label("", face + Vector3(0, 0.42 - r * 0.42, 0) + R * float(cols[ci]), yaw, 0.0038, 64, Color.WHITE)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.append(l)
		rows.append(row)
	_rows.append({"clock": clock, "rows": rows})
	# the same board on its back, for the paid side
	if _rows.size() % 2 == 1:
		_board(p - b.z * 0.25, yaw + PI)

func _fill_boards() -> void:
	var t := Time.get_time_dict_from_system()
	var m := int(t["hour"]) * 60 + int(t["minute"])
	for B: Dictionary in _rows:
		(B["clock"] as Label3D).text = "%02d:%02d" % [int(t["hour"]), int(t["minute"])]
		var k0 := int(ceil(m / 7.0))
		var rows: Array = B["rows"]
		for r in rows.size():
			var k := k0 + r
			var d: Array = DEPS[k % DEPS.size()]
			var dm := (k * 7) % 1440
			var kind := String(d[0])
			var no := ""
			match kind:
				"自強號", "普悠瑪":
					no = "%d" % (100 + (k * 37) % 580)
				"莒光號":
					no = "%d" % (500 + (k * 11) % 160)
				_:
					no = "%d" % (2100 + (k * 53) % 1800)
			var plat := "%s%s" % [String(d[2]), "A" if k % 2 == 0 else "B"]
			var late := (k * 13) % 9 == 0
			var col := Color(1.0, 0.55, 0.35) if kind in ["自強號", "普悠瑪"] else (Color(1.0, 0.9, 0.35) if kind == "莒光號" else Color.WHITE)
			var cells := ["%02d:%02d" % [dm / 60, dm % 60], no, kind, String(d[1]), plat, "晚 %d 分" % (2 + k % 6) if late else "準點"]
			var row: Array = rows[r]
			for ci in cells.size():
				var l: Label3D = row[ci]
				l.text = cells[ci]
				l.modulate = Color(1.0, 0.4, 0.35) if (ci == 5 and late) else (Color(0.5, 0.95, 0.55) if ci == 5 else col)

# ------------------------------------------------------------ people in the halls
func _people(H: Dictionary) -> void:
	var lp: PackedVector2Array = H["lp"]
	var cen: Vector2 = H["cen"]
	var s := signf(cen.x)
	var doors: Array = H["doors"]
	var door := (doors[0] as Vector2).lerp(cen, 0.08)
	# a few sit on the benches and a few stand under the board, the rest walk between the doors and the gates
	var free_seats: Array[Marker3D] = []
	for m in seats:
		if not m.has_meta("taken") and Vector2(m.position.x, m.position.z).distance_to(cen) < 30.0:
			free_seats.append(m)
	free_seats.shuffle()
	for q in mini(4, free_seats.size()):
		var m := free_seats[q]
		m.set_meta("taken", true)
		var h := _person()
		h.position = m.position
		h.rotation.y = m.rotation.y
		h.sit = 1.0
		_block(h)
		_folk.append({"h": h, "kind": "sit"})
	for q in 3:
		var c := Vector2(cen.x - s * randf_range(5.0, 9.0), cen.y + randf_range(-5.0, 5.0))
		if not _inside(lp, c, 0.6):
			continue
		var h := _person()
		h.position = Vector3(c.x, 0, c.y)
		h.rotation.y = _face_yaw(Vector2(s, 0))
		_block(h)
		_folk.append({"h": h, "kind": "stand"})
	var lanes: Array = H["lanes"]
	for q in 5:
		var h := _person()
		var f := {"h": h, "kind": "walk", "H": H, "door": door, "lanes": lanes, "path": PackedVector2Array(), "i": 0, "wait": randf() * 6.0}
		_route(f, randf() < 0.5)
		# start somewhere along the way
		var pth: PackedVector2Array = f["path"]
		var i0 := randi() % maxi(1, pth.size() - 1)
		f["i"] = i0 + 1
		h.position = Vector3(pth[i0].x, 0, pth[i0].y)
		_folk.append(f)

func _person() -> Human:
	var h := Human.new()
	var skins := [Color(0.86, 0.69, 0.56), Color(0.78, 0.6, 0.47), Color(0.7, 0.52, 0.4), Color(0.9, 0.74, 0.62)]
	var tops := [Color(0.1, 0.12, 0.16), Color(0.75, 0.75, 0.72), Color(0.35, 0.1, 0.1), Color(0.12, 0.25, 0.4), Color(0.4, 0.38, 0.3), Color(0.15, 0.3, 0.2), Color(0.85, 0.55, 0.15)]
	var bots := [Color(0.08, 0.09, 0.12), Color(0.2, 0.22, 0.3), Color(0.35, 0.32, 0.28), Color(0.1, 0.1, 0.1)]
	h.skin = skins[randi() % skins.size()]
	h.top = tops[randi() % tops.size()]
	h.bottom = bots[randi() % bots.size()]
	h.body_scale = randf_range(0.9, 1.06)
	h.look_id = 900 + _folk.size() * 7 + randi() % 5
	h.phone = randf() < 0.35
	h.build()
	add_child(h)
	return h

## Someone standing or sitting still is solid: you bump into them rather than through them.
func _block(h: Human) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 1.2 if h.sit > 0.0 else 1.7
	cs.shape = cap
	cs.position = Vector3(0, cap.height * 0.5, 0)
	sb.add_child(cs)
	h.add_child(sb)

static func _face_yaw(f: Vector2) -> float:
	# a person faces their -Z
	return atan2(-f.x, -f.y)

## A walk through the hall: in at the door, past the machines to a gate, through it to a lift (or back).
func _route(f: Dictionary, inbound: bool) -> void:
	var H: Dictionary = f["H"]
	var cen: Vector2 = H["cen"]
	var s := signf(cen.x)
	var gx: float = H["gate_x"]
	var lanes: Array = f["lanes"]
	var lz: float = lanes[randi() % lanes.size()]
	var door: Vector2 = f["door"]
	var side := 9.5 if randf() < 0.5 else -9.5
	var pts := PackedVector2Array([door, Vector2(cen.x - s * 20.0, cen.y + side), Vector2(cen.x - s * 8.0, cen.y + side), Vector2(gx - s * 2.0, lz), Vector2(gx + s * 2.0, lz), Vector2(gx + s * 7.0, cen.y + randf_range(-3.0, 3.0))])
	var lp: PackedVector2Array = H["lp"]
	var clean := PackedVector2Array()
	for p in pts:
		if Geometry2D.is_point_in_polygon(p, lp):
			clean.append(p)
	if clean.size() < 2:
		clean = PackedVector2Array([door, cen])
	if not inbound:
		clean.reverse()
	f["path"] = clean
	f["i"] = 1
	f["v"] = randf_range(1.0, 1.45)

func _live(dt: float) -> void:
	_bt -= dt
	if _bt <= 0.0:
		_bt = 20.0
		_fill_boards()
	if player == null or not is_instance_valid(player):
		return
	var lp3 := to_local(player.global_position)
	var pl := Vector2(lp3.x, lp3.z)
	if pl.length() > 160.0 or lp3.y > 12.0:
		return
	# gate flaps open as you walk up
	for fl: Node3D in flaps:
		var d := Vector2(lp3.x - fl.position.x, lp3.z - fl.position.z)
		var want := 1.0 if d.length() < 1.6 else 0.0
		for f: Dictionary in _folk:
			if f["kind"] == "walk":
				var hp := (f["h"] as Human).position
				if Vector2(hp.x - fl.position.x, hp.z - fl.position.z).length() < 1.6:
					want = 1.0
		var cur := float(fl.get_meta("open", 0.0))
		var nv := move_toward(cur, want, dt * 4.0)
		fl.set_meta("open", nv)
		for mi: MeshInstance3D in fl.get_children():
			var sd := float(mi.get_meta("sd"))
			var gap := float(mi.get_meta("gap"))
			mi.position.z = sd * (gap * 0.25 + gap * 0.25 * nv)
			mi.scale.z = maxf(0.05, 1.0 - nv)
	var near := pl.length() < 110.0
	for f: Dictionary in _folk:
		var h: Human = f["h"]
		if f["kind"] == "walk":
			if float(f["wait"]) > 0.0:
				f["wait"] = float(f["wait"]) - dt
				h.speed = 0.0
			else:
				var pth: PackedVector2Array = f["path"]
				var i: int = f["i"]
				if i >= pth.size():
					# off into the lift or out of the door; someone else comes in a little later
					_route(f, randf() < 0.55)
					var p0: PackedVector2Array = f["path"]
					h.position = Vector3(p0[0].x, 0, p0[0].y)
					f["wait"] = randf_range(2.0, 9.0)
					h.visible = false
					continue
				h.visible = true
				var tgt := pth[i]
				var at := Vector2(h.position.x, h.position.z)
				var dv := tgt - at
				var v := float(f["v"])
				# stop for the player in the way
				var tp := pl - at
				if tp.length() < 1.2 and dv.length() > 0.01 and tp.normalized().dot(dv.normalized()) > 0.3:
					v = 0.0
					h.rotation.y = lerp_angle(h.rotation.y, _face_yaw(tp), clampf(dt * 5.0, 0.0, 1.0))
				elif dv.length() > 0.01:
					h.rotation.y = lerp_angle(h.rotation.y, _face_yaw(dv), clampf(dt * 6.0, 0.0, 1.0))
				var step := minf(v * dt, dv.length())
				if dv.length() > 0.001:
					at += dv.normalized() * step
				h.position = Vector3(at.x, 0, at.y)
				h.speed = v
				if dv.length() < 0.3:
					f["i"] = i + 1
		if near and h.visible:
			h.animate(dt)

## The lift whose doors p (global) stands at, or {}.
func lift_at(p: Vector3) -> Dictionary:
	for L: Dictionary in lifts:
		var g := to_global(L["at"])
		if Vector2(g.x - p.x, g.z - p.z).length() < 2.2 and absf(g.y - p.y) < 3.0:
			return L
	return {}

## What to call where p (global) is: the TRA hall, under the canopy, or "" elsewhere.
func place_of(p: Vector3) -> String:
	var l := to_local(p)
	var q := Vector2(l.x, l.z)
	for H: Dictionary in halls:
		if Geometry2D.is_point_in_polygon(q, H["lp"]):
			var s := signf((H["cen"] as Vector2).x)
			var paid := s * (q.x - float(H.get("gate_x", 0.0))) > 0.0
			return "高雄車站　台鐵%s" % ("付費區" if paid else "大廳")
	if absf(q.x) < CANOPY_HALF.x and absf(q.y) < CANOPY_HALF.y:
		return "高雄車站　站前廣場"
	return ""
