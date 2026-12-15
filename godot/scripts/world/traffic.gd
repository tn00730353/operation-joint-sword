class_name Traffic
extends Node3D
## Cars and scooters on the road grid around the player, drawn with MultiMesh.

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
	add_child(mi)
	return mm

func set_count(n: int) -> void:
	count = n
	cars.clear()

func _spawn(car: Dictionary, near: bool) -> void:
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
	for c in cars:
		var axis: int = c["axis"]
		var dir: int = c["dir"]
		var spd: float = c["v"] * (1.6 if panic else 1.0)
		# slow down for the player standing in the lane
		var pos := Vector3(c["s"], 0, c["line"]) if axis == 0 else Vector3(c["line"], 0, c["s"])
		var fwd := Vector3(dir, 0, 0) if axis == 0 else Vector3(0, 0, dir)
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
