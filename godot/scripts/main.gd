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
var campaign: Campaign
var war_ui: WarUI
var bcam: BattleCam
var in_war := false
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
	bcam = BattleCam.new()
	add_child(bcam)
	campaign = Campaign.new()
	campaign.vfx = vfx
	campaign.sound = sound
	campaign.weather = weather
	campaign.cam = bcam
	add_child(campaign)
	war_ui = WarUI.new()
	war_ui.campaign = campaign
	add_child(war_ui)
	campaign.ui = war_ui
	_counts()
	Settings.changed.connect(func(k: String) -> void:
		if k == "*" or k == "traffic" or k == "crowd" or k == "preset":
			_counts())
	hud.mode_toggled.connect(_toggle_mode)
	hud.settings_opened.connect(func() -> void: get_tree().paused = true)
	hud.act_pressed.connect(_act)
	war_ui.start_pressed.connect(func() -> void: war_ui.show_branch())
	war_ui.peace_pressed.connect(enter_peace)
	war_ui.settings_pressed.connect(func() -> void:
		hud.layer = 13
		hud.open_settings())
	hud.menu.closed.connect(func() -> void: hud.layer = 13 if in_war else 10)
	war_ui.branch_picked.connect(func(k: String) -> void:
		enter_war()
		campaign.begin(k))
	war_ui.contact_tapped.connect(campaign.open_strat)
	war_ui.strat_picked.connect(campaign.choose_strat)
	war_ui.night_done.connect(campaign.end_night)
	war_ui.back_to_peace.connect(enter_peace)
	weather.lightning.connect(_thunder)
	metro.announce.connect(func(t: String) -> void: hud.subtitle(t, 5.0))
	player.footstep.connect(func() -> void:
		sound.play2d("step_wet_%d" % (randi() % 4 + 1), -14.0 + randf() * 3.0, "SFX", randf_range(0.92, 1.08)))
	enter_title()
	if "--autotest" in OS.get_cmdline_user_args():
		var t := preload("res://scripts/autotest.gd").new()
		t.main = self
		t.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(t)

func _counts() -> void:
	traffic.set_count(int(70.0 * float(Settings.get_v("traffic"))))
	crowd.count = int(28.0 * float(Settings.get_v("crowd")))

func _set_focus(n: Node3D) -> void:
	city.target = n
	weather.target = n
	traffic.target = n
	crowd.target = n

## Title screen: the camera drifts over the harbour while the menu is up.
func enter_title() -> void:
	in_war = true
	weather.fog_scale = 0.14
	_set_focus(campaign.focus_node)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	hud.set_walk_ui(false)
	hud.layer = 13
	bcam.drift = 0.04
	bcam.overview()
	bcam.make_current()
	war_ui.show_title()
	weather.auto_day = 0.6
	traffic.panic = false
	crowd.panic = false

func enter_war() -> void:
	in_war = true
	weather.fog_scale = 0.14
	_set_focus(campaign.focus_node)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	hud.set_walk_ui(false)
	hud.layer = 13
	bcam.drift = 0.0
	bcam.make_current()
	campaign.process_mode = Node.PROCESS_MODE_INHERIT
	if campaign.running:
		war_ui.show_play(false)
		campaign.resume()
	traffic.panic = true
	crowd.panic = true

func enter_peace() -> void:
	if campaign.running and not campaign.battle.is_empty():
		war_ui.say("作戰中心", "交戰中，打完這一場再離開。", 2.5)
		return
	in_war = false
	weather.fog_scale = 1.0
	sound.stop_siren()
	Voice.stop()
	campaign.process_mode = Node.PROCESS_MODE_DISABLED
	war_ui.hide_all()
	_set_focus(player)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.cinematic = false
	player.cam.make_current()
	hud.set_walk_ui(true)
	hud.layer = 10
	weather.auto_day = 1.0
	weather.set_rain(0.6)
	traffic.panic = false
	crowd.panic = false
	hud.btn_mode.text = "戰時"
	hud.btn_mode.active = false

func _toggle_mode() -> void:
	if campaign.running:
		enter_war()
	else:
		enter_title()
		war_ui.show_branch()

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
	if in_war:
		weather.rain.visible = true
		weather.splash.visible = false
		sound.bed("rain_light_loop", clampf(weather.rain_amount, 0.0, 1.0) * 0.5, dt)
		sound.bed("rain_heavy_loop", clampf(weather.rain_amount - 0.6, 0.0, 1.0) * 0.6, dt)
		sound.bed("wind_loop", 0.5, dt)
		sound.bed("sea_loop", 0.7, dt)
		sound.bed("city_loop", 0.15, dt)
		return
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
	sound.bed("city_loop", (0.25 if in_war else 0.6) * shelter, dt)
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
