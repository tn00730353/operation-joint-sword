class_name VFX
extends Node3D
## Explosions, smoke, fire glow, rocket trails and interceptor launches.

signal impact(pos: Vector3, power: float)

var sound: Sound
var player: Player
var _fire_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _quad: QuadMesh
var _smoke_quad: QuadMesh

func _ready() -> void:
	_fire_mat = U.glow_material(Color(1.0, 0.55, 0.2, 1.0), 3.5, false, true)
	_spark_mat = U.glow_material(Color(1.0, 0.75, 0.35, 1.0), 4.0, false, true)
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.albedo_texture = U.glow_texture()
	_smoke_mat.albedo_color = Color(0.09, 0.085, 0.08, 0.55)
	_smoke_mat.vertex_color_use_as_albedo = true
	_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_smoke_mat.billboard_keep_scale = true
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_quad = QuadMesh.new()
	_quad.size = Vector2(1, 1)
	_smoke_quad = QuadMesh.new()
	_smoke_quad.size = Vector2(1, 1)

func _particles(pos: Vector3, amount: int, life: float, mat: Material, vmin: float, vmax: float, spread: float, grav: Vector3, smin: float, smax: float, scale_curve: bool, fade: bool, explos := 1.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = spread
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.gravity = grav
	pm.scale_min = smin
	pm.scale_max = smax
	pm.damping_min = 0.5
	pm.damping_max = 2.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.0
	if scale_curve:
		var c := Curve.new()
		c.add_point(Vector2(0, 0.3))
		c.add_point(Vector2(0.3, 0.85))
		c.add_point(Vector2(1, 1.3))
		var ct := CurveTexture.new()
		ct.curve = c
		pm.scale_curve = ct
	if fade:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
	p.process_material = pm
	var q := _smoke_quad if mat == _smoke_mat else _quad
	p.draw_pass_1 = q
	p.material_override = mat
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = explos
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 300, 400))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(life + 1.0, false).timeout.connect(p.queue_free)
	return p

func explode(pos: Vector3, power := 1.0) -> void:
	var s := power
	_particles(pos + Vector3(0, 1, 0), int(40 * s), 0.9, _fire_mat, 6.0 * s, 18.0 * s, 70.0, Vector3(0, 2, 0), 5.0 * s, 11.0 * s, true, true)
	_particles(pos, int(120 * s), 1.8, _spark_mat, 15.0, 55.0 * s, 80.0, Vector3(0, -14, 0), 0.25, 0.6, false, true)
	var smoke := _particles(pos + Vector3(0, 2, 0), int(60 * s), 9.0, _smoke_mat, 2.0, 7.0 * s, 40.0, Vector3(0.6, 1.2, 0.2), 9.0 * s, 20.0 * s, true, true, 0.7)
	smoke.lifetime = 9.0
	# lingering ground fire
	_particles(pos + Vector3(0, 0.5, 0), int(30 * s), 6.0, _fire_mat, 0.5, 2.5, 25.0, Vector3(0, 3, 0), 2.0 * s, 4.0 * s, true, true, 0.0)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.25)
	l.light_energy = 28.0 * s
	l.omni_range = 90.0 * s
	l.shadow_enabled = false
	add_child(l)
	l.global_position = pos + Vector3(0, 6, 0)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 4.0 * s, 0.35)
	tw.tween_property(l, "light_energy", 0.0, 5.5)
	tw.tween_callback(l.queue_free)
	if sound:
		var near := pos.distance_to(sound.listener_pos) < 450.0
		sound.play3d("explosion_near" if near else "explosion_far", pos, 6.0 * s, 60.0 * s, randf_range(0.85, 1.1))
	if player:
		var d := player.global_position.distance_to(pos)
		var delay := d / 343.0
		var amt := clampf(1.4 * s - d / 500.0, 0.0, 1.5)
		if amt > 0.02:
			var hit := func() -> void:
				player.shake(amt)
				Settings.vibrate(int(60 + amt * 140))
			get_tree().create_timer(delay, false).timeout.connect(hit)
	impact.emit(pos, power)

## A glowing projectile that flies from a to b along an arc, leaving a smoke trail, then calls back.
func fly(a: Vector3, b: Vector3, dur: float, arc: float, col: Color, on_hit: Callable, trail := true) -> void:
	var head := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.5, 3.5)
	head.mesh = q
	head.material_override = U.glow_material(col, 4.0)
	add_child(head)
	head.global_position = a
	var tr: GPUParticles3D = null
	if trail:
		tr = GPUParticles3D.new()
		var pm := ParticleProcessMaterial.new()
		pm.initial_velocity_min = 0.2
		pm.initial_velocity_max = 0.8
		pm.spread = 180.0
		pm.gravity = Vector3(0, 0.4, 0)
		pm.scale_min = 1.5
		pm.scale_max = 3.0
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.7))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		var c := Curve.new()
		c.add_point(Vector2(0, 0.4))
		c.add_point(Vector2(1, 2.5))
		var ct := CurveTexture.new()
		ct.curve = c
		pm.scale_curve = ct
		tr.process_material = pm
		tr.draw_pass_1 = _smoke_quad
		var sm := _smoke_mat.duplicate() as StandardMaterial3D
		sm.albedo_color = Color(0.5, 0.5, 0.52, 0.35)
		tr.material_override = sm
		tr.amount = 400
		tr.lifetime = 4.0
		tr.local_coords = false
		tr.visibility_aabb = AABB(Vector3(-3000, -500, -3000), Vector3(6000, 3000, 6000))
		add_child(tr)
		tr.global_position = a
		tr.emitting = true
	var move := func(t: float) -> void:
		var p := a.lerp(b, t) + Vector3(0, sin(t * PI) * arc, 0)
		head.global_position = p
		if tr:
			tr.global_position = p
	var done := func() -> void:
		head.queue_free()
		if tr:
			tr.emitting = false
			get_tree().create_timer(4.5, false).timeout.connect(tr.queue_free)
		on_hit.call()
	var tw := create_tween()
	tw.tween_method(move, 0.0, 1.0, dur)
	tw.tween_callback(done)

## Bright flashes over the horizon with a late rumble: fighting somewhere else in the city.
func far_flash(pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.3)
	l.light_energy = 60.0
	l.omni_range = 400.0
	add_child(l)
	l.global_position = pos + Vector3(0, 80, 0)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 1.4)
	tw.tween_callback(l.queue_free)
	if sound:
		sound.play3d("artillery_far", pos, 4.0, 200.0)
