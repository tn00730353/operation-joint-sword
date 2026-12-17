class_name Weather
extends Node3D
## Night sky, fog, moonlight, rain, lightning, sea and ground. Also the pool of real street lights.

signal lightning(dist: float)

var target: Node3D
var city: City
var env: Environment
var world_env: WorldEnvironment
var moon: DirectionalLight3D
var rain: GPUParticles3D
var splash: GPUParticles3D
var ground: MeshInstance3D
var real := false
var floor_body: StaticBody3D
var sea: MeshInstance3D
var far_sea: MeshInstance3D
var lights: Array[OmniLight3D] = []
var arc_lights: Array[SpotLight3D] = []
var rain_amount := 1.0
var _flash := 0.0
var _next_strike := 6.0
var _light_t := 0.0
var war_glow := 0.0
var fire_lights: Array[OmniLight3D] = []
var sky_mat: ProceduralSkyMaterial
var auto_day := 1.0   # what the game wants when the time setting follows the war
var day := 1.0        # 0 night .. 0.5 dusk .. 1 overcast day
var fog_scale := 1.0  # the war view looks kilometres out to sea, so it thins the fog
var _last_cp := Vector3.ZERO
var under := 0.0      # 1 while the camera is down in a station: no sky light, no street haze
var _shelter_t := 0.0
var sheltered := false

func _ready() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.012, 0.016, 0.026)
	sm.sky_horizon_color = Color(0.09, 0.085, 0.09)
	sm.ground_bottom_color = Color(0.01, 0.01, 0.012)
	sm.ground_horizon_color = Color(0.08, 0.075, 0.08)
	sm.sky_curve = 0.12
	sm.sun_angle_max = 1.0
	sm.sky_energy_multiplier = 1.0
	sky.sky_material = sm
	sky_mat = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.11, 0.115, 0.13)
	env.fog_density = 0.0038
	env.fog_sky_affect = 0.85
	env.fog_height = 30.0
	env.fog_height_density = 0.02
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.1
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.82
	world_env.environment = env
	add_child(world_env)

	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.8)
	moon.light_energy = 0.12
	moon.rotation_degrees = Vector3(-38, -35, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 120.0
	add_child(moon)

	# ground: one large plane that follows the player; the shader works in world space
	ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	ground.mesh = pm
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/ground.gdshader")
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	nt.noise = fn
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	gm.set_shader_parameter("noise_tex", nt)
	gm.set_shader_parameter("coast_x", City.COAST_X)
	ground.material_override = gm
	add_child(ground)
	floor_body = StaticBody3D.new()
	var fc := CollisionShape3D.new()
	fc.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(fc)
	add_child(floor_body)

	sea = MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(3000, 3000)
	sp.subdivide_width = 160
	sp.subdivide_depth = 160
	sea.mesh = sp
	var om := ShaderMaterial.new()
	om.shader = load("res://shaders/ocean.gdshader")
	sea.material_override = om
	sea.position = Vector3(City.COAST_X - 1500.0, -1.4, 0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	# open water out to the horizon for the war view
	far_sea = MeshInstance3D.new()
	var fp := PlaneMesh.new()
	fp.size = Vector2(24000, 24000)
	fp.subdivide_width = 48
	fp.subdivide_depth = 48
	far_sea.mesh = fp
	far_sea.material_override = om
	far_sea.position = Vector3(City.COAST_X - 12000.0 + 10.0, -2.4, 0)
	far_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far_sea)

	rain = GPUParticles3D.new()
	var rp := ParticleProcessMaterial.new()
	rp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rp.emission_box_extents = Vector3(28, 1, 28)
	rp.direction = Vector3(0.12, -1, 0.05)
	rp.spread = 3.0
	rp.initial_velocity_min = 22.0
	rp.initial_velocity_max = 28.0
	rp.gravity = Vector3(0, -9.8, 0)
	rp.scale_min = 0.7
	rp.scale_max = 1.3
	rain.process_material = rp
	var rq := QuadMesh.new()
	rq.size = Vector2(0.018, 0.75)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.albedo_color = Color(0.55, 0.6, 0.68, 0.35)
	rmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	rmat.billboard_keep_scale = true
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rq.material = rmat
	rain.draw_pass_1 = rq
	rain.amount = 9000
	rain.lifetime = 1.3
	rain.preprocess = 1.3
	rain.local_coords = false
	rain.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 60, 80))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)

	splash = GPUParticles3D.new()
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spm.emission_box_extents = Vector3(18, 0.02, 18)
	spm.direction = Vector3(0, 1, 0)
	spm.spread = 50.0
	spm.initial_velocity_min = 0.6
	spm.initial_velocity_max = 1.5
	spm.gravity = Vector3(0, -9.8, 0)
	spm.scale_min = 0.5
	spm.scale_max = 1.0
	splash.process_material = spm
	var sq := QuadMesh.new()
	sq.size = Vector2(0.06, 0.06)
	sq.material = U.glow_material(Color(0.7, 0.75, 0.8, 0.5), 0.8)
	splash.draw_pass_1 = sq
	splash.amount = 1800
	splash.lifetime = 0.25
	splash.local_coords = false
	splash.visibility_aabb = AABB(Vector3(-25, -2, -25), Vector3(50, 6, 50))
	add_child(splash)

	for i in range(16):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.93, 0.84)   # Kaohsiung's street lamps are white LED now
		l.light_energy = 2.2
		l.omni_range = 24.0
		l.omni_attenuation = 1.4
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		lights.append(l)
	# down lights under the arcades, a separate light kind so they never take a street lamp's place
	for i in range(8):
		var sl := SpotLight3D.new()
		sl.light_color = Color(0.9, 0.95, 1.0)
		sl.light_energy = 1.6
		sl.spot_range = 6.5
		sl.spot_angle = 68.0
		sl.spot_attenuation = 1.2
		sl.shadow_enabled = false
		sl.rotation_degrees = Vector3(-90, 0, 0)
		sl.visible = false
		add_child(sl)
		arc_lights.append(sl)
	Settings.changed.connect(_on_setting)
	_on_setting("*")

func _on_setting(key: String) -> void:
	if key == "*" or key == "shadows" or key == "shadow_distance":
		moon.shadow_enabled = bool(Settings.get_v("shadows"))
		moon.directional_shadow_max_distance = float(Settings.get_v("shadow_distance"))
	if key == "*" or key == "glow":
		env.glow_enabled = bool(Settings.get_v("glow"))
	if key == "*" or key == "fog":
		env.fog_density = 0.0038 * float(Settings.get_v("fog"))
		env.fog_enabled = float(Settings.get_v("fog")) > 0.01
	if key == "*" or key == "rain_density":
		set_rain(rain_amount)

func set_rain(a: float) -> void:
	rain_amount = a
	var d := clampf(a * float(Settings.get_v("rain_density")), 0.0, 2.0)
	rain.amount_ratio = clampf(d / 2.0, 0.0, 1.0)
	splash.amount_ratio = rain.amount_ratio
	rain.emitting = d > 0.01
	splash.emitting = d > 0.01

func set_real(on: bool) -> void:
	real = on
	if floor_body:
		floor_body.position.y = -40.0 if on else 0.0
	ground.visible = not on


func _process(dt: float) -> void:
	if target == null:
		return
	var p := target.global_position
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam else p
	rain.global_position = cp + Vector3(0, 18, 0)
	splash.global_position = Vector3(cp.x, 0.05, cp.z)
	if real:
		ground.visible = false
		# the swell crests up to 2.1 m above the sea plane, so it sits that far under the quays and
		# streets: never a wave poking up through the road
		sea.global_position = Vector3(snappedf(cp.x, 50.0), -2.3, snappedf(cp.z, 50.0))
		far_sea.global_position = Vector3(snappedf(cp.x, 400.0), -2.6, snappedf(cp.z, 400.0))
		if TWWorld.active():
			TWWorld.inst.set_wetness(clampf(rain_amount, 0.0, 1.0))
			TWWorld.inst.set_daylight(day)
	else:
		ground.global_position = Vector3(snappedf(p.x, City.BLOCK), 0, snappedf(p.z, City.BLOCK))
		sea.global_position.z = snappedf(p.z, 200.0)
		far_sea.global_position.z = snappedf(p.z, 200.0)
	# lightning
	_next_strike -= dt
	if _next_strike <= 0.0:
		_next_strike = randf_range(9.0, 26.0) / maxf(0.3, rain_amount)
		strike()
	_flash = maxf(0.0, _flash - dt * 3.2)
	var flick := _flash * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.06))
	var tod := int(Settings.get_v("time_of_day"))
	var want: float = auto_day if tod == 0 else [1.0, 1.0, 0.5, 0.0][tod]
	day = move_toward(day, want, dt * 0.12)
	var bright := float(Settings.get_v("brightness"))
	var under_to := 1.0 if real and cp.y < -2.5 else 0.0
	# a jump of the camera (a teleport, a cut) takes the light with it at once
	under = under_to if cp.distance_to(_last_cp) > 6.0 else move_toward(under, under_to, dt * 3.0)
	_last_cp = cp
	# the sea plane follows the camera a little below street level, so down in a station it would
	# cut through the ceiling: hide it, and the rain, while underground
	var down := real and cp.y < -2.5
	sea.visible = not down
	far_sea.visible = not down
	# no rain and no splashes under a roof, an arcade or the station canopy
	_shelter_t -= dt
	if _shelter_t <= 0.0 and is_inside_tree():
		_shelter_t = 0.25
		var q := PhysicsRayQueryParameters3D.create(cp + Vector3(0, 0.3, 0), cp + Vector3(0, 60, 0), 1)
		sheltered = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	rain.visible = not down and not sheltered
	splash.visible = not down and not sheltered
	var d := day
	var dusk := 1.0 - absf(d - 0.5) * 2.0
	var top := Color(0.03, 0.035, 0.05).lerp(Color(0.3, 0.35, 0.42), d)
	var hor := Color(0.12, 0.11, 0.12).lerp(Color(0.5, 0.53, 0.56), d).lerp(Color(0.72, 0.42, 0.28), dusk * 0.55)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor * 0.9
	sky_mat.ground_bottom_color = top * 0.5
	env.ambient_light_energy = (0.7 + d * 0.3 + flick * 3.5 + war_glow * 0.4) * bright * lerpf(1.0, 0.3, under)
	moon.light_energy = (0.2 + d * 0.55 + flick * 2.6) * bright * (1.0 - under)
	# moonlight casts its shadows straight through the street into a station: switch it off below
	moon.visible = under < 0.98
	moon.light_color = Color(0.55, 0.62, 0.8).lerp(Color(0.9, 0.9, 0.9), d).lerp(Color(1.0, 0.7, 0.5), dusk * 0.5)
	moon.rotation_degrees.x = lerpf(-38.0, -52.0, d) if dusk < 0.6 else -14.0
	env.tonemap_exposure = lerpf(lerpf(1.15, 0.92, d), 1.05, under) * bright
	var fogc := Color(0.14, 0.145, 0.165).lerp(Color(0.36, 0.39, 0.42), d).lerp(Color(0.6, 0.42, 0.32), dusk * 0.4)
	env.fog_light_color = fogc.lerp(Color(0.5, 0.55, 0.7), flick * 0.6).lerp(Color(0.45, 0.22, 0.1), war_glow * 0.4)
	env.fog_density = 0.0026 * float(Settings.get_v("fog")) * lerpf(1.0, 0.35, d) * fog_scale * lerpf(1.0, 0.12, under)
	env.fog_height_density = lerpf(0.02, 0.0, under)
	if under > 0.5:
		env.fog_light_color = Color(0.09, 0.085, 0.08)
	# pool of real lights placed on the street lamps nearest the camera
	_light_t -= dt
	if _light_t <= 0.0 and (city or TWWorld.active()):
		_light_t = 0.35
		var n := clampi(int(Settings.get_v("lamp_lights")), 0, lights.size())
		var near := TWWorld.inst.lamps_near(cp, n) if real and TWWorld.active() else city.lamps_near(cp, n)
		for i in lights.size():
			if i < near.size():
				lights[i].global_position = near[i]
				lights[i].visible = true
			else:
				lights[i].visible = false
		var na := mini(arc_lights.size(), n / 2) if day < 0.75 else 0
		var an := TWWorld.inst.arc_lights_near(cp, na) if real and TWWorld.active() and na > 0 else PackedVector3Array()
		for i in arc_lights.size():
			if i < an.size():
				arc_lights[i].global_position = an[i]
				arc_lights[i].light_energy = lerpf(1.6, 0.4, clampf(day / 0.75, 0.0, 1.0))
				arc_lights[i].visible = true
			else:
				arc_lights[i].visible = false

func strike() -> void:
	_flash = 1.0
	lightning.emit(randf_range(400.0, 3200.0))
