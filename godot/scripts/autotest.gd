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
	steps = [
		[90, _s_street, "01_街道"],
		[40, _s_aerial, "02_港口空拍"],
		[50, _s_station, "03_捷運月台"],
		[40, _s_doors, "04_車門"],
		[40, _s_train_inside, "05_車廂內"],
		[40, _s_sitting, "06_坐下"],
		[60, _s_riding, "06b_行駛中"],
		[60, _s_interior, "07_室內"],
		[60, _s_war, "08_空襲警報"],
		[50, _s_explode, "09_爆炸與戰術"],
		[20, _s_settings, "10_設定"],
		[20, _s_settings_look, "11_操作設定"],
	]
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
	_player_cam()

func _s_aerial() -> void:
	var p: Player = main.get("player")
	var city: City = main.get("city")
	p.global_position = Vector3(-900.0, 0.2, 10.6)
	city._refresh(Vector2i(floori(-900.0 / City.CHUNK), 0))
	city.build_all_now()
	_look(Vector3(-930, 70, 230), Vector3(-1150, 0, 20))

func _s_station() -> void:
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

func _s_war() -> void:
	var p: Player = main.get("player")
	p.global_position = Vector3(Metro.station_x(3) + 50.0, 0.2, 10.6)
	_player_cam()
	(main.get("war") as War).set_active(true)

func _s_explode() -> void:
	var p: Player = main.get("player")
	var fwd := -p.cam.global_transform.basis.z
	fwd.y = 0
	var at := p.global_position + fwd.normalized() * 45.0
	(main.get("vfx") as VFX).explode(at, 1.4)
	var w: War = main.get("war")
	if w.enemies.size() > 0:
		w.pick(0)

func _s_settings() -> void:
	(main.get("hud") as HUD).open_settings()

func _s_settings_look() -> void:
	var menu: SettingsMenu = (main.get("hud") as HUD).menu
	menu._show(2)
