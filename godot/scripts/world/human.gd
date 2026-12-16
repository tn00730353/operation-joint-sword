class_name Human
extends Node3D
## A person. Uses a scanned Rocketbox character (res://assets/people) with motion-captured
## walk, run, idle, sitting, phone and umbrella clips when those are in the build,
## and falls back to a simple jointed figure otherwise. Faces -Z, feet at the origin.

static var _caps := {}
static var _spheres := {}

var skin := Color(0.82, 0.64, 0.52)
var top := Color(0.2, 0.25, 0.35)
var bottom := Color(0.12, 0.12, 0.14)
var shoe := Color(0.06, 0.06, 0.06)
var hair := Color(0.04, 0.035, 0.03)
var body_scale := 1.0
var umbrella := false
var umbrella_color := Color(0.1, 0.1, 0.12)
var poncho := false
var speed := 0.0
var phase := 0.0
var crouch := 0.0
var sit := 0.0
## which scanned person to use (-1 = any), and "f" or "m" to pick from one group
var look_id := -1
var sex := ""
var phone := false
var real: Node3D
var _tree: AnimationTree
var _ref_speed := {}

var pelvis: Node3D
var spine: Node3D
var neck: Node3D
var hip_l: Node3D
var hip_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var sh_l: Node3D
var sh_r: Node3D
var el_l: Node3D
var el_r: Node3D

static func _cap(r: float, h: float) -> CapsuleMesh:
	var k := "%.3f_%.3f" % [r, h]
	if not _caps.has(k):
		var m := CapsuleMesh.new()
		m.radius = r
		m.height = maxf(h, r * 2.01)
		m.radial_segments = 10
		m.rings = 3
		_caps[k] = m
	return _caps[k]

static func _sph(r: float) -> SphereMesh:
	var k := "%.3f" % r
	if not _spheres.has(k):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 14
		m.rings = 8
		_spheres[k] = m
	return _spheres[k]

func _part(parent: Node3D, mesh: Mesh, c: Color, pos: Vector3, rough := 0.75) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = U.mat(c, rough)
	mi.position = pos
	parent.add_child(mi)
	return mi

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

func build() -> void:
	if People.available() and _build_real():
		return
	_build_blocky()

func _build_blocky() -> void:
	scale = Vector3.ONE * body_scale
	var leg := 0.44
	pelvis = _pivot(self, Vector3(0, leg * 2.0 + 0.06, 0))
	var hips := _part(pelvis, _cap(0.135, 0.3), bottom, Vector3(0, 0.0, 0))
	hips.rotation.z = PI / 2
	spine = _pivot(pelvis, Vector3(0, 0.06, 0))
	var chest := _part(spine, _cap(0.16, 0.5), top, Vector3(0, 0.25, 0))
	chest.scale = Vector3(1.05, 1.0, 0.72)
	if poncho:
		var p := _part(spine, _cap(0.24, 0.85), top, Vector3(0, 0.08, 0), 0.25)
		p.scale = Vector3(1.0, 1.0, 0.85)
	neck = _pivot(spine, Vector3(0, 0.52, 0))
	_part(neck, _cap(0.045, 0.12), skin, Vector3(0, 0.04, 0))
	var head := _part(neck, _sph(0.105), skin, Vector3(0, 0.17, -0.005))
	head.scale = Vector3(0.92, 1.08, 1.0)
	var hr := _part(neck, _sph(0.112), hair, Vector3(0, 0.2, 0.018), 0.6)
	hr.scale = Vector3(0.95, 0.85, 1.0)
	# shoulders and arms
	for side: int in [-1, 1]:
		var sh := _pivot(spine, Vector3(0.205 * side, 0.45, 0))
		_part(sh, _cap(0.05, 0.3), top, Vector3(0, -0.14, 0))
		var el := _pivot(sh, Vector3(0, -0.29, 0))
		_part(el, _cap(0.042, 0.27), skin if not poncho else top, Vector3(0, -0.13, 0))
		_part(el, _sph(0.045), skin, Vector3(0, -0.29, 0))
		if side < 0:
			sh_l = sh; el_l = el
		else:
			sh_r = sh; el_r = el
	# legs
	for side: int in [-1, 1]:
		var hp := _pivot(pelvis, Vector3(0.095 * side, -0.03, 0))
		_part(hp, _cap(0.07, leg), bottom, Vector3(0, -leg * 0.5, 0))
		var kn := _pivot(hp, Vector3(0, -leg, 0))
		_part(kn, _cap(0.055, leg), bottom, Vector3(0, -leg * 0.5, 0))
		var ft := _part(kn, BoxMesh.new(), shoe, Vector3(0, -leg - 0.02, -0.05), 0.5)
		(ft.mesh as BoxMesh).size = Vector3(0.1, 0.07, 0.26)
		if side < 0:
			hip_l = hp; knee_l = kn
		else:
			hip_r = hp; knee_r = kn
	if umbrella:
		var u := Node3D.new()
		el_r.add_child(u)
		u.position = Vector3(0, -0.28, 0)
		var pole := _part(u, _cap(0.012, 0.95), Color(0.15, 0.15, 0.15), Vector3(0, 0.4, 0), 0.4)
		pole.name = "pole"
		var canopy := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02
		cm.bottom_radius = 0.55
		cm.height = 0.28
		cm.radial_segments = 8
		cm.cap_bottom = false
		canopy.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = umbrella_color
		mat.roughness = 0.2
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		canopy.material_override = mat
		canopy.position = Vector3(0, 0.95, 0)
		u.add_child(canopy)

func animate(delta: float) -> void:
	if real:
		_animate_real(delta)
		return
	var s := clampf(speed / 1.4, 0.0, 1.0)
	var run := clampf((speed - 2.2) / 2.5, 0.0, 1.0)
	phase += delta * (speed * 1.85 + 0.0001) / body_scale
	var sw := sin(phase)
	var amp := lerpf(0.45, 0.95, run) * s
	hip_l.rotation.x = sw * amp
	hip_r.rotation.x = -sw * amp
	knee_l.rotation.x = -maxf(0.0, -sin(phase)) * (0.6 + run * 0.7) * s - crouch * 1.2
	knee_r.rotation.x = -maxf(0.0, sin(phase)) * (0.6 + run * 0.7) * s - crouch * 1.2
	if crouch > 0.0:
		hip_l.rotation.x += crouch * 0.9
		hip_r.rotation.x += crouch * 0.9
	pelvis.position.y = 0.94 - crouch * 0.32 + absf(cos(phase)) * 0.03 * s
	spine.rotation.x = -0.05 - run * 0.25 - crouch * 0.2
	spine.rotation.y = sw * 0.08 * s
	var arm := amp * 0.8
	sh_l.rotation.x = -sw * arm
	el_l.rotation.x = -0.25 - run * 1.0
	if umbrella:
		sh_r.rotation.x = -0.55
		sh_r.rotation.z = 0.25
		el_r.rotation.x = -1.35
	else:
		sh_r.rotation.x = sw * arm
		el_r.rotation.x = -0.25 - run * 1.0
	if sit > 0.0:
		var k := sit
		hip_l.rotation.x = lerpf(hip_l.rotation.x, 1.5, k)
		hip_r.rotation.x = lerpf(hip_r.rotation.x, 1.45, k)
		knee_l.rotation.x = lerpf(knee_l.rotation.x, -1.5, k)
		knee_r.rotation.x = lerpf(knee_r.rotation.x, -1.4, k)
		pelvis.position.y = lerpf(pelvis.position.y, 0.5, k)
		spine.rotation.x = lerpf(spine.rotation.x, 0.06, k)
		spine.rotation.y = lerpf(spine.rotation.y, 0.0, k)
		sh_l.rotation.x = lerpf(sh_l.rotation.x, -0.35, k)
		el_l.rotation.x = lerpf(el_l.rotation.x, -1.0, k)
		if not umbrella:
			sh_r.rotation.x = lerpf(sh_r.rotation.x, -0.35, k)
			el_r.rotation.x = lerpf(el_r.rotation.x, -1.0, k)

# ---------------------------------------------------------------- scanned people

func _build_real() -> bool:
	var pick := People.pick(look_id, sex)
	if pick == "":
		return false
	var scn: PackedScene = People.scene(pick)
	if scn == null:
		return false
	real = scn.instantiate()
	add_child(real)
	var meta: Dictionary = People.meta(pick)
	# the scan is life size; body_scale only nudges it
	var s := clampf(body_scale, 0.95, 1.05)
	real.scale = Vector3.ONE * s
	real.rotation.y = People.facing_fix(real)
	People.prepare_materials(real)
	var ap: AnimationPlayer = real.find_child("AnimationPlayer", true, false)
	if ap == null:
		return true
	People.prepare_clips(ap)
	var clips: Dictionary = meta.get("clips", {})
	for k in ["walk", "walk_fast", "run"]:
		_ref_speed[k] = float((clips.get(k, {}) as Dictionary).get("speed", 1.2)) * s
	_tree = AnimationTree.new()
	real.add_child(_tree)
	_tree.root_node = _tree.get_path_to(real)
	_tree.anim_player = _tree.get_path_to(ap)
	_tree.tree_root = People.blend_tree(ap, _ref_speed, phone, umbrella)
	_tree.active = true
	if umbrella:
		_tree.set("parameters/umb/blend_amount", 1.0)
		_add_umbrella()
	return true

func _add_umbrella() -> void:
	var sk: Skeleton3D = real.find_child("Skeleton3D", true, false)
	if sk == null or sk.find_bone("Bip01 R Hand") < 0:
		return
	var at := BoneAttachment3D.new()
	at.bone_name = "Bip01 R Hand"
	sk.add_child(at)
	var u := Node3D.new()
	at.add_child(u)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.008
	pm.bottom_radius = 0.008
	pm.height = 0.92
	pm.radial_segments = 6
	pole.mesh = pm
	pole.material_override = U.mat(Color(0.12, 0.12, 0.12), 0.35, 0.6)
	pole.position = Vector3(0, 0.40, 0)
	u.add_child(pole)
	# eight flat panels rising to the tip, the usual folding street umbrella
	var canopy := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.48
	cm.height = 0.2
	cm.radial_segments = 8
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	canopy.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = umbrella_color
	mat.roughness = 0.3
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	canopy.material_override = mat
	canopy.position = Vector3(0, 0.80, 0)
	u.add_child(canopy)
	set_meta("umbrella_node", u)

func _animate_real(_delta: float) -> void:
	if _tree == null:
		return
	_tree.set("parameters/loco/blend_position", speed)
	# play the clip a little faster or slower so the feet keep up with the body
	var ts := 1.0
	var w: float = _ref_speed.get("walk", 1.2)
	var r: float = _ref_speed.get("run", 3.2)
	if speed > 0.05:
		if speed < w:
			ts = clampf(speed / w, 0.6, 1.0)
		elif speed > r:
			ts = clampf(speed / r, 1.0, 1.5)
	_tree.set("parameters/speed/scale", ts)
	_tree.set("parameters/sit/blend_amount", sit)
	_tree.set("parameters/crouch/blend_amount", crouch * (1.0 - sit))
	if has_meta("umbrella_node"):
		var u: Node3D = get_meta("umbrella_node")
		u.global_basis = Basis(Vector3.UP, global_rotation.y)
