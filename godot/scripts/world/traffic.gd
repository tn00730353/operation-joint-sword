class_name Traffic
extends Node3D
## Cars and scooters on the road grid around the player, drawn with MultiMesh.
## With the modelled vehicles in assets/vehicles (built by ci/car_build.py), each model gets a
## near and a far MultiMesh; without them the old block shapes stand in.

const VDIR := "res://assets/vehicles/"
const CAR_MODELS := ["sedan", "sedan", "hatch", "hatch", "suv", "suv", "mpv", "truck"]
const NEAR := 48.0
var weather: Weather
var _vm := {}        # model name -> [near MultiMesh, far MultiMesh]
var _vcount := {}    # model name -> [near used, far used]
var _lamps: Array[StandardMaterial3D] = []
var _paint: StandardMaterial3D

const RANGE := 360.0
var target: Node3D
var cars: Array = []   # each: {axis, line, lane, s, v, dir, scooter, col}
var _body: MultiMesh
var _cabin: MultiMesh
var _head: MultiMesh
var _tail: MultiMesh
var _scoot: MultiMesh
var _rider: MultiMesh
var count := 70
var panic := false

func _ready() -> void:
	_load_models()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.18
	paint.metallic = 0.55
	paint.clearcoat_enabled = true
	_body = _mk(_box(Vector3(1.85, 0.72, 4.4), paint), true)
	_cabin = _mk(_box(Vector3(1.62, 0.58, 2.3), U.mat(Color(0.02, 0.025, 0.03), 0.05, 0.3)), false)
	var hq := QuadMesh.new()
	hq.size = Vector2(1.6, 1.6)
	hq.material = U.glow_material(Color(1.0, 0.95, 0.85, 0.9), 2.4)
	_head = _mk(hq, false)
	var tq := QuadMesh.new()
	tq.size = Vector2(0.9, 0.9)
	tq.material = U.glow_material(Color(1.0, 0.08, 0.05, 0.9), 2.2)
	_tail = _mk(tq, false)
	_scoot = _mk(_box(Vector3(0.62, 0.75, 1.75), paint), true)
	_rider = _mk(_box(Vector3(0.55, 0.95, 0.5), paint), true)

## The modelled vehicles: one mesh per model and distance, with paint taken from each car's colour.
func _load_models() -> void:
	if not ResourceLoader.exists(VDIR + "sedan.glb"):
		return
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.22
	_paint.metallic = 0.45
	_paint.clearcoat_enabled = true
	_paint.clearcoat_roughness = 0.08
	for nm: String in ["sedan", "hatch", "suv", "mpv", "taxi", "truck", "scooter", "scooter_m"]:
		var pair: Array = []
		for suffix: String in ["", "_far"]:
			var path := VDIR + nm + suffix + ".glb"
			if not ResourceLoader.exists(path):
				path = VDIR + nm + ".glb"
			if not ResourceLoader.exists(path):
				break
			var mesh := _mesh_of(load(path) as PackedScene)
			if mesh == null:
				break
			var mm := _mk(mesh, true)
			var mi := mm.get_meta("mi") as MultiMeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if suffix == "" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if suffix == "_far":
				mi.visibility_range_end = RANGE * 1.2
			pair.append(mm)
		if pair.size() == 2:
			_vm[nm] = pair
			_vcount[nm] = [0, 0]

func _mesh_of(ps: PackedScene) -> Mesh:
	if ps == null:
		return null
	var root := ps.instantiate()
	var mis := root.find_children("*", "MeshInstance3D", true, false)
	if mis.is_empty():
		root.free()
		return null
	var src: Mesh = (mis[0] as MeshInstance3D).mesh
	var mesh := src.duplicate() as Mesh
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as StandardMaterial3D
		if m == null:
			continue
		match m.resource_name:
			"paint":
				mesh.surface_set_material(i, _paint)
			"glass":
				var g := m.duplicate() as StandardMaterial3D
				g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				g.albedo_color = Color(0.03, 0.04, 0.05, 0.62)
				g.roughness = 0.04
				g.metallic = 0.3
				mesh.surface_set_material(i, g)
			"lamp_front", "lamp_rear", "lamp_amber", "sign":
				var l := m.duplicate() as StandardMaterial3D
				l.emission_enabled = true
				mesh.surface_set_material(i, l)
				_lamps.append(l)
	root.free()
	return mesh

func _box(size: Vector3, m: Material) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	return b

func _mk(mesh: Mesh, colors: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	mm.set_meta("mi", mi)
	return mm

func set_count(n: int) -> void:
	count = n
	cars.clear()

## Real-map mode: put the car on a random street near the player, in the right-hand lane.
func _spawn_real(car: Dictionary) -> void:
	var p := target.global_position if target else Vector3.ZERO
	car["real"] = true
	var r: Array = TWWorld.inst.random_road(p, RANGE, true)
	if r.is_empty() or (r[2] as PackedVector2Array).size() < 2:
		car["path"] = PackedVector2Array()
		return
	var pts: PackedVector2Array = r[2]
	if randf() < 0.5:
		pts.reverse()
	var c: int = r[0]
	var lanes: int = r[1]
	var hw := TWMesh.road_half(c, lanes)
	car["path"] = pts
	car["seg"] = randi() % (pts.size() - 1)
	car["t"] = randf() * pts[car["seg"]].distance_to(pts[car["seg"] + 1])
	car["off"] = hw * (0.5 if lanes >= 2 else 0.25) * (0.6 + 0.4 * randf())
	var scooter := randf() < (0.55 if c >= 4 else 0.35)
	car["scooter"] = scooter
	var lim: float = [27.0, 20.0, 16.0, 13.0, 11.0, 9.0, 6.0, 5.0][clampi(c, 0, 7)]
	car["v"] = lim * randf_range(0.6, 1.0)
	var cols := [Color(0.85, 0.85, 0.86), Color(0.06, 0.06, 0.07), Color(0.5, 0.52, 0.55), Color(0.55, 0.08, 0.07), Color(0.1, 0.18, 0.35), Color(0.9, 0.75, 0.1)]
	car["col"] = cols[randi() % cols.size()]
	if randf() < 0.07:
		car["col"] = Color(0.95, 0.78, 0.05)
	car["rider"] = [Color(0.1, 0.3, 0.6), Color(0.65, 0.1, 0.12), Color(0.85, 0.7, 0.1), Color(0.2, 0.2, 0.22)][randi() % 4]
	_pick_model(car)

## Which modelled vehicle this car is: yellow cars are cabs, scooters get one of two riders.
func _pick_model(car: Dictionary) -> void:
	if car["scooter"]:
		car["model"] = "scooter" if randf() < 0.5 else "scooter_m"
		var sc := [Color(0.85, 0.85, 0.86), Color(0.08, 0.08, 0.09), Color(0.12, 0.22, 0.45), Color(0.6, 0.1, 0.1), Color(0.75, 0.72, 0.62), Color(0.35, 0.55, 0.42)]
		car["col"] = sc[randi() % sc.size()]
	elif (car["col"] as Color).is_equal_approx(Color(0.95, 0.78, 0.05)):
		car["model"] = "taxi"
	else:
		car["model"] = CAR_MODELS[randi() % CAR_MODELS.size()]
		if car["model"] == "truck" and randf() < 0.6:
			car["col"] = [Color(0.85, 0.86, 0.88), Color(0.12, 0.24, 0.5)][randi() % 2]

## Where a real-map car is now, and which way it faces.
static func path_pose(pts: PackedVector2Array, seg: int, t: float, off: float) -> Array:
	var a := pts[seg]
	var b := pts[seg + 1]
	var d := b - a
	var l := maxf(d.length(), 0.001)
	var f := d / l
	var right := Vector2(-f.y, f.x)
	var q := a + f * t + right * off
	return [Vector3(q.x, 0.0, q.y), Vector3(f.x, 0.0, f.y)]

func _spawn(car: Dictionary, near: bool) -> void:
	if TWWorld.active() and TWWorld.inst.visible:
		_spawn_real(car)
		return
	car.erase("real")
	var p := target.global_position if target else Vector3.ZERO
	var axis := randi() % 2
	var dir := 1 if randf() < 0.5 else -1
	var lane_off := (2.4 if randf() < 0.6 else 5.6) * dir
	var line := City.road_snap((p.z if axis == 0 else p.x) + randf_range(-RANGE, RANGE))
	var along := (p.x if axis == 0 else p.z) + (randf_range(-RANGE, RANGE) if near else -dir * RANGE * randf_range(0.8, 1.0))
	if axis == 0:
		along = maxf(along, City.COAST_X + 20.0)
	elif line < City.COAST_X + 20.0:
		line += City.BLOCK * 2.0
	var scooter := randf() < 0.42
	car["axis"] = axis
	car["line"] = line + lane_off
	car["s"] = along
	car["dir"] = dir
	car["scooter"] = scooter
	car["v"] = randf_range(7.0, 13.0) if scooter else randf_range(8.0, 15.0)
	var cols := [Color(0.85, 0.85, 0.86), Color(0.06, 0.06, 0.07), Color(0.5, 0.52, 0.55), Color(0.55, 0.08, 0.07), Color(0.1, 0.18, 0.35), Color(0.9, 0.75, 0.1)]
	car["col"] = cols[randi() % cols.size()]
	if randf() < 0.07:
		car["col"] = Color(0.95, 0.78, 0.05) # taxi yellow
	car["rider"] = [Color(0.1, 0.3, 0.6), Color(0.65, 0.1, 0.12), Color(0.85, 0.7, 0.1), Color(0.2, 0.2, 0.22)][randi() % 4]
	_pick_model(car)

func _process(dt: float) -> void:
	if target == null:
		return
	while cars.size() < count:
		var c := {}
		_spawn(c, true)
		cars.append(c)
	var p := target.global_position
	# allocate with headroom so a car turning into a scooter on respawn never overflows
	var need := cars.size()
	if _body.instance_count != need:
		for m in [_body, _cabin, _scoot, _rider]:
			(m as MultiMesh).instance_count = need
		_head.instance_count = need * 2
		_tail.instance_count = need * 2
	var ic := 0
	var isc := 0
	var ih := 0
	for nm: String in _vm:
		for lod in 2:
			var vm: MultiMesh = _vm[nm][lod]
			if vm.instance_count != need:
				vm.instance_count = need
			_vcount[nm][lod] = 0
	if not _lamps.is_empty():
		# lamps glow brighter as night falls; tail lamps stay lit, as in traffic
		var night := 1.0 - clampf(weather.day if weather else 0.0, 0.0, 1.0)
		for l in _lamps:
			l.emission_energy_multiplier = lerpf(0.6, 3.2, night)
	var real := TWWorld.active() and TWWorld.inst.visible
	var respawns := 0
	for c in cars:
		var pos: Vector3
		var fwd: Vector3
		if real:
			if not c.has("real") or (c["path"] as PackedVector2Array).size() < 2:
				if respawns < 4:
					respawns += 1
					_spawn_real(c)
				continue
			var pts: PackedVector2Array = c["path"]
			var seg: int = c["seg"]
			var pose := path_pose(pts, seg, c["t"], c["off"])
			pos = pose[0]
			fwd = pose[1]
			var spd2: float = c["v"] * (1.4 if panic else 1.0)
			var to_p2 := p - pos
			if to_p2.dot(fwd) > 0.0 and to_p2.dot(fwd) < 14.0 and absf(to_p2.cross(fwd).y) < 2.2:
				spd2 = 0.0
			var t: float = float(c["t"]) + spd2 * dt
			while seg < pts.size() - 1 and t > pts[seg].distance_to(pts[seg + 1]):
				t -= pts[seg].distance_to(pts[seg + 1])
				seg += 1
			if seg >= pts.size() - 1 or pos.distance_to(Vector3(p.x, 0, p.z)) > RANGE * 1.15:
				c["path"] = PackedVector2Array()
				continue
			c["seg"] = seg
			c["t"] = t
			pose = path_pose(pts, seg, t, c["off"])
			pos = pose[0]
			fwd = pose[1]
		else:
			if c.has("real"):
				_spawn(c, true)
			var axis: int = c["axis"]
			var dir: int = c["dir"]
			var spd: float = c["v"] * (1.6 if panic else 1.0)
			# slow down for the player standing in the lane
			pos = Vector3(c["s"], 0, c["line"]) if axis == 0 else Vector3(c["line"], 0, c["s"])
			fwd = Vector3(dir, 0, 0) if axis == 0 else Vector3(0, 0, dir)
			var to_p := p - pos
			if to_p.dot(fwd) > 0.0 and to_p.dot(fwd) < 14.0 and absf(to_p.cross(fwd).y) < 2.2:
				spd = 0.0
			c["s"] = float(c["s"]) + spd * dir * dt
			pos = Vector3(c["s"], 0, c["line"]) if axis == 0 else Vector3(c["line"], 0, c["s"])
			if pos.distance_to(Vector3(p.x, 0, p.z)) > RANGE * 1.15 or not City.is_land(pos.x):
				_spawn(c, false)
				continue
		var basis := Basis.looking_at(fwd, Vector3.UP)
		var side := basis.x
		if not _vm.is_empty() and c.has("model"):
			var nm: String = c["model"]
			var lod := 0 if pos.distance_to(p) < NEAR else 1
			var mm: MultiMesh = _vm[nm][lod]
			var k: int = _vcount[nm][lod]
			if k < mm.instance_count:
				mm.set_instance_transform(k, Transform3D(basis, pos))
				mm.set_instance_color(k, c["col"])
				_vcount[nm][lod] = k + 1
			continue
		if c["scooter"]:
			var t := Transform3D(basis, pos + Vector3(0, 0.55, 0))
			_scoot.set_instance_transform(isc, t)
			_scoot.set_instance_color(isc, c["col"])
			_rider.set_instance_transform(isc, Transform3D(basis, pos + Vector3(0, 1.35, 0.1 * 0)))
			_rider.set_instance_color(isc, c["rider"])
			_head.set_instance_transform(ih, Transform3D(Basis.IDENTITY, pos + fwd * 0.95 + Vector3(0, 0.9, 0)))
			_tail.set_instance_transform(ih, Transform3D(Basis.IDENTITY, pos - fwd * 0.95 + Vector3(0, 0.8, 0)))
			ih += 1
			isc += 1
		else:
			_body.set_instance_transform(ic, Transform3D(basis, pos + Vector3(0, 0.62, 0)))
			_body.set_instance_color(ic, c["col"])
			_cabin.set_instance_transform(ic, Transform3D(basis, pos + Vector3(0, 1.26, 0) - fwd * 0.25))
			for sgn: float in [-1.0, 1.0]:
				_head.set_instance_transform(ih, Transform3D(Basis.IDENTITY, pos + fwd * 2.25 + side * 0.65 * sgn + Vector3(0, 0.7, 0)))
				_tail.set_instance_transform(ih, Transform3D(Basis.IDENTITY, pos - fwd * 2.25 + side * 0.7 * sgn + Vector3(0, 0.8, 0)))
				ih += 1
			ic += 1
	# respawned entries this frame leave gaps; hide them
	_body.visible_instance_count = ic
	_cabin.visible_instance_count = ic
	_scoot.visible_instance_count = isc
	_rider.visible_instance_count = isc
	_head.visible_instance_count = ih
	_tail.visible_instance_count = ih
	for nm: String in _vm:
		for lod in 2:
			(_vm[nm][lod] as MultiMesh).visible_instance_count = _vcount[nm][lod]
