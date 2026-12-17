class_name TWWorld
extends Node3D
## Real Taiwan from OpenStreetMap: streams 2 km tiles of land, streets, sidewalks, street lamps
## and building blocks around the player, keeps colliders for the buildings close by, and moves
## the world origin with the player so a ride from Kaohsiung to Taipei stays precise.

signal rebased(dx: float, dz: float)

static var inst: TWWorld
## The street-level ground slab collides on its own layer, so a station exit can let you walk down
## through it while the rest of the world stays solid.
const GROUND_LAYER := 128
static var ox := 0.0
static var oz := 0.0
const REBASE := 3000.0
const COL_R := 70.0

var target: Node3D
var radius := 1
var tiles := {}          # Vector2i -> {"node": Node3D, "data": Dictionary, "grid": Dictionary}
var _inflight := {}      # Vector2i -> task id
var _queue: Array[Vector2i] = []
var _done: Array = []
var _mx := Mutex.new()
var _center := Vector2i(999999, 999999)
var _cbody: StaticBody3D
var _colliders := {}     # "tx_tz_i" -> CollisionShape3D
var _col_t := 0.0
var hidden_id := ""
var lock_origin := false
var ride_lock := false

var mat_land: ShaderMaterial
var mat_road: ShaderMaterial
var mat_walk: ShaderMaterial
var mat_bld: ShaderMaterial
var mat_det: ShaderMaterial
var _pole: CylinderMesh
var _head: BoxMesh
var _glow: QuadMesh
var mat_bed: StandardMaterial3D
var mat_steel: StandardMaterial3D
var _pier: BoxMesh

static func active() -> bool:
	return inst != null and is_instance_valid(inst) and TWData.available

## Global (geo) coordinates of a local position, as 64-bit floats.
static func gx(p: Vector3) -> float:
	return p.x + ox

static func gz(p: Vector3) -> float:
	return p.z + oz

static func geo_to_local(x: float, y: float, z: float) -> Vector3:
	return Vector3(x - ox, y, z - oz)

func _ready() -> void:
	inst = self
	TWData.init()
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	nt.noise = fn
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	mat_land = ShaderMaterial.new()
	mat_land.shader = load("res://shaders/land.gdshader")
	mat_land.set_shader_parameter("noise_tex", nt)
	mat_road = ShaderMaterial.new()
	mat_road.shader = load("res://shaders/road.gdshader")
	mat_road.set_shader_parameter("noise_tex", nt)
	mat_walk = mat_road
	mat_bld = ShaderMaterial.new()
	mat_bld.shader = load("res://shaders/facade.gdshader")
	mat_bld.set_shader_parameter("detail_r", TWDetail.VIS - 120.0)
	mat_det = ShaderMaterial.new()
	mat_det.shader = load("res://shaders/street_detail.gdshader")
	TWDetail.setup_signs(mat_det)
	_pole = CylinderMesh.new()
	_pole.top_radius = 0.07
	_pole.bottom_radius = 0.1
	_pole.height = 8.0
	_pole.radial_segments = 6
	_pole.material = U.mat(Color(0.25, 0.26, 0.27), 0.4, 0.7)
	_head = BoxMesh.new()
	_head.size = Vector3(0.35, 0.12, 0.9)
	_head.material = U.emissive(Color(1.0, 0.95, 0.88), 6.0)
	_glow = QuadMesh.new()
	_glow.size = Vector2(5.0, 5.0)
	_glow.material = U.glow_material(Color(1.0, 0.94, 0.86, 0.5), 1.6)
	mat_bed = StandardMaterial3D.new()
	mat_bed.albedo_color = Color(0.3, 0.28, 0.26)
	mat_bed.roughness = 0.95
	mat_bed.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_steel = U.mat(Color(0.55, 0.55, 0.56), 0.25, 0.9)
	mat_steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pier = BoxMesh.new()
	_pier.size = Vector3(2.2, 1.0, 2.2)
	_pier.material = U.mat(Color(0.6, 0.6, 0.58), 0.85, 0.0)
	_cbody = StaticBody3D.new()
	_cbody.collision_layer = 1
	add_child(_cbody)

## Open stair wells: up to eight [centre Vector2 (local xz), half size Vector2, angle] where the ground
## is not drawn.
func set_holes(h: Array) -> void:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	for i in 8:
		if i < h.size():
			var e: Array = h[i]
			var c: Vector2 = e[0]
			var hs: Vector2 = e[1]
			var ang: float = e[2]
			a.append(Vector4(c.x, c.y, cos(ang), sin(ang)))
			b.append(Vector4(hs.x, hs.y, 1.0, 0.0))
		else:
			a.append(Vector4.ZERO)
			b.append(Vector4.ZERO)
	for m: ShaderMaterial in [mat_land, mat_road]:
		m.set_shader_parameter("hole_a", a)
		m.set_shader_parameter("hole_b", b)

func set_wetness(w: float) -> void:
	for m: ShaderMaterial in [mat_land, mat_road, mat_bld, mat_det]:
		m.set_shader_parameter("wetness", w)

## 0 night .. 1 day: lit windows glow at night and read as glass in daylight.
var daylight := 0.0
var _raw := {}   # building lists of tiles not streamed in yet, for in_building

func set_daylight(d: float) -> void:
	daylight = d
	mat_bld.set_shader_parameter("window_energy", lerpf(2.4, 0.55, clampf(d, 0.0, 1.0)))
	mat_det.set_shader_parameter("window_energy", lerpf(2.4, 0.55, clampf(d, 0.0, 1.0)))
	mat_det.set_shader_parameter("arc_light", lerpf(1.0, 0.12, clampf(d, 0.0, 1.0)))

func _process(dt: float) -> void:
	if target == null or not TWData.available:
		return
	var tp := target.global_position
	if not lock_origin and not ride_lock and (absf(tp.x) > REBASE or absf(tp.z) > REBASE):
		rebase(snappedf(tp.x, 512.0), snappedf(tp.z, 512.0))
		tp = target.global_position
	var c := TWData.tile_of(gx(tp), gz(tp))
	if c != _center:
		_center = c
		_refresh()
	_pump()
	_collect()
	_col_t -= dt
	if _col_t <= 0.0:
		_col_t = 0.3
		_update_colliders(tp)

## Shifts the origin by (dx, dz) metres. Everything in this world moves back by the same amount;
## the signal lets the player, trains, traffic and people follow.
func rebase(dx: float, dz: float) -> void:
	if dx == 0.0 and dz == 0.0:
		return
	ox += dx
	oz += dz
	for k: Vector2i in tiles:
		var n: Node3D = tiles[k]["node"]
		n.position = _tile_pos(k)
	for id: String in _colliders:
		var cs: CollisionShape3D = _colliders[id]
		cs.position -= Vector3(dx, 0, dz)
	rebased.emit(dx, dz)

func _tile_pos(k: Vector2i) -> Vector3:
	var t := TWData.tile_size()
	return Vector3((k.x + 0.5) * t - ox, 0, (k.y + 0.5) * t - oz)

func _refresh() -> void:
	var want := {}
	var list: Array[Vector2i] = []
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var k := Vector2i(_center.x + dx, _center.y + dz)
			if not TWData.has_tile(k):
				continue
			want[k] = true
			if not tiles.has(k) and not _inflight.has(k):
				list.append(k)
	list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - _center).length_squared() < (b - _center).length_squared())
	_queue = list
	for k: Vector2i in tiles.keys():
		if not want.has(k):
			_drop(k)

func _drop(k: Vector2i) -> void:
	var t: Dictionary = tiles[k]
	(t["node"] as Node3D).queue_free()
	tiles.erase(k)
	var pre := "%d_%d_" % [k.x, k.y]
	for id: String in _colliders.keys():
		if id.begins_with(pre):
			(_colliders[id] as Node).queue_free()
			_colliders.erase(id)

func _pump() -> void:
	while not _queue.is_empty() and _inflight.size() < 2:
		var k: Vector2i = _queue.pop_front()
		if tiles.has(k) or _inflight.has(k):
			continue
		_inflight[k] = WorkerThreadPool.add_task(_job.bind(k), false, "tile")

func _job(k: Vector2i) -> void:
	var d := TWData.load_tile(k)
	_clear(k, d)
	var r := {"key": k, "data": d}
	if not d.is_empty():
		r["arrays"] = TWMesh.build(d)
	_mx.lock()
	_done.append(r)
	_mx.unlock()

## Sites modelled by hand, as geo boxes: 高雄車站, and the four glass exit pavilions of 美麗島,
## which the map has as plain blocks right where the station builds its own.
static var CLEAR: Array[Rect2] = [
	KHHStation.SITE,
	Rect2(-657.75, -2820.5, 8.0, 8.0), Rect2(-656.5, -2757.5, 8.0, 8.0),
	Rect2(-585.0, -2756.25, 8.0, 8.0), Rect2(-575.25, -2823.75, 8.0, 8.0),
]

## Map blocks on sites that are modelled by hand are taken out, walls and colliders alike.
static func _clear(k: Vector2i, d: Dictionary) -> void:
	if d.is_empty():
		return
	var T := TWData.tile_size()
	var off := Vector2((k.x + 0.5) * T, (k.y + 0.5) * T)
	var tile := Rect2(off - Vector2(T, T) * 0.5, Vector2(T, T))
	var sites: Array = []
	for r: Rect2 in CLEAR:
		if tile.intersects(r):
			sites.append(r)
	if sites.is_empty():
		return
	var keep: Array = []
	for b: Array in d["blds"]:
		var g := off + (b[2] as Vector2)
		var out := true
		for r: Rect2 in sites:
			if r.has_point(g):
				out = false
				break
		if out:
			keep.append(b)
	d["blds"] = keep

## Loads every tile around the target right now (used at start so the player never sees an empty world).
func build_all_now() -> void:
	if target == null or not TWData.available:
		return
	var tp := target.global_position
	_center = TWData.tile_of(gx(tp), gz(tp))
	_refresh()
	for k in _queue:
		_job(k)
	_queue.clear()
	_collect(true)
	_update_colliders(tp)

func _collect(all := false) -> void:
	_mx.lock()
	var list := _done.duplicate()
	_done.clear()
	_mx.unlock()
	for r: Dictionary in list:
		var k: Vector2i = r["key"]
		if _inflight.has(k):
			WorkerThreadPool.wait_for_task_completion(_inflight[k])
			_inflight.erase(k)
		if (k - _center).length() > radius * 1.5 + 0.1 or tiles.has(k):
			continue
		var node := Node3D.new()
		node.name = "tile_%d_%d" % [k.x, k.y]
		node.position = _tile_pos(k)
		add_child(node)
		tiles[k] = {"node": node, "data": r["data"], "grid": {}}
		if not r.has("arrays"):
			continue
		var a: Dictionary = r["arrays"]
		tiles[k]["grid"] = a["grid"]
		tiles[k]["fronts"] = a["fronts"]
		_mesh(node, a["land"], mat_land, false, 0.0)
		_mesh(node, a["walk"], mat_walk, false, 0.0)
		_mesh(node, a["road"], mat_road, false, 0.0)
		for sk: Vector2i in a["pieces"]:
			_mesh(node, a["pieces"][sk], mat_bld, true, 2600.0)
		var arc := PackedVector3Array()
		for dk: Vector2i in a["detail"]:
			_mesh(node, a["detail"][dk], mat_det, true, TWDetail.VIS)
			arc.append_array(a["detail"][dk].get("lights", PackedVector3Array()))
		node.set_meta("arc_lights", arc)
		_lamps(node, a["lamps"], a["lamp_dirs"])
		_mesh(node, a["bed"], mat_bed, false, 2600.0)
		_mesh(node, a["steel"], mat_steel, false, 500.0)
		_piers(node, a["piers"])
		# a thick ground slab so stations and passages can sit below street level
		var body := StaticBody3D.new()
		body.collision_layer = GROUND_LAYER
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var t := TWData.tile_size()
		bs.size = Vector3(t, 2.0, t)
		cs.shape = bs
		cs.position = Vector3(0, -1.0, 0)
		body.add_child(cs)
		node.add_child(body)
		node.set_meta("lamps", _lamp_world(node, a["lamps"]))
		if not all:
			break   # one tile per frame keeps the frame rate steady

func _mesh(parent: Node3D, s: Dictionary, mat: Material, shadows: bool, vis_end: float) -> void:
	var v: PackedVector3Array = s["v"]
	if v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = s["n"]
	arr[Mesh.ARRAY_TEX_UV] = s["uv"]
	if not (s["uv2"] as PackedVector2Array).is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = s["uv2"]
	if not (s["c"] as PackedColorArray).is_empty():
		arr[Mesh.ARRAY_COLOR] = s["c"]
	arr[Mesh.ARRAY_INDEX] = s["i"]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = 200.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mi)

func _lamps(parent: Node3D, pos: PackedVector3Array, dirs: PackedVector2Array) -> void:
	if pos.is_empty():
		return
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var glows: Array[Transform3D] = []
	for i in pos.size():
		var p := pos[i]
		var d := dirs[i]
		var basis := Basis.looking_at(Vector3(d.x, 0, d.y), Vector3.UP)
		poles.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 4.0, 0)))
		heads.append(Transform3D(basis, p + Vector3(d.x * 0.6, 7.95, d.y * 0.6)))
		glows.append(Transform3D(Basis.IDENTITY, p + Vector3(d.x * 0.6, 7.7, d.y * 0.6)))
	for pair: Array in [[_pole, poles], [_head, heads], [_glow, glows]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[0]
		var xs: Array[Transform3D] = pair[1]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 900.0
		parent.add_child(mi)

func _piers(parent: Node3D, pos: PackedVector3Array) -> void:
	if pos.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _pier
	mm.instance_count = pos.size()
	for i in pos.size():
		var p := pos[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(1, p.y, 1)), Vector3(p.x, p.y * 0.5, p.z)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = 2600.0
	parent.add_child(mi)

func _lamp_world(_node: Node3D, pos: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in pos:
		out.append(p + Vector3(0, 7.55, 0))
	return out

## Street lamps near p, in local coordinates (for the pool of real lights).
func lamps_near(p: Vector3, count: int) -> PackedVector3Array:
	return _near(p, count, "lamps", 90000.0)

## Arcade ceiling lights near p (for the small pool of down lights under the arcades).
func arc_lights_near(p: Vector3, count: int) -> PackedVector3Array:
	return _near(p, count, "arc_lights", 1600.0)

func _near(p: Vector3, count: int, key: String, r2: float) -> PackedVector3Array:
	var all: Array[Vector3] = []
	for k: Vector2i in tiles:
		var n: Node3D = tiles[k]["node"]
		var off := n.position
		if absf(off.x - p.x) > 1400.0 or absf(off.z - p.z) > 1400.0:
			continue
		var arr: PackedVector3Array = n.get_meta(key, PackedVector3Array())
		for v in arr:
			var w := v + off
			if w.distance_squared_to(p) < r2:
				all.append(w)
	all.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(p) < b.distance_squared_to(p))
	var out := PackedVector3Array()
	for i in mini(count, all.size()):
		out.append(all[i])
	return out

# ------------------------------------------------------------ buildings near the player

func _for_buildings(p: Vector3, r: float, cb: Callable) -> void:
	for k: Vector2i in tiles:
		var t: Dictionary = tiles[k]
		var node: Node3D = t["node"]
		var lp := p - node.position
		var half := TWData.tile_size() * 0.5
		if lp.x < -half - r or lp.x > half + r or lp.z < -half - r or lp.z > half + r:
			continue
		var grid: Dictionary = t["grid"]
		var blds: Array = (t["data"] as Dictionary).get("blds", [])
		var g0 := Vector2i(floori((lp.x - r) / TWMesh.GRID), floori((lp.z - r) / TWMesh.GRID))
		var g1 := Vector2i(floori((lp.x + r) / TWMesh.GRID), floori((lp.z + r) / TWMesh.GRID))
		for gz_ in range(g0.y, g1.y + 1):
			for gx_ in range(g0.x, g1.x + 1):
				var gk := Vector2i(gx_, gz_)
				if not grid.has(gk):
					continue
				for bi in (grid[gk] as PackedInt32Array):
					cb.call(k, bi, blds[bi], node.position)

func _update_colliders(p: Vector3) -> void:
	var keep := {}
	_for_buildings(p, COL_R, func(k: Vector2i, bi: int, b: Array, off: Vector3) -> void:
		var id := "%d_%d_%d" % [k.x, k.y, bi]
		var c: Vector2 = b[2]
		var w := off + Vector3(c.x, 0, c.y)
		if Vector2(w.x - p.x, w.z - p.z).length() > COL_R + 30.0:
			return
		keep[id] = true
		if _colliders.has(id):
			(_colliders[id] as CollisionShape3D).disabled = id == hidden_id
			return
		var fr: Array = tiles[k].get("fronts", [])
		var cs := CollisionShape3D.new()
		cs.shape = _bld_shape(b, fr[bi] if bi < fr.size() else PackedByteArray())
		cs.position = Vector3(off.x, 0.0, off.z)
		cs.disabled = id == hidden_id
		_cbody.add_child(cs)
		_colliders[id] = cs)
	for id: String in _colliders.keys():
		if not keep.has(id):
			(_colliders[id] as Node).queue_free()
			_colliders.erase(id)

## The building's real walls as a collision shape (tile-local), so nobody walks through a corner the
## old bounding box missed or bumps into air it overreached. Arcade edges keep their walkway open:
## the wall above it, the shop fronts and columns below.
func _bld_shape(b: Array, fl: PackedByteArray) -> ConcavePolygonShape3D:
	var h := float(b[0])
	var pts: PackedVector2Array = b[5]
	var n := pts.size()
	var f3 := PackedVector3Array()
	var H := TWMesh.ARC_H
	var D := TWMesh.ARC_D
	var quad := func(p: Vector2, q: Vector2, y0: float, y1: float) -> void:
		f3.append_array([Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y),
			Vector3(p.x, y0, p.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y)])
	var cen := Vector2.ZERO
	for p in pts:
		cen += p
	cen /= maxf(1.0, n)
	var sg := TWMesh.wind(pts)
	for i in n:
		var a := pts[i]
		var e := pts[(i + 1) % n] - a
		var L := e.length()
		if L < 0.05:
			continue
		var f := int(fl[i]) if i < fl.size() else 0
		var u := e / L
		var wn := Vector2(u.y, -u.x) * sg
		if f & 2:
			quad.call(a, a + e, H, h)
			var il := TWDetail.inner_line(pts, fl, i, cen, L, u, wn)
			quad.call(il[0], il[1], 0.0, H)
			for t: float in TWDetail.column_ts(L, bool(il[3])):
				var c := TWDetail.column_at(a, u, wn, t)
				var r := 0.27
				var cs4 := [c + (u + wn) * r, c + (u - wn) * r, c + (-u - wn) * r, c + (-u + wn) * r]
				for k in 4:
					quad.call(cs4[k], cs4[(k + 1) % 4], 0.0, H)
		elif f & 12:
			var t0 := D if f & 4 else 0.0
			var t1 := L - D if f & 8 else L
			if t1 > t0 + 0.05:
				quad.call(a + u * t0, a + u * t1, 0.0, H)
			quad.call(a, a + e, H, h)
		else:
			quad.call(a, a + e, 0.0, h)
	var tri := Geometry2D.triangulate_polygon(pts)
	for t in tri:
		f3.append(Vector3(pts[t].x, h, pts[t].y))
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(f3)
	return sh

## True when the world point p (y ignored) is inside a building footprint, grown by pad metres.
func in_building(p: Vector3, pad := 0.0) -> bool:
	var hit := [false]
	_for_buildings(p, 30.0, func(_k: Vector2i, _bi: int, b: Array, off: Vector3) -> void:
		if hit[0]:
			return
		var hx: Vector2 = b[3]
		var c: Vector2 = b[2]
		var yaw: float = b[4]
		var d := p - (off + Vector3(c.x, 0, c.y))
		var lx := d.x * cos(yaw) + d.z * sin(yaw)
		var lz := -d.x * sin(yaw) + d.z * cos(yaw)
		if absf(lx) < hx.x + pad and absf(lz) < hx.y + pad:
			hit[0] = true)
	if hit[0]:
		return true
	# a station can be built before the tiles round it have streamed in; read those from disk
	var k := TWData.tile_of(gx(p), gz(p))
	if tiles.has(k):
		return false
	if not _raw.has(k):
		var d := TWData.load_tile(k)
		_clear(k, d)
		_raw[k] = d.get("blds", [])
		if _raw.size() > 24:
			_raw.erase(_raw.keys()[0])
	var T := TWData.tile_size()
	var off := Vector2((k.x + 0.5) * T, (k.y + 0.5) * T)
	var q := Vector2(gx(p), gz(p)) - off
	for b: Array in _raw[k]:
		var c: Vector2 = b[2]
		var hx: Vector2 = b[3]
		# same reach as the streamed lookup grid, so a huge map outline does not swallow everything
		if q.distance_to(c) > 30.0 + TWMesh.GRID * 1.5 or q.distance_to(c) > hx.length() + pad:
			continue
		var yaw: float = b[4]
		var d2 := q - c
		var lx := d2.x * cos(yaw) + d2.y * sin(yaw)
		var lz := -d2.x * sin(yaw) + d2.y * cos(yaw)
		if absf(lx) < hx.x + pad and absf(lz) < hx.y + pad:
			return true
	return false

## Building records in the shape Interiors expects, nearest first.
func buildings_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	_for_buildings(p, r + 30.0, func(k: Vector2i, bi: int, b: Array, off: Vector3) -> void:
		var hx: Vector2 = b[3]
		var hgt: float = b[0]
		if hx.x < 3.0 or hx.y < 3.0 or hx.x > 28.0 or hx.y > 28.0 or hgt > 70.0 or hgt < 5.0:
			return
		var c: Vector2 = b[2]
		var yaw: float = b[4]
		var w := off + Vector3(c.x, 0, c.y)
		var d := p - w
		var cy := cos(yaw)
		var sy := sin(yaw)
		var lx := d.x * cy + d.z * sy
		var lz := -d.x * sy + d.z * cy
		var ex := maxf(0.0, absf(lx) - hx.x)
		var ez := maxf(0.0, absf(lz) - hx.y)
		var dist := sqrt(ex * ex + ez * ez)
		if dist > r:
			return
		# the door faces the player's side, which is the street side they walked up from
		var side := Vector2(lx, lz)
		out.append({"kind": "tw", "id": "%d_%d_%d" % [k.x, k.y, bi], "pos": w, "size": Vector3(hx.x * 2.0, hgt, hx.y * 2.0),
			"tw_yaw": yaw, "block": Vector2(w.x, w.z) - side.normalized() * 40.0, "seed": TWMesh.hash2(c), "dist": dist}))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
	return out

func hide_building(rec: Dictionary) -> void:
	hidden_id = String(rec["id"])
	var pos: Vector3 = rec["pos"]
	var sz: Vector3 = rec["size"]
	mat_bld.set_shader_parameter("hide_box", Vector4(pos.x, pos.z, sz.x * 0.5, sz.z * 0.5))
	mat_bld.set_shader_parameter("hide_yaw", float(rec["tw_yaw"]))
	lock_origin = true
	if _colliders.has(hidden_id):
		(_colliders[hidden_id] as CollisionShape3D).disabled = true

func unhide() -> void:
	if _colliders.has(hidden_id):
		(_colliders[hidden_id] as CollisionShape3D).disabled = false
	hidden_id = ""
	mat_bld.set_shader_parameter("hide_box", Vector4(0, 0, -1, -1))
	lock_origin = false

# ------------------------------------------------------------ roads for traffic and people

## A random road near p, returned as world-local points. drivable picks car roads; otherwise streets with sidewalks.
func random_road(p: Vector3, r: float, drivable: bool) -> Array:
	var cands: Array = []
	for k: Vector2i in tiles:
		var t: Dictionary = tiles[k]
		var node: Node3D = t["node"]
		var off := node.position
		var half := TWData.tile_size() * 0.5
		if p.x - off.x < -half - r or p.x - off.x > half + r or p.z - off.z < -half - r or p.z - off.z > half + r:
			continue
		for rd: Array in (t["data"] as Dictionary).get("roads", []):
			var c := int(rd[0])
			if drivable and c > 5:
				continue
			if not drivable and (c < 2 or c > 6):
				continue
			var pts: PackedVector2Array = rd[4]
			var mid := pts[pts.size() / 2]
			if Vector2(mid.x + off.x - p.x, mid.y + off.z - p.z).length() < r:
				cands.append([rd, off])
	if cands.is_empty():
		return []
	var pick: Array = cands[randi() % cands.size()]
	var rd2: Array = pick[0]
	var off2: Vector3 = pick[1]
	var src: PackedVector2Array = rd2[4]
	var w := PackedVector2Array()
	for q in src:
		w.append(Vector2(q.x + off2.x, q.y + off2.z))
	return [int(rd2[0]), int(rd2[1]), w, String(rd2[3])]

## Name of the nearest named road, for the location line on the HUD.
func road_name_near(p: Vector3) -> String:
	var best := ""
	var bd := 60.0
	for k: Vector2i in tiles:
		var t: Dictionary = tiles[k]
		var off: Vector3 = (t["node"] as Node3D).position
		var lp := Vector2(p.x - off.x, p.z - off.z)
		var half := TWData.tile_size() * 0.5
		if absf(lp.x) > half + 80.0 or absf(lp.y) > half + 80.0:
			continue
		for rd: Array in (t["data"] as Dictionary).get("roads", []):
			var nm := String(rd[3])
			if nm == "":
				continue
			var pts: PackedVector2Array = rd[4]
			for i in range(1, pts.size()):
				var cp := Geometry2D.get_closest_point_to_segment(lp, pts[i - 1], pts[i])
				var dd := cp.distance_to(lp)
				if dd < bd:
					bd = dd
					best = nm
	return best

## A spot on the sidewalk of the street nearest p, facing along it: [position, yaw].
func spawn_point(p: Vector3) -> Array:
	var best := Vector3(p.x, 0.2, p.z)
	var bd := INF
	var bf := Vector2(1, 0)
	var bhw := 4.0
	for k: Vector2i in tiles:
		var t: Dictionary = tiles[k]
		var off: Vector3 = (t["node"] as Node3D).position
		for rd: Array in (t["data"] as Dictionary).get("roads", []):
			var c := int(rd[0])
			if c < 2 or c > 5:
				continue
			var pts: PackedVector2Array = rd[4]
			for i in pts.size() - 1:
				var a := pts[i] + Vector2(off.x, off.z)
				var b := pts[i + 1] + Vector2(off.x, off.z)
				var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, b)
				var d := q.distance_squared_to(Vector2(p.x, p.z))
				if d < bd and a.distance_to(b) > 4.0:
					bd = d
					bf = (b - a).normalized()
					bhw = TWMesh.road_half(c, int(rd[1]))
					best = Vector3(q.x, 0.2, q.y)
	var right := Vector2(-bf.y, bf.x)
	best += Vector3(right.x, 0, right.y) * (bhw + 1.6)
	return [best, atan2(-bf.x, -bf.y)]

## Is there land within r metres of p (going by the tile's land mask)?
func on_land(p: Vector3, r: float) -> bool:
	for o: Vector2 in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		var x := gx(p) + o.x
		var z := gz(p) + o.y
		var k := TWData.tile_of(x, z)
		if not tiles.has(k):
			continue
		var d: Dictionary = tiles[k]["data"]
		if not d.has("mask"):
			continue
		var t := TWData.tile_size()
		if TWData.land_at(d["mask"], x / t - k.x, z / t - k.y):
			return true
	return false

## Street and rail lines within r of p, as world-local segments for the minimap:
## [[class or -1 for rail, kind, PackedVector2Array], ...]
func lines_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	for k: Vector2i in tiles:
		var t: Dictionary = tiles[k]
		var off: Vector3 = (t["node"] as Node3D).position
		var half := TWData.tile_size() * 0.5
		if absf(p.x - off.x) > half + r or absf(p.z - off.z) > half + r:
			continue
		var d: Dictionary = t["data"]
		for rd: Array in d.get("roads", []):
			var pts: PackedVector2Array = rd[4]
			if not _near_pts(pts, off, p, r):
				continue
			out.append([int(rd[0]), int(rd[1]), _shift(pts, off)])
		for rl: Array in d.get("rails", []):
			var pts2: PackedVector2Array = rl[4]
			if not _near_pts(pts2, off, p, r):
				continue
			out.append([-1, int(rl[0]), _shift(pts2, off)])
	return out

func _near_pts(pts: PackedVector2Array, off: Vector3, p: Vector3, r: float) -> bool:
	var lp := Vector2(p.x - off.x, p.z - off.z)
	var step := maxi(1, pts.size() / 6)
	var i := 0
	while i < pts.size():
		if absf(pts[i].x - lp.x) < r + 200.0 and absf(pts[i].y - lp.y) < r + 200.0:
			return true
		i += step
	return absf(pts[pts.size() - 1].x - lp.x) < r + 200.0 and absf(pts[pts.size() - 1].y - lp.y) < r + 200.0

func _shift(pts: PackedVector2Array, off: Vector3) -> PackedVector2Array:
	var w := PackedVector2Array()
	w.resize(pts.size())
	for i in pts.size():
		w[i] = pts[i] + Vector2(off.x, off.z)
	return w
