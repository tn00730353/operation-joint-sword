extends Node
## Scripted camera tour used on the build server: takes screenshots of each part of the game, then quits.
## Run with:  godot --path . -- --autotest --shots=/some/dir

var main: Node
var dir := "user://shots"
var cam: Camera3D
var step := -1
var wait := 0
var frames := 0
var steps: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
	DirAccess.make_dir_recursive_absolute(dir)
	cam = Camera3D.new()
	cam.far = 3000.0
	cam.near = 0.05
	cam.fov = 62.0
	main.add_child(cam)
	Settings.set_v("fps_cap", 0)
	Settings.set_v("show_fps", false)
	Settings.set_v("auto_battle", true)
	Settings.set_v("battle_speed", 2.0)
	steps = [
		[80, _s_title, "01_開場畫面"],
		[90, _s_street, "02_白天街道"],
		[30, _s_map, "03_全畫面地圖"],
		[50, _s_station, "04_捷運月台"],
		[40, _s_train_inside, "05_車廂內"],
		[20, _s_route_strip, "05b_車廂路線圖"],
		[90, _s_real_street, "05c_真實街道"],
		[40, _s_real_aerial, "05d_真實街區空拍"],
		[30, _s_real_map, "05e_真實地圖"],
		[60, _s_real_platform, "05f_真實車站月台"],
		[40, _s_real_ride, "05g_搭乘列車"],
		[40, _s_real_skip, "05h_快轉到下一站"],
		[20, _s_settings_bright, "06_亮度設定"],
		[20, _s_branch, "07_選擇軍種"],
		[70, _s_war_start, "08_戰區全景"],
		[60, _s_contacts, "09_敵軍接近"],
		[20, _s_strat, "10_下達對策"],
		[50, _s_battle, "11_交戰"],
		[45, _s_noop, "12_飛彈飛行"],
		[45, _s_noop, "13_攔截與命中"],
		[60, _s_taipei, "14_殲滅台北計畫"],
		[60, _s_night, "15_夜間劇情"],
		[50, _s_next_day, "16_隔天新聞"],
	]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			var keep := a.substr(7).split(",")
			steps = steps.filter(func(st: Array) -> bool:
				for k in keep:
					if String(st[2]).begins_with(k):
						return true
				return false)
	print("[autotest] start, shots -> ", dir)

func _process(_dt: float) -> void:
	frames += 1
	if step == -1:
		if frames < 20:
			return
		(main.get("city") as City).build_all_now()
		_next()
		return
	wait -= 1
	if wait > 0:
		return
	var shot_name: String = steps[step][2]
	var img := get_viewport().get_texture().get_image()
	var path := dir.path_join(shot_name + ".png")
	var err := img.save_png(path)
	print("[autotest] shot ", path, " err=", err, " fps=", Engine.get_frames_per_second())
	_next()

func _next() -> void:
	step += 1
	if step >= steps.size():
		print("[autotest] done")
		get_tree().quit(0)
		return
	var fn: Callable = steps[step][1]
	fn.call()
	wait = int(steps[step][0])

func _look(from: Vector3, at: Vector3) -> void:
	var p: Player = main.get("player")
	p.cinematic = true
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func _player_cam() -> void:
	var p: Player = main.get("player")
	p.cinematic = false
	p.cam.make_current()

func _s_street() -> void:
	Settings.set_v("world", 1)
	main.call("enter_peace")
	Settings.set_v("time_of_day", 1)
	(main.get("weather") as Weather).day = 1.0
	(main.get("city") as City).build_all_now()
	_player_cam()

func _s_real_street() -> void:
	if main.get("tw") == null:
		print("[autotest] no Taiwan map data in this build")
		return
	Settings.set_v("world", 0)
	main.call("enter_peace")
	(main.get("weather") as Weather).day = 1.0
	_player_cam()
	var p: Player = main.get("player")
	print("[autotest] real spawn ", p.global_position, " place=", (main.get("hud") as HUD).place_label.text)

func _s_real_aerial() -> void:
	var p: Player = main.get("player")
	var at := p.global_position
	_look(at + Vector3(-160, 140, 200), at)

func _s_real_map() -> void:
	_player_cam()
	var h = main.get("hud")
	if h and h.has_method("open_map"):
		h.call("open_map")

func _s_real_platform() -> void:
	var h = main.get("hud")
	if h and h.map_view and h.map_view.visible:
		h.map_view.close()
	var rail: Rail = main.get("rail")
	if rail == null:
		return
	rail._update_stations()
	if rail.stations.is_empty():
		print("[autotest] no stations near")
		return
	var key: String = rail.stations.keys()[0]
	var st: Node3D = rail.stations[key]
	rail.go_in({"node": st, "line": st.get_meta("line"), "stop": st.get_meta("stop")})
	rail._call_train(rail.platform_at((main.get("player") as Player).global_position))
	var L: Dictionary = rail.cur
	rail.d = float(L["stops"][rail.at]["d"])
	rail.v = 0.0
	rail.state = "dwell"
	rail.timer = 25.0
	rail.car.doors_open = 1.0
	rail._place(true)
	_player_cam()
	print("[autotest] platform ", (main.get("hud") as HUD).place_label.text, " stations=", rail.stations.size())

func _s_real_ride() -> void:
	var rail: Rail = main.get("rail")
	if rail == null or rail.car == null:
		return
	var p: Player = main.get("player")
	p.global_position = rail.car.train.global_transform * Vector3(-3.0, 0.1, 0.2)
	var seat := rail.nearest_seat(p.global_position)
	if seat:
		p.sit_on(seat)
	rail.timer = 0.01
	rail.car.doors_open = 0.0
	var c := rail.car.train.global_transform
	_look(c * Vector3(-10.5, 1.65, -0.5), c * Vector3(0.0, 1.2, 0.4))

func _s_real_skip() -> void:
	var rail: Rail = main.get("rail")
	if rail == null or rail.car == null:
		return
	print("[autotest] ride state=", rail.state, " aboard=", rail.aboard, " at=", rail.at)
	rail.skip_ahead()
	# hold the train still for the picture (the test camera does not ride along)
	rail.set_physics_process(false)
	get_tree().create_timer(4.0).timeout.connect(func() -> void: rail.set_physics_process(true))
	var c := rail.car.train.global_transform
	_look(c * Vector3(-1.0, 1.75, 0.6), c * Vector3(3.65, 2.1, -1.4))
	print("[autotest] after skip d=", rail.d, " place=", (main.get("hud") as HUD).place_label.text)
	print("[autotest] train=", rail.car.train.global_position, " player=", (main.get("player") as Player).global_position)
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		print("[autotest] later vis=", rail.car.train.visible, " state=", rail.state, " aboard=", rail.aboard, " inside=", rail.car.train.is_inside_tree(), " train=", rail.car.train.global_position, " player=", (main.get("player") as Player).global_position, " cam=", get_viewport().get_camera_3d().global_position))

func _s_aerial() -> void:
	var p: Player = main.get("player")
	var city: City = main.get("city")
	p.global_position = Vector3(-900.0, 0.2, 10.6)
	city._refresh(Vector2i(floori(-900.0 / City.CHUNK), 0))
	city.build_all_now()
	_look(Vector3(-930, 70, 230), Vector3(-1150, 0, 20))

func _s_station() -> void:
	var hud_n = main.get("hud")
	if hud_n and hud_n.map_view and hud_n.map_view.visible:
		hud_n.map_view.close()
	var m: Metro = main.get("metro")
	m.at = 2
	m.s = Metro.station_x(2)
	m.state = "dwell"
	m.timer = 60.0
	var x := Metro.station_x(2)
	_look(Vector3(x - 30.0, Metro.FLOOR_Y + 1.7, 4.6), Vector3(x + 10.0, Metro.FLOOR_Y + 1.2, 0.5))

func _s_doors() -> void:
	var x := Metro.station_x(2)
	_look(Vector3(x + 2.0, Metro.FLOOR_Y + 1.6, 4.4), Vector3(x - 1.0, Metro.FLOOR_Y + 1.2, 1.0))

func _s_route_strip() -> void:
	var m: Metro = main.get("metro")
	var c := m.train.global_position
	_look(c + Vector3(3.65, 1.95, -0.45), c + Vector3(3.65, 2.12, -1.4))

func _s_train_inside() -> void:
	var m: Metro = main.get("metro")
	var c := m.train.global_position
	_look(c + Vector3(-10.5, 1.65, -0.5), c + Vector3(0.0, 1.2, 0.4))

func _s_sitting() -> void:
	var m: Metro = main.get("metro")
	var p: Player = main.get("player")
	var c := m.train.global_position
	p.global_position = c + Vector3(-3.0, 0.1, 0.2)
	var seat := m.nearest_seat(p.global_position, 3.0)
	print("[autotest] seat ", seat)
	if seat:
		p.sit_on(seat)
	p.yaw = -PI * 0.5
	p.pitch = -0.15
	_player_cam()
	m.state = "dwell"
	m.timer = 60.0

func _s_riding() -> void:
	var m: Metro = main.get("metro")
	m.timer = 0.5
	var p: Player = main.get("player")
	p.yaw = PI * 0.5 + 0.5
	p.pitch = -0.25

func _s_interior() -> void:
	var p: Player = main.get("player")
	p.stand_up()
	var city: City = main.get("city")
	var near := city.buildings_near(Vector3(200, 0, 200), 200.0)
	if near.is_empty():
		print("[autotest] no building found")
		return
	var rec: Dictionary = near[0]
	var pos: Vector3 = rec["pos"]
	var sz: Vector3 = rec["size"]
	p.global_position = pos + Vector3(0, 0.3, 0)
	var ints: Interiors = main.get("interiors")
	ints.open_building(rec)
	_look(pos + Vector3(-sz.x * 0.4, 1.6, -sz.z * 0.35), pos + Vector3(sz.x * 0.3, 1.0, sz.z * 0.3))

func _main_call(fn: String, args := []) -> void:
	main.callv(fn, args)

func _camp() -> Campaign:
	return main.get("campaign")

func _s_title() -> void:
	pass

func _s_noop() -> void:
	pass

func _s_map() -> void:
	(main.get("hud") as HUD).open_map()

func _s_settings_bright() -> void:
	var hud: HUD = main.get("hud")
	hud.map_view.close()
	hud.open_settings()
	hud.menu._show(0)

func _s_branch() -> void:
	var hud: HUD = main.get("hud")
	hud.menu.visible = false
	get_tree().paused = false
	Settings.set_v("time_of_day", 0)
	main.call("enter_title")
	(main.get("war_ui") as WarUI).show_branch()

func _s_war_start() -> void:
	var city: City = main.get("city")
	main.call("enter_war")
	_camp().begin("navy")
	city._refresh(Vector2i(floori(-1000.0 / City.CHUNK), 0))
	city.build_all_now()

func _s_contacts() -> void:
	_camp()._next_wave_t = -1.0
	_camp().start_wave()
	for c: Dictionary in _camp().contacts:
		c["t"] = 0.55

func _s_strat() -> void:
	var cs := _camp().alive_contacts()
	if cs.size() > 0:
		_camp().open_strat(cs[0]["id"])

func _s_battle() -> void:
	var cs := _camp().alive_contacts()
	if cs.size() > 0:
		_camp().choose_strat(cs[0]["id"], 3)

func _s_taipei() -> void:
	var c := _camp()
	c.wave = 2
	c.start_wave()

func _s_night() -> void:
	_camp().start_night()
	(main.get("weather") as Weather).day = 0.05

func _s_next_day() -> void:
	(main.get("war_ui") as WarUI).night_box.visible = false
	_camp().end_night()
