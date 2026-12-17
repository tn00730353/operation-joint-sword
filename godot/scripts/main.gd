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
var tw: TWWorld
var rail: Rail
var real := false
var _harbour_pos := Vector3.ZERO
var _harbour_yaw := 0.0
var _real_pos := Vector3.INF
var _real_yaw := 0.0
var _place_t := 0.0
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
	TWData.init()
	if TWData.available:
		tw = TWWorld.new()
		tw.target = player
		tw.visible = false
		tw.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(tw)
		tw.rebased.connect(_on_rebased)
		rail = Rail.new()
		rail.player = player
		rail.sound = sound
		rail.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(rail)
	weather = Weather.new()
	weather.target = player
	weather.city = city
	add_child(weather)
	traffic = Traffic.new()
	traffic.target = player
	traffic.weather = weather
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
	Settings.changed.connect(func(k: String) -> void:
		if (k == "world" or k == "*") and not in_war:
			_use_world(int(Settings.get_v("world")) == 0))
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
	if rail:
		rail.announce.connect(func(t: String) -> void: hud.subtitle(t, 6.0))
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

func _on_rebased(dx: float, dz: float) -> void:
	player.global_position -= Vector3(dx, 0, dz)
	traffic.set_count(traffic.count)
	crowd.reset()

## Real Taiwan streets for walking around; the harbour city for the war campaign.
func _use_world(want_real: bool) -> void:
	if tw == null:
		want_real = false
	if want_real == real:
		return
	if want_real:
		_harbour_pos = player.global_position
		_harbour_yaw = player.yaw
	elif real:
		_real_pos = player.global_position
		_real_yaw = player.yaw
	real = want_real
	interiors._restore()
	city.visible = not real
	city.process_mode = Node.PROCESS_MODE_DISABLED if real else Node.PROCESS_MODE_INHERIT
	metro.visible = not real
	metro.process_mode = Node.PROCESS_MODE_DISABLED if real else Node.PROCESS_MODE_INHERIT
	weather.set_real(real)
	hud.minimap.real = real
	if rail:
		rail.visible = real
		rail.process_mode = Node.PROCESS_MODE_INHERIT if real else Node.PROCESS_MODE_DISABLED
	if real:
		tw.visible = true
		tw.process_mode = Node.PROCESS_MODE_INHERIT
		if _real_pos == Vector3.INF:
			player.global_position = Vector3(0, 0.2, 0)
			tw.build_all_now()
			var sp: Array = tw.spawn_point(Vector3(0, 0, 0))
			player.global_position = sp[0]
			player.yaw = sp[1]
		else:
			player.global_position = _real_pos
			player.yaw = _real_yaw
			tw.build_all_now()
	else:
		tw.visible = false
		tw.process_mode = Node.PROCESS_MODE_DISABLED
		player.global_position = _harbour_pos
		player.yaw = _harbour_yaw
	traffic.set_count(traffic.count)
	crowd.reset()

func _set_focus(n: Node3D) -> void:
	city.target = n
	weather.target = n
	traffic.target = n
	crowd.target = n

## Title screen: the camera drifts over the harbour while the menu is up.
func enter_title() -> void:
	in_war = true
	_use_world(false)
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
	_use_world(false)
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
	_use_world(int(Settings.get_v("world")) == 0)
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
	if real and rail:
		var pp := player.global_position
		if rail.aboard and rail.state == "run":
			rail.skip_ahead()
		elif player.seat:
			player.stand_up()
		elif rail.nearest_seat(pp) != null:
			player.sit_on(rail.nearest_seat(pp))
		elif not rail.entrance_at(pp).is_empty():
			rail.go_in(rail.entrance_at(pp))
		elif not rail.platform_at(pp).is_empty() and not rail.aboard:
			rail.go_out(rail.platform_at(pp))
		_act_t = 0.0
		return
	if player.seat:
		player.stand_up()
	elif not real:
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
	var in_train := (not real and metro.is_inside(p)) or (real and rail != null and rail.aboard)
	var indoors := in_train or interiors.node != null and _inside_building(p)
	var rain := float(Settings.get_v("rain_density")) * weather.rain_amount
	var shelter := 0.25 if indoors else 1.0
	var cam_in := cam != null and ((not real and metro.is_inside(cam.global_position)) or _inside_building(cam.global_position))
	if real and cam != null and rail != null and not cam_in:
		# no rain underground, inside the train or under a platform roof
		var cp := cam.global_position
		cam_in = cp.y < -2.0 or (rail.car != null and rail.state != "idle" and rail.car.is_inside(cp)) or not rail.platform_at(cp).is_empty()
	if real and rail != null and (p.y < -2.0 or not rail.platform_at(p).is_empty()):
		shelter = 0.2 if p.y < -2.0 else 0.6
	weather.rain.visible = not cam_in
	weather.splash.visible = not cam_in
	sound.bed("rain_light_loop", clampf(rain, 0.0, 1.0) * 0.7 * shelter, dt)
	sound.bed("rain_heavy_loop", clampf(rain - 0.6, 0.0, 1.0) * 0.8 * shelter, dt)
	sound.bed("wind_loop", (0.35 + (0.3 if p.y > 6.0 else 0.0)) * shelter, dt)
	var sea := clampf(1.0 - (p.x - City.COAST_X) / 400.0, 0.0, 1.0)
	if real:
		sea = 0.0 if TWWorld.inst.on_land(p, 250.0) else 0.8
	sound.bed("sea_loop", sea * 0.8 * shelter, dt)
	sound.bed("city_loop", (0.25 if in_war else 0.6) * shelter, dt)
	_act_t -= dt
	if _act_t <= 0.0:
		_act_t = 0.15
		if real and rail:
			hud.set_action(_real_action(p))
		elif player.seat:
			hud.set_action("起身")
		elif in_train and not real and metro.nearest_seat(p) != null:
			hud.set_action("坐下")
		else:
			hud.set_action("")
	_place_t -= dt
	if _place_t <= 0.0:
		_place_t = 1.0
		hud.place_label.text = _real_place(p) if real else _place_name(p)

func _inside_building(p: Vector3) -> bool:
	return Interiors.inside(interiors.current, p, 0.0, true)

func _real_action(p: Vector3) -> String:
	if rail.aboard and rail.state == "run":
		return "快轉到下一站"
	if player.seat:
		return "起身"
	if rail.nearest_seat(p) != null:
		return "坐下"
	var e := rail.entrance_at(p)
	if not e.is_empty():
		return "搭電梯到月台" if e.has("lift") else "進站"
	if not rail.platform_at(p).is_empty() and not rail.aboard:
		return "出站"
	return ""

func _real_place(p: Vector3) -> String:
	if rail and rail.aboard:
		return "%s　往 %s" % [String(rail.cur["svc"]["name"]), rail._end_name()]
	var pl := rail.platform_at(p) if rail else {}
	if not pl.is_empty():
		var L: Dictionary = rail.lines[int(pl["line"])]
		return "%s　%s站　月台" % [String(L["svc"]["name"]), String(L["stops"][int(pl["stop"])]["name"])]
	if rail and rail.khh and is_instance_valid(rail.khh):
		var kp := rail.khh.place_of(p)
		if kp != "":
			return kp
	var area := TWData.place_near(TWWorld.gx(p), TWWorld.gz(p), 4)
	var road := tw.road_name_near(p)
	if road != "" and area != "":
		return "%s　%s" % [area, road]
	return road if road != "" else area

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
