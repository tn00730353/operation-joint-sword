class_name People
extends RefCounted
## The scanned people (Microsoft Rocketbox, MIT) built by ci/people_build.sh into
## res://assets/people: one GLB per person with walk, walk_fast, run, idle, look, sit,
## phone, umbrella and crouch clips, plus index.json with heights and clip speeds.

const DIR := "res://assets/people/"

static var _ready := false
static var _index := {}
static var _names: Array[String] = []
static var _scenes := {}
static var _trees := {}
static var _mats_done := {}
static var _libs_done := {}
const SKIP := ["Sports_Male_01"]

static func _init_once() -> void:
	_ready = true
	if not FileAccess.file_exists(DIR + "index.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	if not d is Dictionary:
		return
	for k: String in d:
		# the swimmer from the sports set walks the streets in trunks: not on a rainy Kaohsiung night
		if k in SKIP:
			continue
		if ResourceLoader.exists(DIR + k + ".glb"):
			_index[k] = d[k]
			_names.append(k)
	_names.sort()

static func available() -> bool:
	if not _ready:
		_init_once()
	return not _names.is_empty()

static func names() -> Array[String]:
	available()
	return _names

## A person's name: look_id picks one by number, sex ("f"/"m") narrows the choice.
static func pick(look_id: int, sex: String) -> String:
	if not available():
		return ""
	var pool: Array[String] = []
	for n in _names:
		if sex == "" or String((_index[n] as Dictionary).get("sex", "")) == sex:
			pool.append(n)
	if pool.is_empty():
		pool = _names
	if look_id >= 0:
		return pool[look_id % pool.size()]
	return pool[randi() % pool.size()]

static func meta(n: String) -> Dictionary:
	return _index.get(n, {})

static func scene(n: String) -> PackedScene:
	if not _scenes.has(n):
		_scenes[n] = load(DIR + n + ".glb") as PackedScene
	return _scenes[n]

## Turn that makes the scan face -Z, worked out from where its left and right hips are.
static func facing_fix(model: Node3D) -> float:
	var sk: Skeleton3D = model.find_child("Skeleton3D", true, false)
	if sk == null:
		return 0.0
	var l := sk.find_bone("Bip01 L Thigh")
	var r := sk.find_bone("Bip01 R Thigh")
	if l < 0 or r < 0:
		return 0.0
	var xf := Transform3D.IDENTITY
	var n: Node = sk
	while n != null and n != model:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var right := xf * sk.get_bone_global_rest(r).origin - xf * sk.get_bone_global_rest(l).origin
	right.y = 0.0
	# Biped's L/R come through mirrored, so forward is right × up here
	var f := right.normalized().cross(Vector3.UP)
	return PI - atan2(f.x, f.z)

static func prepare_materials(model: Node) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 0.6
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null or _mats_done.has(m.get_instance_id()):
				continue
			_mats_done[m.get_instance_id()] = true
			var nm := m.resource_name
			# the converter left the metal slider at full, which turned skin to bronze and cloth to
			# dark polished steel: these are all dielectrics
			m.metallic = 0.0
			m.metallic_specular = 0.35
			m.metallic_texture = null
			if nm.contains("opacity"):
				# hair, lashes: cut-out with dithered edges, both sides
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
				m.alpha_hash_scale = 1.0
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.roughness = 0.55
				m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			elif nm.contains("head"):
				# skin: soft sheen, a little light wrapping round the edges like real skin
				m.roughness = 0.62
				m.rim_enabled = true
				m.rim = 0.18
				m.rim_tint = 0.75
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			else:
				m.roughness = 0.86
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

static func prepare_clips(ap: AnimationPlayer) -> void:
	for lib_name in ap.get_animation_library_list():
		var lib := ap.get_animation_library(lib_name)
		if _libs_done.has(lib.get_instance_id()):
			continue
		_libs_done[lib.get_instance_id()] = true
		for a_name in lib.get_animation_list():
			lib.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR

static func _anim(name: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = name
	return a

## Blend tree: idle → walk → fast walk → run by speed, then the umbrella arm, crouch and sitting on top.
static func blend_tree(ap: AnimationPlayer, ref: Dictionary, phone: bool, umbrella: bool) -> AnimationNodeBlendTree:
	var root := ap.get_node(ap.root_node)
	var key := "%s|%s|%s|%.2f" % [String(root.scene_file_path), phone, umbrella, float(ref.get("walk", 1.2))]
	if _trees.has(key):
		return _trees[key]
	var has := func(n: String) -> bool: return ap.has_animation(n)
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 7.0
	var idle_clip := "phone" if phone and has.call("phone") else "idle"
	loco.add_blend_point(_anim(idle_clip), 0.0)
	var w: float = ref.get("walk", 1.2)
	var wf: float = maxf(float(ref.get("walk_fast", 1.8)), w + 0.2)
	var r: float = maxf(float(ref.get("run", 3.3)), wf + 0.5)
	loco.add_blend_point(_anim("walk"), w)
	if has.call("walk_fast"):
		loco.add_blend_point(_anim("walk_fast"), wf)
	if has.call("run"):
		loco.add_blend_point(_anim("run"), r)
	bt.add_node("loco", loco, Vector2(0, 0))
	var ts := AnimationNodeTimeScale.new()
	bt.add_node("speed", ts, Vector2(200, 0))
	bt.connect_node("speed", 0, "loco")
	var last := "speed"
	if umbrella and has.call("umbrella"):
		var b := AnimationNodeBlend2.new()
		b.filter_enabled = true
		var sk: Skeleton3D = root.find_child("Skeleton3D", true, false)
		if sk:
			var base := String(root.get_path_to(sk))
			for i in sk.get_bone_count():
				var bn := sk.get_bone_name(i)
				if bn.begins_with("Bip01 R ") and not (bn.contains("Thigh") or bn.contains("Calf") or bn.contains("Foot") or bn.contains("Toe")):
					b.set_filter_path(NodePath(base + ":" + bn), true)
		bt.add_node("umb_clip", _anim("umbrella"), Vector2(200, 150))
		bt.add_node("umb", b, Vector2(400, 0))
		bt.connect_node("umb", 0, last)
		bt.connect_node("umb", 1, "umb_clip")
		last = "umb"
	for step in [["crouch", "crouch"], ["sit", "sit"]]:
		var clip: String = step[1]
		if not has.call(clip):
			continue
		var b2 := AnimationNodeBlend2.new()
		bt.add_node(step[0] + "_clip", _anim(clip), Vector2(400, 150))
		bt.add_node(step[0], b2, Vector2(600, 0))
		bt.connect_node(step[0], 0, last)
		bt.connect_node(step[0], 1, step[0] + "_clip")
		last = step[0]
	bt.connect_node("output", 0, last)
	_trees[key] = bt
	return bt
