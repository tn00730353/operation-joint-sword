class_name Metro
extends Node3D
## An elevated metro line on the z = 0 avenue: stations with stairs, fare gates, platform barriers and signs,
## and a three-car train you can board, sit in and ride. Station names are real; the livery is our own.

signal announce(text: String)

const FLOOR_Y := 10.0
const CAR_L := 22.0
const CAR_W := 2.9
const CAR_GAP := 0.4
const CARS := 3
const DOORS := [-7.3, 0.0, 7.3]
const STATIONS := [
	["前鎮高中", "Cianjhen Senior High School"], ["凱旋", "Kaisyuan"], ["獅甲", "Shihjia"],
	["三多商圈", "Sanduo Shopping District"], ["中央公園", "Central Park"], ["美麗島", "Formosa Boulevard"],
	["高雄車站", "Kaohsiung Main Station"],
]
const FIRST_X := -768.0
const SPACING := 384.0
const VMAX := 22.0
const ACC := 1.0

var player: Player
## A train only, driven from outside (the real Taiwan railways use this), with no line or stations of its own.
var detached := false
var body_col := Color(0.78, 0.79, 0.8)
var stripe_col := Color(0.88, 0.32, 0.12)
var vmax := VMAX
var sound: Sound
var train: AnimatableBody3D
var s := 0.0
var v := 0.0
var dir := 1
var at := 0
var state := "dwell"
var timer := 8.0
var doors_open := 0.0
var door_panels: Array = []   # [MeshInstance3D, closed_x, sign]
var door_shapes: Array[CollisionShape3D] = []
var seats: Array[Marker3D] = []
var _run: AudioStreamPlayer
var _gate_cool := 0.0
var _solid: StandardMaterial3D
var _glass: StandardMaterial3D
var _font: Font

func _ready() -> void:
	_solid = StandardMaterial3D.new()
	_solid.vertex_color_use_as_albedo = true
	_solid.roughness = 0.45
	_solid.metallic = 0.35
	_solid.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glass = StandardMaterial3D.new()
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_color = Color(0.2, 0.26, 0.3, 0.3)
	_glass.roughness = 0.03
	_glass.metallic = 0.4
	_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_font = UIStyle.font()
	if not detached:
		_build_line()
		for i in STATIONS.size():
			_build_station(i)
	_build_train()
	s = station_x(0)
	if not detached:
		_place_train()
	_run = AudioStreamPlayer.new()
	_run.stream = U.load_stream("res://assets/audio/train_run_loop.ogg", true)
	_run.bus = "Ambience"
	_run.volume_db = -80.0
	add_child(_run)
	_run.play()

static func station_x(i: int) -> float:
	return FIRST_X + i * SPACING

# ---------- building helpers ----------
func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color, bas := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1] * h
		var w: Vector3 = f[2] * h
		var cc := n * h
		var pts := [cc - u - w, cc + u - w, cc + u + w, cc - u + w]
		for ti: int in [0, 2, 1, 0, 3, 2]:
			st.set_normal((bas * n).normalized())
			st.set_color(col)
			st.add_vertex(c + bas * (pts[ti] as Vector3))

func _mesh(parent: Node3D, st: SurfaceTool, mat: Material, collide: bool) -> ArrayMesh:
	var m := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	parent.add_child(mi)
	if collide and m.get_surface_count() > 0:
		var body: CollisionObject3D
		if parent is CollisionObject3D:
			body = parent as CollisionObject3D
		else:
			body = StaticBody3D.new()
			parent.add_child(body)
		var cs := CollisionShape3D.new()
		cs.shape = m.create_trimesh_shape()
		body.add_child(cs)
	return m

func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func _label(parent: Node3D, text: String, pos: Vector3, size: int, col: Color, yaw := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation.y = yaw
	l.shaded = false
	l.double_sided = false
	parent.add_child(l)
	return l

# ---------- line and stations ----------
func _build_line() -> void:
	var st := _st()
	var x0 := station_x(0) - 120.0
	var x1 := station_x(STATIONS.size() - 1) + 120.0
	var concrete := Color(0.5, 0.5, 0.49)
	_box(st, Vector3((x0 + x1) * 0.5, 8.4, 0), Vector3(x1 - x0, 1.0, 5.2), concrete)
	_box(st, Vector3((x0 + x1) * 0.5, 9.05, 2.5), Vector3(x1 - x0, 0.3, 0.2), concrete.darkened(0.1))
	_box(st, Vector3((x0 + x1) * 0.5, 9.05, -2.5), Vector3(x1 - x0, 0.3, 0.2), concrete.darkened(0.1))
	for rz: float in [-0.75, 0.75]:
		_box(st, Vector3((x0 + x1) * 0.5, 8.98, rz), Vector3(x1 - x0, 0.16, 0.08), Color(0.35, 0.33, 0.3))
	var x := x0
	while x <= x1:
		if fposmod(x, City.BLOCK) > 10.0 and fposmod(x, City.BLOCK) < City.BLOCK - 10.0:
			_box(st, Vector3(x, 3.95, 0), Vector3(1.6, 7.9, 1.6), concrete)
			_box(st, Vector3(x, 7.7, 0), Vector3(1.8, 0.6, 4.6), concrete)
		x += 32.0
	_mesh(self, st, _solid, true)

func _build_station(i: int) -> void:
	var xs := station_x(i)
	var root := Node3D.new()
	root.name = "station_%d" % i
	add_child(root)
	var st := _st()
	var gl := _st()
	var em := _st()
	var tile := Color(0.72, 0.71, 0.68)
	var steel := Color(0.3, 0.32, 0.34)
	var half := 36.0
	# platform on the +z side, flush with the train floor
	_box(st, Vector3(xs, FLOOR_Y - 0.35, 3.55), Vector3(half * 2.0, 0.7, 4.1), tile)
	_box(st, Vector3(xs, FLOOR_Y + 0.003, 1.72), Vector3(half * 2.0, 0.01, 0.3), Color(0.85, 0.7, 0.1))
	# half-height platform barrier with gaps where the doors stop
	var gaps: Array[float] = []
	for c in CARS:
		for d in DOORS:
			gaps.append(xs + (c - 1) * (CAR_L + CAR_GAP) + d)
	gaps.sort()
	var cur := xs - half
	for g in gaps:
		var a := g - 0.9
		if a > cur:
			_box(st, Vector3((cur + a) * 0.5, FLOOR_Y + 0.6, 1.62), Vector3(a - cur, 1.2, 0.08), steel)
			_box(gl, Vector3((cur + a) * 0.5, FLOOR_Y + 1.4, 1.62), Vector3(a - cur, 0.4, 0.03), Color.WHITE)
		cur = g + 0.9
	_box(st, Vector3((cur + xs + half) * 0.5, FLOOR_Y + 0.6, 1.62), Vector3(xs + half - cur, 1.2, 0.08), steel)
	# back wall, canopy, columns
	_box(st, Vector3(xs - 3.0, FLOOR_Y + 0.6, 5.55), Vector3(half * 2.0 - 6.0, 1.2, 0.15), steel)
	_box(st, Vector3(xs, FLOOR_Y + 4.0, 2.8), Vector3(half * 2.0 + 4.0, 0.25, 7.5), Color(0.82, 0.82, 0.8))
	for k in range(-3, 4):
		_box(st, Vector3(xs + k * 11.0, FLOOR_Y + 2.0, 5.2), Vector3(0.35, 4.0, 0.35), steel)
		_box(em, Vector3(xs + k * 11.0 + 5.5, FLOOR_Y + 3.86, 3.2), Vector3(4.0, 0.05, 0.25), Color.WHITE)
	# stairs down to the sidewalk, with a landing joining them to the platform
	var top_x := xs + half - 2.0
	_box(st, Vector3(top_x + 1.0, FLOOR_Y - 0.35, 7.6), Vector3(10.0, 0.7, 4.2), tile)
	_box(st, Vector3(top_x + 1.0, FLOOR_Y + 0.55, 9.72), Vector3(10.0, 1.1, 0.08), steel)
	var run := 25.0
	var steps := 62
	for k in steps:
		var t := (k + 0.5) / steps
		_box(st, Vector3(top_x + 6.0 + t * run, FLOOR_Y * (1.0 - t) - FLOOR_Y / steps * 0.5 + 0.02, 9.6), Vector3(run / steps, FLOOR_Y / steps, 2.0), tile.darkened(0.08))
	var slope := Basis(Vector3(0, 0, 1), -atan2(FLOOR_Y, run))
	var rail_len := sqrt(run * run + FLOOR_Y * FLOOR_Y)
	_box(st, Vector3(top_x + 6.0 + run * 0.5, FLOOR_Y * 0.5 + 0.95, 10.65), Vector3(rail_len, 0.06, 0.06), steel, slope)
	_box(st, Vector3(top_x + 6.0 + run * 0.5, FLOOR_Y * 0.5 + 0.95, 8.55), Vector3(rail_len, 0.06, 0.06), steel, slope)
	_box(st, Vector3(top_x + 6.0 + run * 0.5, FLOOR_Y * 0.5 + 0.45, 10.68), Vector3(rail_len, 1.0, 0.04), Color(0.55, 0.56, 0.57), slope)
	_box(st, Vector3(top_x + 6.0 + run * 0.5, FLOOR_Y * 0.5 + 0.45, 8.52), Vector3(rail_len, 1.0, 0.04), Color(0.55, 0.56, 0.57), slope)
	var ramp := StaticBody3D.new()
	var rcs := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	var flen := sqrt(run * run + FLOOR_Y * FLOOR_Y)
	rb.size = Vector3(flen, 0.2, 2.0)
	rcs.shape = rb
	ramp.position = Vector3(top_x + 6.0 + run * 0.5, FLOOR_Y * 0.5 - 0.1, 9.6)
	ramp.rotation.z = -atan2(FLOOR_Y, run)
	ramp.add_child(rcs)
	root.add_child(ramp)
	# fare gates at the bottom
	var gx := top_x + 6.0 + run + 1.5
	for gz: float in [8.65, 9.6, 10.55]:
		_box(st, Vector3(gx, 0.5, gz), Vector3(1.2, 1.0, 0.18), Color(0.85, 0.86, 0.88))
		_box(em, Vector3(gx - 0.45, 1.02, gz), Vector3(0.2, 0.02, 0.15), Color.WHITE)
	_mesh(root, st, _solid, true)
	_mesh(root, gl, _glass, false)
	var em_m := em.commit()
	var emi := MeshInstance3D.new()
	emi.mesh = em_m
	emi.material_override = U.emissive(Color(0.92, 0.96, 1.0), 3.5)
	root.add_child(emi)
	for k: float in [-22.0, 0.0, 22.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(xs + k, FLOOR_Y + 3.4, 3.2)
		l.light_color = Color(0.92, 0.96, 1.0)
		l.light_energy = 2.0
		l.omni_range = 16.0
		root.add_child(l)
	# signs: station name, next train board
	var name_zh: String = STATIONS[i][0]
	var name_en: String = STATIONS[i][1]
	for k: float in [-18.0, 18.0]:
		var board := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(5.6, 1.3, 0.08)
		board.mesh = bm
		board.material_override = U.mat(Color(0.12, 0.13, 0.15), 0.6)
		board.position = Vector3(xs + k, FLOOR_Y + 3.0, 5.45)
		root.add_child(board)
		_label(root, name_zh, Vector3(xs + k, FLOOR_Y + 3.18, 5.39), 96, Color(1, 1, 1), PI)
		_label(root, name_en, Vector3(xs + k, FLOOR_Y + 2.7, 5.39), 40, Color(0.8, 0.8, 0.8), PI)
	var lbl := _label(root, "", Vector3(xs, FLOOR_Y + 3.3, 1.9), 44, Color(1.0, 0.62, 0.2), 0.0)
	lbl.double_sided = true
	lbl.name = "board"
	root.set_meta("board", lbl)
	var sign_box := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(0.1, 0.9, 3.4)
	sign_box.mesh = sbm
	sign_box.material_override = U.mat(Color(0.1, 0.11, 0.13), 0.5)
	sign_box.position = Vector3(gx + 0.94, 3.6, 9.6)
	root.add_child(sign_box)
	var sl := _label(root, "%s站" % name_zh, Vector3(gx + 1.0, 3.62, 9.6), 80, Color(1, 1, 1), PI * 0.5)
	sl.pixel_size = 0.0045
	for lp in [Vector3(gx, 3.4, 9.6), Vector3(top_x + 6.0 + run * 0.5, FLOOR_Y * 0.5 + 3.2, 9.6)]:
		var gl_light := OmniLight3D.new()
		gl_light.position = lp
		gl_light.light_color = Color(0.92, 0.96, 1.0)
		gl_light.light_energy = 1.6
		gl_light.omni_range = 14.0
		root.add_child(gl_light)

# ---------- the train ----------
func _build_train() -> void:
	train = AnimatableBody3D.new()
	train.sync_to_physics = true
	add_child(train)
	var st := _st()
	var gl := _st()
	var em := _st()
	var deco := _st()
	var silver := body_col
	var stripe := stripe_col
	var inner := Color(0.9, 0.9, 0.88)
	var floor_c := Color(0.38, 0.4, 0.42)
	var seat_c := Color(0.2, 0.42, 0.5)
	var steel := Color(0.75, 0.76, 0.78)
	var hw := CAR_W * 0.5
	var h := 2.35
	for c in CARS:
		var cx := (c - 1) * (CAR_L + CAR_GAP)
		var x0 := cx - CAR_L * 0.5
		var x1 := cx + CAR_L * 0.5
		_box(st, Vector3(cx, -0.1, 0), Vector3(CAR_L, 0.2, CAR_W), floor_c)
		_box(st, Vector3(cx, -0.75, 0), Vector3(CAR_L - 1.0, 1.0, CAR_W - 0.3), Color(0.15, 0.15, 0.16))
		_box(st, Vector3(cx, h + 0.1, 0), Vector3(CAR_L, 0.2, CAR_W), silver)
		_box(st, Vector3(cx, h - 0.02, 0), Vector3(CAR_L, 0.04, CAR_W - 0.1), inner)
		for side: float in [-1.0, 1.0]:
			var z: float = side * hw
			# wall pieces between door openings
			var doors: Array[float] = []
			for d in DOORS:
				doors.append(cx + d)
			var edges: Array[float] = [x0]
			for d in doors:
				edges.append(d - 0.7)
				edges.append(d + 0.7)
			edges.append(x1)
			for k in range(0, edges.size(), 2):
				var a: float = edges[k]
				var b: float = edges[k + 1]
				var mid := (a + b) * 0.5
				var len_ab := b - a
				_box(st, Vector3(mid, 0.42, z), Vector3(len_ab, 0.84, 0.08), silver)
				_box(st, Vector3(mid, 2.15, z), Vector3(len_ab, 0.4, 0.08), silver)
				_box(st, Vector3(mid, 0.6, z + side * 0.05), Vector3(len_ab, 0.18, 0.02), stripe)
				_box(gl, Vector3(mid, 1.395, z), Vector3(len_ab, 1.11, 0.03), Color.WHITE)
				# window pillars
				var np := int(len_ab / 1.6)
				for q in range(1, np):
					_box(st, Vector3(a + q * len_ab / np, 1.4, z), Vector3(0.08, 1.12, 0.08), silver)
				# long bench seat and back between the doors
				var sa := a + 0.35
				var sb := b - 0.35
				if c == 0:
					sa = maxf(sa, x0 + 2.0)
				if c == CARS - 1:
					sb = minf(sb, x1 - 2.0)
				if sb - sa > 1.2:
					_box(st, Vector3((sa + sb) * 0.5, 0.44, z - side * 0.28), Vector3(sb - sa, 0.08, 0.48), seat_c)
					_box(st, Vector3((sa + sb) * 0.5, 0.22, z - side * 0.25), Vector3(sb - sa, 0.4, 0.4), Color(0.55, 0.56, 0.58))
					_box(st, Vector3((sa + sb) * 0.5, 0.78, z - side * 0.06), Vector3(sb - sa, 0.62, 0.06), seat_c.darkened(0.2))
					for ex: float in [sa, sb]:
						_box(st, Vector3(ex, 1.1, z - side * 0.5), Vector3(0.04, 2.2, 0.04), steel)
					var nseat := int((sb - sa) / 0.48)
					for q in nseat:
						var m := Marker3D.new()
						m.position = Vector3(sa + (q + 0.5) * (sb - sa) / nseat, 0.0, z - side * 0.34)
						m.rotation.y = 0.0 if side > 0.0 else PI
						train.add_child(m)
						seats.append(m)
			# doors: two sliding leaves per opening
			for d in doors:
				_box(em, Vector3(d, 2.06, z - side * 0.06), Vector3(0.9, 0.1, 0.02), Color(1.0, 0.55, 0.15))
				_box(em, Vector3(d + 1.25, 1.75, z - side * 0.05), Vector3(0.6, 0.35, 0.02), Color.WHITE)
				for leaf: float in [-1.0, 1.0]:
					var lm := MeshInstance3D.new()
					var bm := BoxMesh.new()
					bm.size = Vector3(0.7, 1.95, 0.06)
					lm.mesh = bm
					lm.material_override = U.mat(silver, 0.35, 0.5)
					var cxl: float = d + leaf * 0.35
					lm.position = Vector3(cxl, 0.98, z)
					train.add_child(lm)
					var win := MeshInstance3D.new()
					var wm := BoxMesh.new()
					wm.size = Vector3(0.5, 0.8, 0.07)
					win.mesh = wm
					win.material_override = _glass
					win.position = Vector3(0, 0.35, 0)
					lm.add_child(win)
					door_panels.append([lm, cxl, leaf])
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(1.4, 1.95, 0.1)
				cs.shape = bs
				cs.position = Vector3(d, 0.98, z)
				train.add_child(cs)
				door_shapes.append(cs)
				# pole in the middle of the doorway
				_box(st, Vector3(d, 1.1, -side * 0.0 + side * (hw - 0.75)), Vector3(0.04, 2.2, 0.04), steel)
		# overhead rails and hand straps
		for rz: float in [-0.72, 0.72]:
			_box(deco, Vector3(cx, 1.98, rz), Vector3(CAR_L - 1.0, 0.035, 0.035), steel)
			var nstrap := int((CAR_L - 1.0) / 0.55)
			for q in nstrap:
				var sx := x0 + 0.5 + (q + 0.5) * (CAR_L - 1.0) / nstrap
				_box(deco, Vector3(sx, 1.86, rz), Vector3(0.02, 0.22, 0.02), Color(0.9, 0.9, 0.9))
				_box(deco, Vector3(sx, 1.74, rz), Vector3(0.12, 0.03, 0.03), Color(0.95, 0.75, 0.15))
		for lz: float in [-0.5, 0.5]:
			_box(em, Vector3(cx, h - 0.06, lz), Vector3(CAR_L - 2.0, 0.03, 0.18), Color.WHITE)
		# ends: gangways between cars, a driving cab at each end of the train
		for e: float in [-1.0, 1.0]:
			var ex := cx + e * CAR_L * 0.5
			var outer := (c == 0 and e < 0.0) or (c == CARS - 1 and e > 0.0)
			if outer:
				_box(st, Vector3(ex, 0.42, 0), Vector3(0.1, 0.84, CAR_W), silver)
				_box(gl, Vector3(ex, 1.45, 0), Vector3(0.04, 1.2, CAR_W - 0.3), Color.WHITE)
				_box(st, Vector3(ex - e * 0.05, 2.2, 0), Vector3(0.1, 0.4, CAR_W), silver)
				_box(st, Vector3(ex - e * 1.8, 1.1, 0.9), Vector3(0.06, 2.2, 1.1), inner)
				_box(st, Vector3(ex - e * 1.8, 1.1, -0.9), Vector3(0.06, 2.2, 1.1), inner)
				_box(em, Vector3(ex + e * 0.06, 0.6, 1.0), Vector3(0.02, 0.18, 0.3), Color.WHITE)
				_box(em, Vector3(ex + e * 0.06, 0.6, -1.0), Vector3(0.02, 0.18, 0.3), Color.WHITE)
			else:
				_box(st, Vector3(ex, 1.15, 1.05), Vector3(0.1, 2.3, 0.8), inner)
				_box(st, Vector3(ex, 1.15, -1.05), Vector3(0.1, 2.3, 0.8), inner)
				_box(st, Vector3(ex, 2.15, 0), Vector3(0.1, 0.4, 1.3), inner)
	# floor between cars so you can walk through
	for c in range(CARS - 1):
		var gxp := (c - 1) * (CAR_L + CAR_GAP) + CAR_L * 0.5 + CAR_GAP * 0.5
		_box(st, Vector3(gxp, -0.1, 0), Vector3(CAR_GAP + 0.2, 0.2, 1.3), floor_c.darkened(0.2))
		_box(st, Vector3(gxp, 1.0, 0.68), Vector3(CAR_GAP + 0.2, 2.0, 0.06), Color(0.2, 0.2, 0.2))
		_box(st, Vector3(gxp, 1.0, -0.68), Vector3(CAR_GAP + 0.2, 2.0, 0.06), Color(0.2, 0.2, 0.2))
	_mesh(train, st, _solid, true)
	_mesh(train, deco, _solid, false)
	_mesh(train, gl, _glass, false)
	var emm := em.commit()
	var emi := MeshInstance3D.new()
	emi.mesh = emm
	emi.material_override = U.emissive(Color(1, 0.97, 0.92), 3.0)
	train.add_child(emi)
	_build_route_strips()
	for c in CARS:
		var l := OmniLight3D.new()
		l.position = Vector3((c - 1) * (CAR_L + CAR_GAP), 2.0, 0)
		l.light_color = Color(1.0, 0.97, 0.92)
		l.light_energy = 1.6
		l.omni_range = 13.0
		train.add_child(l)

var strip: RouteStrip

func _build_route_strips() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 200)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(vp)
	strip = RouteStrip.new()
	strip.size = Vector2(1600, 200)
	vp.add_child(strip)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = vp.get_texture()
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 0.325)
	var hw := CAR_W * 0.5
	for c in CARS:
		var cx := (c - 1) * (CAR_L + CAR_GAP)
		for off: float in [-3.65, 3.65]:
			for side: float in [-1.0, 1.0]:
				var m := MeshInstance3D.new()
				m.mesh = q
				m.material_override = mat
				m.position = Vector3(cx + off, 2.14, side * (hw - 0.07))
				m.rotation.y = PI if side > 0.0 else 0.0
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				train.add_child(m)

func _place_train() -> void:
	train.global_transform = Transform3D(Basis.IDENTITY, Vector3(s, FLOOR_Y, 0))

func _physics_process(dt: float) -> void:
	if detached:
		_apply_doors()
		return
	var target := station_x(at)
	match state:
		"dwell":
			timer -= dt
			doors_open = move_toward(doors_open, 1.0, dt / 1.8)
			if timer < 4.0 and timer + dt >= 4.0:
				if sound and _near_player():
					sound.play2d("door_chime", -4.0)
				_say("車門即將關閉，請勿強行上下車。")
			if timer < 3.0:
				doors_open = move_toward(doors_open, 0.0, dt / 1.2 + dt / 1.8)
			if timer <= 0.0 and doors_open <= 0.0:
				var nxt := at + dir
				if nxt < 0 or nxt >= STATIONS.size():
					dir = -dir
					nxt = at + dir
				at = nxt
				state = "run"
				_say("下一站，%s。Next station, %s." % [STATIONS[at][0], STATIONS[at][1]])
		"run":
			var rem := (target - s) * dir
			var brake := v * v / (2.0 * ACC)
			if rem <= brake + 0.05:
				var a := v * v / (2.0 * maxf(rem, 0.01))
				v = maxf(0.0, v - a * dt)
			else:
				v = minf(VMAX, v + ACC * dt)
			s += v * dir * dt
			if rem <= 0.02 or (v <= 0.01 and rem < 1.0):
				s = target
				v = 0.0
				state = "dwell"
				timer = 22.0
				_say("%s到了，下車請注意月台間隙。%s." % [STATIONS[at][0], STATIONS[at][1]])
				if at == 0 or at == STATIONS.size() - 1:
					_say("本站是終點站，請全部乘客下車。")
	_place_train()
	_apply_doors()
	_update_boards()
	if strip:
		strip.at = at
		strip.dir = dir
		strip.running = state == "run"

func _apply_doors() -> void:
	for p in door_panels:
		var lm: MeshInstance3D = p[0]
		var cx: float = p[1]
		var sg: float = p[2]
		lm.position.x = cx + sg * 0.68 * doors_open
	for cs in door_shapes:
		cs.disabled = doors_open > 0.6

func _process(dt: float) -> void:
	if player == null:
		return
	var inside := is_inside(player.global_position) and train.visible
	var want := clampf(v / vmax, 0.0, 1.0) * (1.0 if inside else 0.25)
	if not inside and player.global_position.distance_to(train.global_position) > 160.0:
		want = 0.0
	var lin := move_toward(db_to_linear(_run.volume_db), want, dt * 0.8)
	_run.volume_db = linear_to_db(maxf(lin, 0.00001))
	_run.pitch_scale = 0.7 + 0.5 * clampf(v / vmax, 0.0, 1.0)
	if detached:
		return
	# fare gate beep when walking through
	_gate_cool -= dt
	var pp := player.global_position
	for i in STATIONS.size():
		var gx := station_x(i) + 36.0 - 2.0 + 6.0 + 25.0 + 1.5
		if absf(pp.x - gx) < 0.6 and pp.z > 8.4 and pp.z < 10.8 and pp.y < 1.0 and _gate_cool <= 0.0:
			_gate_cool = 2.0
			sound.play2d("gate_beep", -6.0)

func _update_boards() -> void:
	for i in STATIONS.size():
		var st: Node = get_node_or_null("station_%d" % i)
		if st == null:
			continue
		var lbl: Label3D = st.get_meta("board")
		var dist := absf(station_x(i) - s)
		if state == "dwell" and at == i:
			lbl.text = "列車進站中　Train at platform"
		else:
			var eta := int(dist / VMAX / 60.0) + 1
			lbl.text = "下一班　%d 分鐘　Next train %d min" % [eta, eta]

func _near_player() -> bool:
	return player != null and player.global_position.distance_to(train.global_position) < 90.0

func _say(t: String) -> void:
	if _near_player():
		announce.emit(t)
		Voice.speak("捷運廣播", t, false)

func is_inside(p: Vector3) -> bool:
	var lp := train.global_transform.affine_inverse() * p
	return absf(lp.x) < (CAR_L * 1.5 + CAR_GAP) and absf(lp.z) < CAR_W * 0.5 and lp.y > -0.5 and lp.y < 2.5

func nearest_seat(p: Vector3, max_d := 1.4) -> Marker3D:
	var best: Marker3D = null
	var bd := max_d
	for m in seats:
		if m.has_meta("taken"):
			continue
		var d := m.global_position.distance_to(p)
		if d < bd:
			bd = d
			best = m
	return best
