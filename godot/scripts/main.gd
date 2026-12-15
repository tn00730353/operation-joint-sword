extends Node3D
## Builds the world and wires the pieces together.

var sound: Sound
var player: Player
var city: City
var weather: Weather
var traffic: Traffic
var crowd: Crowd
var interiors: Interiors
var metro: Metro
var vfx: VFX
var war: War
var hud: HUD
var _act_t := 0.0

func _ready() -> void:
	Settings.apply_all()
	sound = Sound.new()
	add_child(sound)
	player = Player.new()
	# start on the sidewalk by the stairs up to Shihjia station
	player.position = Vector3(Metro.station_x(2) + 70.0, 0.2, 10.6)
	player.yaw = PI * 0.5
	add_child(player)
	city = City.new()
	city.target = player
	add_child(city)
	weather = Weather.new()
	weather.target = player
	weather.city = city
	add_child(weather)
	traffic = Traffic.new()
	traffic.target = player
	add_child(traffic)
	crowd = Crowd.new()
	crowd.target = player
	add_child(crowd)
	interiors = Interiors.new()
	interiors.city = city
	interiors.target = player
	add_child(interiors)
	metro = Metro.new()
	metro.player = player
	metro.sound = sound
	add_child(metro)
	vfx = VFX.new()
	vfx.sound = sound
	vfx.player = player
	add_child(vfx)
	hud = HUD.new()
	hud.player = player
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	hud.minimap.player = player
	war = War.new()
	war.hud = hud
	war.vfx = vfx
	war.sound = sound
	war.player = player
	war.weather = weather
	add_child(war)
	_counts()
	Settings.changed.connect(func(k: String) -> void:
		if k == "*" or k == "traffic" or k == "crowd" or k == "preset":
			_counts())
	hud.mode_toggled.connect(_toggle_mode)
	hud.settings_opened.connect(func() -> void: get_tree().paused = true)
	hud.enemy_picked.connect(func(i: int) -> void: war.pick(i))
	hud.strategy_chosen.connect(func(i: int) -> void: war.choose(i))
	hud.act_pressed.connect(_act)
	war.state_changed.connect(_on_war)
	weather.lightning.connect(_thunder)
	metro.announce.connect(func(t: String) -> void: hud.subtitle(t, 5.0))
	player.footstep.connect(func() -> void:
		sound.play2d("step_wet_%d" % (randi() % 4 + 1), -14.0 + randf() * 3.0, "SFX", randf_range(0.92, 1.08)))
	if "--autotest" in OS.get_cmdline_user_args():
		var t := preload("res://scripts/autotest.gd").new()
		t.main = self
		t.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(t)

func _counts() -> void:
	traffic.set_count(int(70.0 * float(Settings.get_v("traffic"))))
	crowd.count = int(28.0 * float(Settings.get_v("crowd")))

func _toggle_mode() -> void:
	war.set_active(not war.active)

func _on_war(on: bool) -> void:
	traffic.panic = on
	crowd.panic = on
	hud.btn_mode.text = "戰時" if on else "平時"
	hud.btn_mode.active = on

func _thunder(dist: float) -> void:
	var delay := dist / 343.0
	var vol := -2.0 - dist / 260.0
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		sound.play2d("thunder_%d" % (randi() % 3 + 1), vol, "SFX", randf_range(0.9, 1.05)))

func _act() -> void:
	if player.seat:
		player.stand_up()
	else:
		var m := metro.nearest_seat(player.global_position)
		if m:
			player.sit_on(m)
	_act_t = 0.0

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		sound.listener_pos = cam.global_position
	var p := player.global_position
	var in_train := metro.is_inside(p)
	var indoors := in_train or interiors.node != null and _inside_building(p)
	var rain := float(Settings.get_v("rain_density")) * weather.rain_amount
	var shelter := 0.25 if indoors else 1.0
	var cam_in := cam != null and (metro.is_inside(cam.global_position) or _inside_building(cam.global_position))
	weather.rain.visible = not cam_in
	weather.splash.visible = not cam_in
	sound.bed("rain_light_loop", clampf(rain, 0.0, 1.0) * 0.7 * shelter, dt)
	sound.bed("rain_heavy_loop", clampf(rain - 0.6, 0.0, 1.0) * 0.8 * shelter, dt)
	sound.bed("wind_loop", (0.35 + (0.3 if p.y > 6.0 else 0.0)) * shelter, dt)
	var sea := clampf(1.0 - (p.x - City.COAST_X) / 400.0, 0.0, 1.0)
	sound.bed("sea_loop", sea * 0.8 * shelter, dt)
	sound.bed("city_loop", (0.25 if war.active else 0.6) * shelter, dt)
	_act_t -= dt
	if _act_t <= 0.0:
		_act_t = 0.15
		if player.seat:
			hud.set_action("起身")
		elif in_train and metro.nearest_seat(p) != null:
			hud.set_action("坐下")
		else:
			hud.set_action("")
	hud.place_label.text = _place_name(p)

func _inside_building(p: Vector3) -> bool:
	var rec := interiors.current
	if rec.is_empty():
		return false
	var pos: Vector3 = rec["pos"]
	var sz: Vector3 = rec["size"]
	return absf(p.x - pos.x) < sz.x * 0.5 and absf(p.z - pos.z) < sz.z * 0.5 and p.y < sz.y

func _place_name(p: Vector3) -> String:
	if metro.is_inside(p):
		return "捷運列車上"
	var best := 0
	var bd := INF
	for i in Metro.STATIONS.size():
		var d := absf(p.x - Metro.station_x(i))
		if d < bd:
			bd = d
			best = i
	var near: String = Metro.STATIONS[best][0]
	if bd < 60.0 and p.y > 6.0 and absf(p.z) < 8.0:
		return "%s站　月台" % near
	return "高雄　%s附近" % near
