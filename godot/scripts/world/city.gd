class_name City
extends Node3D
## Streams a rainy Taiwanese port city in chunks around the player.
## Roads run on a 96 m grid; the harbour and sea are to the west.

const BLOCK := 96.0
const ROAD_W := 16.0
const WALK_W := 4.0
const CHUNK_BLOCKS := 4
const CHUNK := BLOCK * CHUNK_BLOCKS
const COAST_X := -1150.0
const DOWNTOWN := Vector2(380.0, -260.0)

var target: Node3D
var chunks := {}
var _queue: Array[Vector2i] = []
var _box: BoxMesh
var _tank: CylinderMesh
var _container: BoxMesh
var _pole: CylinderMesh
var _lamp_head: BoxMesh
var _glow_quad: QuadMesh
var _bmat: ShaderMaterial
var _tank_mat: StandardMaterial3D
var _cont_mat: StandardMaterial3D
var _pole_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _tree_trunk: CylinderMesh
var _tree_top: SphereMesh
var _leaf_mat: StandardMaterial3D
var _last_center := Vector2i(999999, 999999)
var enabled := true

func _ready() -> void:
	_box = BoxMesh.new()
	_bmat = ShaderMaterial.new()
	_bmat.shader = load("res://shaders/building.gdshader")
	_box.material = _bmat
	_tank = CylinderMesh.new()
	_tank.top_radius = 0.9
	_tank.bottom_radius = 0.9
	_tank.height = 1.6
	_tank.radial_segments = 10
	_tank_mat = U.mat(Color(0.72, 0.72, 0.7), 0.3, 0.6)
	_tank.material = _tank_mat
	_container = BoxMesh.new()
	_container.size = Vector3(2.44, 2.6, 12.2)
	_cont_mat = StandardMaterial3D.new()
	_cont_mat.vertex_color_use_as_albedo = true
	_cont_mat.roughness = 0.45
	_cont_mat.metallic = 0.5
	_container.material = _cont_mat
	_pole = CylinderMesh.new()
	_pole.top_radius = 0.07
	_pole.bottom_radius = 0.1
	_pole.height = 8.0
	_pole.radial_segments = 6
	_pole_mat = U.mat(Color(0.25, 0.26, 0.27), 0.4, 0.7)
	_pole.material = _pole_mat
	_lamp_head = BoxMesh.new()
	_lamp_head.size = Vector3(0.35, 0.12, 0.9)
	_head_mat = U.emissive(Color(1.0, 0.78, 0.5), 6.0)
	_lamp_head.material = _head_mat
	_glow_quad = QuadMesh.new()
	_glow_quad.size = Vector2(5.0, 5.0)
	_glow_mat = U.glow_material(Color(1.0, 0.72, 0.42, 0.55), 1.6)
	_glow_quad.material = _glow_mat
	_tree_trunk = CylinderMesh.new()
	_tree_trunk.top_radius = 0.12
	_tree_trunk.bottom_radius = 0.18
	_tree_trunk.height = 3.0
	_tree_trunk.radial_segments = 6
	_tree_trunk.material = U.mat(Color(0.18, 0.13, 0.1))
	_tree_top = SphereMesh.new()
	_tree_top.radius = 2.2
	_tree_top.height = 3.6
	_tree_top.radial_segments = 8
	_tree_top.rings = 5
	_leaf_mat = U.mat(Color(0.06, 0.13, 0.07), 0.8)
	_tree_top.material = _leaf_mat
	if enabled:
		_make_harbour()

func _process(_dt: float) -> void:
	if target == null or not enabled:
		return
	var c := Vector2i(floori(target.global_position.x / CHUNK), floori(target.global_position.z / CHUNK))
	if c != _last_center:
		_last_center = c
		_refresh(c)
	# build one chunk per frame so the game never stalls
	if not _queue.is_empty():
		var k: Vector2i = _queue.pop_front()
		if not chunks.has(k):
			chunks[k] = _build_chunk(k)

func radius_chunks() -> int:
	return clampi(ceili(float(Settings.get_v("view_distance")) / CHUNK), 1, 5)

func _refresh(c: Vector2i) -> void:
	var r := radius_chunks()
	var want := {}
	var list: Array[Vector2i] = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := Vector2i(c.x + dx, c.y + dz)
			if (k.x + 1) * CHUNK < COAST_X:
				continue
			want[k] = true
			if not chunks.has(k) and not _queue.has(k):
				list.append(k)
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	for q in _queue:
		if want.has(q) and not list.has(q):
			list.append(q)
	_queue = list
	for k in chunks.keys():
		if not want.has(k):
			(chunks[k] as Node3D).queue_free()
			chunks.erase(k)

func build_all_now() -> void:
	if target == null or not enabled:
		return
	_refresh(Vector2i(floori(target.global_position.x / CHUNK), floori(target.global_position.z / CHUNK)))
	while not _queue.is_empty():
		var k: Vector2i = _queue.pop_front()
		chunks[k] = _build_chunk(k)

func _build_chunk(k: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "chunk_%d_%d" % [k.x, k.y]
	add_child(root)
	var xf: Array[Transform3D] = []
	var cust: Array[Color] = []
	var tanks: Array[Transform3D] = []
	var conts: Array[Transform3D] = []
	var cont_cols: Array[Color] = []
	var lamps: Array[Transform3D] = []
	var trees: Array[Transform3D] = []
	var recs: Array = []
	var body := StaticBody3D.new()
	body.collision_layer = 1
	root.add_child(body)
	var inner := BLOCK * 0.5 - ROAD_W * 0.5 - WALK_W
	for bz in range(CHUNK_BLOCKS):
		for bx in range(CHUNK_BLOCKS):
			var gx := k.x * CHUNK_BLOCKS + bx
			var gz := k.y * CHUNK_BLOCKS + bz
			var cx := (gx + 0.5) * BLOCK
			var cz := (gz + 0.5) * BLOCK
			if cx < COAST_X + BLOCK * 0.5:
				continue
			# street lamps on both sides of the two roads that bound this block
			for i in range(4):
				var t := -BLOCK * 0.5 + 12.0 + i * 24.0
				lamps.append(_lamp_xf(Vector3(cx + t, 0, gz * BLOCK + ROAD_W * 0.5 + 0.8), PI))
				lamps.append(_lamp_xf(Vector3(gx * BLOCK + ROAD_W * 0.5 + 0.8, 0, cz + t), -PI * 0.5))
			var harbour := cx < COAST_X + BLOCK * 2.5
			var r0 := U.h2(gx, gz, 1)
			if harbour:
				_container_yard(cx, cz, inner, gx, gz, conts, cont_cols, body)
				continue
			if r0 < 0.06:
				# small park with trees
				for ti in range(10):
					var px := cx + (U.h2(gx * 7 + ti, gz, 3) - 0.5) * inner * 1.7
					var pz := cz + (U.h2(gx, gz * 7 + ti, 4) - 0.5) * inner * 1.7
					trees.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (0.8 + U.h2(ti, gx, 5) * 0.6)), Vector3(px, 0, pz)))
				continue
			var d := Vector2(cx, cz).distance_to(DOWNTOWN)
			var tall := exp(-d / 650.0)
			var nx := 1 + int(U.h2(gx, gz, 2) * 3.0)
			var nz := 1 + int(U.h2(gz, gx, 2) * 3.0)
			var lw := (inner * 2.0 - (nx - 1) * 3.0) / nx
			var ld := (inner * 2.0 - (nz - 1) * 3.0) / nz
			for iz in range(nz):
				for ix in range(nx):
					var hseed := U.h2(gx * 5 + ix, gz * 5 + iz, 9)
					var h := lerpf(10.0, 28.0, hseed) # four to eight storey walk-ups
					if U.h2(gx * 3 + ix, gz * 3 + iz, 11) < 0.12 + tall * 0.55:
						h = lerpf(45.0, 160.0 + tall * 120.0, pow(U.h2(gx + ix, gz + iz, 12), 1.6))
					var w := lw * lerpf(0.82, 1.0, U.h2(ix, gz, 13))
					var dd := ld * lerpf(0.82, 1.0, U.h2(gx, iz, 14))
					var px := cx - inner + lw * 0.5 + ix * (lw + 3.0)
					var pz := cz - inner + ld * 0.5 + iz * (ld + 3.0)
					var b := Basis.IDENTITY.scaled(Vector3(w, h, dd))
					var rec := {"i": xf.size(), "pos": Vector3(px, 0, pz), "size": Vector3(w, h, dd), "block": Vector2(cx, cz), "seed": U.h2(gx * 17 + ix, gz * 19 + iz, 23)}
					recs.append(rec)
					xf.append(Transform3D(b, Vector3(px, h * 0.5, pz)))
					cust.append(Color(U.h2(gx * 13 + ix, gz * 13 + iz, 15), lerpf(0.18, 0.62, U.h2(gx, gz * 11 + ix, 16)), U.h2(ix, iz, gx), U.h2(iz, ix, gz)))
					var cs := CollisionShape3D.new()
					var bs := BoxShape3D.new()
					bs.size = Vector3(w, h, dd)
					cs.shape = bs
					cs.position = Vector3(px, h * 0.5, pz)
					body.add_child(cs)
					rec["cs"] = cs
					rec["custom"] = cust[cust.size() - 1]
					if h < 40.0:
						var tn := int(U.h2(ix * 3, iz * 7, gx) * 3.0)
						for j in range(tn):
							var tx := px + (U.h2(j, ix, gz) - 0.5) * (w - 3.0)
							var tz := pz + (U.h2(iz, j, gx) - 0.5) * (dd - 3.0)
							tanks.append(Transform3D(Basis.IDENTITY, Vector3(tx, h + 0.8, tz)))
	var bmm := _mm(root, _box, xf, cust, [], true)
	for r in recs:
		r["mm"] = bmm
	root.set_meta("bld", recs)
	_mm(root, _tank, tanks, [], [], false)
	_mm(root, _container, conts, [], cont_cols, true)
	_mm(root, _pole, lamps.map(func(t: Transform3D) -> Transform3D: return t.translated(Vector3(0, 4.0, 0))), [], [], false)
	var heads: Array[Transform3D] = []
	var glows: Array[Transform3D] = []
	for t in lamps:
		var o: Vector3 = t.origin
		var fwd: Vector3 = t.basis.z
		heads.append(Transform3D(t.basis, o + Vector3(0, 7.95, 0) + fwd * 0.6))
		glows.append(Transform3D(Basis.IDENTITY, o + Vector3(0, 7.7, 0) + fwd * 0.6))
	_mm(root, _lamp_head, heads, [], [], false)
	_mm(root, _glow_quad, glows, [], [], false, false)
	var tops: Array[Transform3D] = []
	for t in trees:
		tops.append(t.translated(Vector3(0, 4.3, 0)))
	_mm(root, _tree_trunk, trees.map(func(t: Transform3D) -> Transform3D: return t.translated(Vector3(0, 1.5, 0))), [], [], false)
	_mm(root, _tree_top, tops, [], [], true)
	var lamp_pos := PackedVector3Array()
	for t in heads:
		lamp_pos.append(t.origin - Vector3(0, 0.4, 0))
	root.set_meta("lamps", lamp_pos)
	return root

func _lamp_xf(p: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), p)

func _mm(parent: Node3D, mesh: Mesh, xf: Array, cust: Array, cols: Array, shadows: bool, lit := true) -> MultiMesh:
	if xf.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not cust.is_empty()
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, cust[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and lit else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mm

func _container_yard(cx: float, cz: float, inner: float, gx: int, gz: int, conts: Array, cols: Array, body: StaticBody3D) -> void:
	var palette := [Color(0.55, 0.12, 0.1), Color(0.1, 0.25, 0.45), Color(0.15, 0.4, 0.25), Color(0.7, 0.55, 0.15), Color(0.5, 0.5, 0.52), Color(0.75, 0.35, 0.12), Color(0.25, 0.25, 0.3)]
	var rows := int(inner * 2.0 / 3.0)
	for r in range(0, rows, 1):
		if r % 4 == 3:
			continue
		for c in range(5):
			var stack := 1 + int(U.h2(gx * 31 + r, gz * 17 + c, 21) * 4.0)
			var px := cx - inner + 1.5 + r * 3.0
			var pz := cz - inner + 7.0 + c * 13.5
			for s in range(stack):
				conts.append(Transform3D(Basis.IDENTITY, Vector3(px, 1.3 + s * 2.6, pz)))
				cols.append(palette[int(U.h2(r, c * 7 + s, gx + gz) * palette.size()) % palette.size()])
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(2.44, 2.6 * stack, 12.2)
			cs.shape = bs
			cs.position = Vector3(px, 1.3 * stack, pz)
			body.add_child(cs)

func _make_harbour() -> void:
	# Quay wall along the coast, a breakwater light, and gantry cranes.
	var quay := MeshInstance3D.new()
	var qm := BoxMesh.new()
	qm.size = Vector3(6.0, 4.0, 20000.0)
	quay.mesh = qm
	quay.material_override = U.mat(Color(0.3, 0.3, 0.29), 0.85)
	quay.position = Vector3(COAST_X - 3.0, -1.6, 0)
	add_child(quay)
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.0, 30.0, 20000.0)
	cs.shape = bs
	wall.position = Vector3(COAST_X - 1.0, 10, 0)
	wall.add_child(cs)
	add_child(wall)
	var steel := U.mat(Color(0.62, 0.14, 0.1), 0.5, 0.6)
	var steel2 := U.mat(Color(0.75, 0.75, 0.72), 0.5, 0.6)
	for i in range(-6, 7):
		var crane := Node3D.new()
		crane.position = Vector3(COAST_X + 18.0, 0, i * 140.0 + 40.0)
		add_child(crane)
		for lx: float in [-8.0, 8.0]:
			for lz: float in [-7.0, 7.0]:
				var leg := MeshInstance3D.new()
				var lm := BoxMesh.new()
				lm.size = Vector3(1.0, 42.0, 1.0)
				leg.mesh = lm
				leg.material_override = steel if i % 2 == 0 else steel2
				leg.position = Vector3(lx, 21.0, lz)
				crane.add_child(leg)
		var boom := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(80.0, 2.4, 2.2)
		boom.mesh = bm
		boom.material_override = steel if i % 2 == 0 else steel2
		boom.position = Vector3(-24.0, 43.0, 0)
		crane.add_child(boom)
		var beacon := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(3, 3)
		beacon.mesh = q
		beacon.material_override = U.glow_material(Color(1.0, 0.15, 0.1, 0.9), 3.0)
		beacon.position = Vector3(-62.0, 45.0, 0)
		crane.add_child(beacon)

func lamps_near(p: Vector3, count: int) -> PackedVector3Array:
	var c := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	var all: Array[Vector3] = []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k := Vector2i(c.x + dx, c.y + dz)
			if chunks.has(k):
				var arr: PackedVector3Array = (chunks[k] as Node3D).get_meta("lamps", PackedVector3Array())
				for v in arr:
					if v.distance_squared_to(p) < 90000.0:
						all.append(v)
	all.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(p) < b.distance_squared_to(p))
	var out := PackedVector3Array()
	for i in mini(count, all.size()):
		out.append(all[i])
	return out

func buildings_near(p: Vector3, r: float) -> Array:
	var c := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	var out: Array = []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not chunks.has(k):
				continue
			for rec in (chunks[k] as Node3D).get_meta("bld", []):
				var pos: Vector3 = rec["pos"]
				var sz: Vector3 = rec["size"]
				var ex := maxf(0.0, absf(p.x - pos.x) - sz.x * 0.5)
				var ez := maxf(0.0, absf(p.z - pos.z) - sz.z * 0.5)
				var d := sqrt(ex * ex + ez * ez)
				if d < r:
					rec["dist"] = d
					out.append(rec)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
	return out

static func is_land(x: float) -> bool:
	return x > COAST_X + 4.0

static func road_snap(v: float) -> float:
	return roundf(v / BLOCK) * BLOCK
