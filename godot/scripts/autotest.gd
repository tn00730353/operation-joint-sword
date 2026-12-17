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
		[50, _s_people_close, "05c2_路人特寫"],
		[30, _s_player_close, "05c3_主角特寫"],
		[40, _s_car_close, "05c4_車輛特寫"],
		[30, _s_scooter_close, "05c5_機車特寫"],
		[40, _s_real_aerial, "05d_真實街區空拍"],
		[30, _s_real_map, "05e_真實地圖"],
		[60, _s_real_platform, "05f_真實車站月台"],
		[40, _s_under_exit, "05f2_車站出口"],
		[30, _s_under_stairs, "05f3_出口樓梯"],
		[30, _s_under_hall, "05f4_車站大廳"],
		[30, _s_under_gates, "05f5_閘門"],
		[30, _s_under_psd, "05f6_月台門"],
		[40, _s_real_ride, "05g_搭乘列車"],
		[60, _s_probe_formosa, "05z_美麗島探查"],
		[50, _s_formosa_dome, "05z1_光之穹頂"],
		[30, _s_formosa_ring, "05z2_圓形大廳"],
		[40, _s_formosa_exit, "05z3_美麗島出口"],
		[30, _s_formosa_well, "05z4_長電扶梯"],
		[40, _s_formosa_red, "05z5_紅線月台"],
		[30, _s_formosa_orange, "05z6_橘線大廳"],
		[240, _s_probe_khh, "05k_高雄車站空拍"],
		[30, _s_khh_front, "05k1_高雄車站正面"],
		[20, _s_khh_air, "05k2_高雄車站俯瞰"],
		[10, _s_khh_under, "05k3_高雄車站雲棚下"],
		[10, _s_khh_door, "05k4_高雄車站大廳入口"],
		[10, _s_khh_hall, "05k5_高雄車站大廳內"],
		[40, _s_khh_gates, "05k6_高雄車站閘門與時刻表"],
		[20, _s_khh_shops, "05k7_高雄車站店面"],
		[20, _s_khh_east, "05k8_高雄車站東大廳"],
		[20, _s_khh_board, "05k9_出發時刻表"],
		[40, _s_khh_lift, "05kA_搭電梯到台鐵月台"],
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

func _s_people_close() -> void:
	var c: Crowd = main.get("crowd")
	var p: Player = main.get("player")
	var best: Human = null
	var bd := 1e9
	for h in c.people:
		if h.visible and h.real:
			var d := h.global_position.distance_to(p.global_position)
			if d < bd:
				bd = d
				best = h
	if best == null:
		print("[autotest] no scanned people in the crowd")
		return
	# stop them for the photo, three quarter view from the front
	best.speed = 0.0
	best.set_meta("v", 0.0)
	var f := -best.global_basis.z
	var r := best.global_basis.x
	var at := best.global_position + Vector3(0, 1.45, 0)
	_look(at + f * 1.7 + r * 0.7 + Vector3(0, 0.05, 0), at)
	print("[autotest] close person ", best.real.name, " at ", bd)

func _s_player_close() -> void:
	var p: Player = main.get("player")
	var b := p.body
	var at := b.global_position + Vector3(0, 1.0, 0)
	_look(at - b.global_basis.z * 2.6 + b.global_basis.x * 1.0 + Vector3(0, 0.3, 0), at)

## Frame the nearest modelled vehicle of the given kind, from its front quarter.
func _vehicle_shot(scooter: bool) -> void:
	var t: Traffic = main.get("traffic")
	var p: Player = main.get("player")
	if t == null or t.get("_vm") == null or (t._vm as Dictionary).is_empty():
		print("[autotest] no modelled vehicles")
		return
	t.process_mode = Node.PROCESS_MODE_DISABLED
	var best := Transform3D()
	var bd := 1e9
	for nm: String in t._vm:
		if (nm.begins_with("scooter")) != scooter:
			continue
		for lod in 2:
			var mm: MultiMesh = t._vm[nm][lod]
			for i in mm.visible_instance_count:
				var xf := mm.get_instance_transform(i)
				var d := xf.origin.distance_to(p.global_position)
				if d < bd:
					bd = d
					best = xf
	if bd > 1e8:
		print("[autotest] no vehicle found")
		return
	# bring the player close so the near model is drawn, then look at the front quarter
	p.global_position = best.origin + best.basis.x * 4.0
	t.process_mode = Node.PROCESS_MODE_INHERIT
	t._process(0.0)
	t.process_mode = Node.PROCESS_MODE_DISABLED
	var fwd := -best.basis.z
	var at := best.origin + Vector3(0, 0.8 if scooter else 0.75, 0)
	var dist := 3.2 if scooter else 5.2
	# take the side of the vehicle that has open street, not a wall
	var space := p.get_world_3d().direct_space_state
	var from := at + fwd * dist * 0.8 + best.basis.x * dist * 0.6 + Vector3(0, 0.6, 0)
	for sgn: float in [1.0, -1.0, 1.0, -1.0]:
		var c := at + fwd * dist * 0.8 * (1.0 if sgn > 0 else -1.0) * 1.0 + best.basis.x * dist * 0.6 * sgn + Vector3(0, 0.6, 0)
		var q := PhysicsRayQueryParameters3D.create(at, c)
		if space.intersect_ray(q).is_empty():
			from = c
			break
	_look(from, at)
	print("[autotest] vehicle at ", best.origin, " dist ", bd)

func _s_car_close() -> void:
	_vehicle_shot(false)

func _s_scooter_close() -> void:
	_vehicle_shot(true)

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

func _under() -> StationUnder:
	var rail: Rail = main.get("rail")
	if rail == null:
		return null
	rail._update_stations()
	var best: StationUnder = null
	for k: String in rail.stations:
		var st := rail.stations[k] as StationUnder
		if st and (best == null or st.exits.size() > best.exits.size()):
			best = st
	return best

func _s_under_exit() -> void:
	var st := _under()
	if st == null or st.exits.is_empty():
		print("[autotest] no walk-in station")
		return
	var e: Dictionary = st.exits[0]
	var top: Vector3 = st.to_global(e["top"])
	var dv: Vector3 = st.global_transform.basis * (e["dir"] as Vector3)
	var sd := dv.cross(Vector3.UP).normalized()
	var p: Player = main.get("player")
	p.global_position = top - dv * 6.0 + Vector3(0, 0.2, 0)
	(main.get("rail") as Rail)._push_holes()
	if OS.get_environment("OJS_AERIAL") != "":
		_look(top + Vector3(0.1, 30.0, 0), top)
	else:
		_look(top - dv * 9.0 + sd * 5.0 + Vector3(0, 5.0, 0), top + dv * 3.0)
	print("[autotest] exit top=", top, " dir=", dv)
	print("[autotest] exit ", st.zh, " exits=", st.exits.size(), " kind=", st.kind, " plat=", st.PLAT_L)

func _s_under_stairs() -> void:
	var st := _under()
	if st == null or st.exits.is_empty():
		return
	var e: Dictionary = st.exits[0]
	var top: Vector3 = st.to_global(e["top"])
	var dv: Vector3 = st.global_transform.basis * (e["dir"] as Vector3)
	_look(top - dv * 1.4 + Vector3(0, 1.7, 0), top + dv * 9.0 - Vector3(0, 4.5, 0))

func _s_under_hall() -> void:
	var st := _under()
	if st == null:
		return
	var p: Player = main.get("player")
	p.global_position = st.to_global(Vector3(-40, st.yc + 0.1, 3))
	_look(st.to_global(Vector3(-46, st.yc + 1.7, 6)), st.to_global(Vector3(0, st.yc + 1.0, 0)))

func _s_under_gates() -> void:
	var st := _under()
	if st == null:
		return
	var p: Player = main.get("player")
	p.global_position = st.to_global(Vector3(26.5, st.yc + 0.1, 0.4))
	_look(st.to_global(Vector3(31, st.yc + 1.6, -3.5)), st.to_global(Vector3(22, st.yc + 0.8, 1)))

func _s_under_psd() -> void:
	var st := _under()
	if st == null:
		return
	var z := 1.5 if st.kind == "island" else st.o + Metro.CAR_W * 0.5 + 2.0
	var ez := st.ISLAND_W * 0.5 if st.kind == "island" else st.o + Metro.CAR_W * 0.5 + 0.12
	_look(st.to_global(Vector3(8, StationUnder.FLOOR + 1.6, z)), st.to_global(Vector3(-6, StationUnder.FLOOR + 1.2, ez + 0.2)))

func _s_probe_formosa() -> void:
	var rail: Rail = main.get("rail")
	var p: Player = main.get("player")
	p.global_position = TWWorld.geo_to_local(-618.3, 0.5, -2788.0)
	rail._update_stations()
	for k: String in rail.stations:
		var st := rail.stations[k] as Node3D
		var L: Dictionary = rail.lines[int(st.get_meta("line"))]
		var stop: Dictionary = L["stops"][int(st.get_meta("stop"))]
		if String(stop["name"]) != "美麗島":
			continue
		var b := st.global_transform.basis
		var o := Vector3(TWWorld.gx(st.global_position), st.global_position.y, TWWorld.gz(st.global_position))
		print("[probe] ", L["svc"]["id"], " origin=", o, " x=", b.x, " z=", b.z)
		for q: Array in [["centre", -618.3, -2788.0], ["e1", -653.8, -2814.3], ["e2", -653.1, -2748.2], ["e3", -579.2, -2751.3], ["e4", -574.3, -2819.2], ["e5", -450.1, -2761.0], ["e6", -388.3, -2757.8], ["e7", -449.0, -2792.3], ["e8", -385.8, -2786.3], ["e9", -622.5, -2891.2], ["e10", -586.4, -2889.1], ["e11", -616.6, -2938.3]]:
			var lp := st.to_local(TWWorld.geo_to_local(float(q[1]), 0.0, float(q[2])))
			print("[probe]   ", q[0], " local=(%.1f, %.1f)" % [lp.x, lp.z])
		var pl: Dictionary = stop.get("plat", {})
		print("[probe]   plat=", pl, " d=", stop["d"])
	_look(p.global_position + Vector3(0, 60, 1), p.global_position)

func _s_probe_khh() -> void:
	var rail: Rail = main.get("rail")
	var p: Player = main.get("player")
	p.global_position = TWWorld.geo_to_local(-560.0, 0.5, -3880.0)
	rail._update_stations()
	for k: String in rail.stations:
		var st := rail.stations[k] as Node3D
		var L: Dictionary = rail.lines[int(st.get_meta("line"))]
		var stop: Dictionary = L["stops"][int(st.get_meta("stop"))]
		var o := Vector3(TWWorld.gx(st.global_position), st.global_position.y, TWWorld.gz(st.global_position))
		if o.distance_to(Vector3(-540, o.y, -3700)) < 600.0:
			print("[probe] ", L["svc"]["id"], " kind=", L["svc"].get("kind"), " ", stop["name"], " origin=", o, " under=", st is StationUnder, " x=", st.global_transform.basis.x)
	_look(p.global_position + Vector3(0, 140, 40), TWWorld.geo_to_local(-540.0, 0.0, -3720.0))

func _s_khh_front() -> void:
	_look(TWWorld.geo_to_local(-553.0, 1.7, -3505.0), TWWorld.geo_to_local(-550.0, 12.0, -3600.0))

func _s_khh_door() -> void:
	_look(TWWorld.geo_to_local(-538.0, 1.7, -3628.0), TWWorld.geo_to_local(-580.0, 3.0, -3624.0))

func _khh_hall(west: bool) -> Array:
	var rail: Rail = main.get("rail")
	var k: KHHStation = rail.khh if rail else null
	if k == null or k.halls.is_empty():
		print("[autotest] no KHH halls")
		return []
	for H: Dictionary in k.halls:
		if ((H["cen"] as Vector2).x < 0.0) == west:
			print("[autotest] khh hall cen=", H["cen"], " lifts=", k.lifts.size(), " seats=", k.seats.size(), " flaps=", k.flaps.size())
			return [k, H]
	return []

func _s_khh_gates() -> void:
	var r := _khh_hall(true)
	if r.is_empty():
		return
	var k: KHHStation = r[0]
	var c: Vector2 = r[1]["cen"]
	var s := signf(c.x)
	_look(k.to_global(Vector3(c.x - s * 17.0, 1.7, c.y + 4.0)), k.to_global(Vector3(c.x + s * 6.0, 2.6, c.y - 1.0)))

func _s_khh_shops() -> void:
	var r := _khh_hall(true)
	if r.is_empty():
		return
	var k: KHHStation = r[0]
	var c: Vector2 = r[1]["cen"]
	var s := signf(c.x)
	_look(k.to_global(Vector3(c.x - s * 9.0, 1.7, c.y - 10.0)), k.to_global(Vector3(c.x - s * 4.0, 1.8, c.y - 40.0)))

func _s_khh_east() -> void:
	var r := _khh_hall(false)
	if r.is_empty():
		return
	var k: KHHStation = r[0]
	var c: Vector2 = r[1]["cen"]
	var s := signf(c.x)
	_look(k.to_global(Vector3(c.x - s * 15.0, 1.7, c.y - 6.0)), k.to_global(Vector3(c.x + s * 6.0, 2.2, c.y + 2.0)))

func _s_khh_board() -> void:
	var r := _khh_hall(true)
	if r.is_empty():
		return
	var k: KHHStation = r[0]
	var c: Vector2 = r[1]["cen"]
	var s := signf(c.x)
	_look(k.to_global(Vector3(c.x - s * 5.0, 2.4, c.y)), k.to_global(Vector3(c.x + s * 2.0, 5.3, c.y)))

func _s_khh_lift() -> void:
	var r := _khh_hall(true)
	if r.is_empty():
		return
	var k: KHHStation = r[0]
	var rail: Rail = main.get("rail")
	var p: Player = main.get("player")
	p.cinematic = false
	var at: Vector3 = k.to_global(k.lifts[0]["at"])
	p.global_position = at + Vector3(0, 0.1, 0)
	rail._update_stations()
	var e := rail.entrance_at(p.global_position)
	print("[autotest] lift entrance: ", not e.is_empty(), " action=", main.call("_real_action", p.global_position))
	if e.is_empty():
		return
	rail.go_in(e)
	_player_cam()

func _s_khh_hall() -> void:
	_look(TWWorld.geo_to_local(-575.0, 1.7, -3620.0), TWWorld.geo_to_local(-640.0, 5.0, -3622.0))

func _s_khh_under() -> void:
	_look(TWWorld.geo_to_local(-470.0, 1.7, -3585.0), TWWorld.geo_to_local(-560.0, 12.0, -3640.0))

func _s_khh_air() -> void:
	_look(TWWorld.geo_to_local(-545.0, 260.0, -3560.0), TWWorld.geo_to_local(-545.0, 0.0, -3720.0))

func _formosa(line: String) -> StationUnder:
	var rail: Rail = main.get("rail")
	for attempt in 2:
		rail._update_stations()
		for k: String in rail.stations:
			var st := rail.stations[k] as StationUnder
			if st == null:
				continue
			var L: Dictionary = rail.lines[int(st.get_meta("line"))]
			if String(L["svc"]["id"]) == line and st.zh == "美麗島":
				return st
		(main.get("player") as Player).global_position = TWWorld.geo_to_local(Rail.FORMOSA_C.x, 0.5, Rail.FORMOSA_C.y)
	return null

func _s_formosa_dome() -> void:
	var st := _formosa("krt_red")
	if st == null:
		print("[autotest] no 美麗島")
		return
	var c: Vector2 = st.hall["c"]
	var p: Player = main.get("player")
	p.global_position = st.to_global(Vector3(c.x + 18, st.yc + 0.1, c.y + 6))
	_look(st.to_global(Vector3(c.x + 21, st.yc + 1.5, c.y + 8)), st.to_global(Vector3(c.x, st.yc + 7.5, c.y)))
	print("[autotest] formosa yc=", st.yc, " exits=", st.exits.size(), " holes=", st.holes.size())

func _s_formosa_ring() -> void:
	var st := _formosa("krt_red")
	if st == null:
		return
	var c: Vector2 = st.hall["c"]
	_look(st.to_global(Vector3(c.x - 22, st.yc + 1.7, c.y - 8)), st.to_global(Vector3(c.x + 10, st.yc + 2.0, c.y + 4)))

func _s_formosa_exit() -> void:
	var st := _formosa("krt_red")
	if st == null or st.exits.is_empty():
		return
	var e: Dictionary = st.exits[0]
	var top: Vector3 = st.to_global(e["top"])
	var dv: Vector3 = st.global_transform.basis * (e["dir"] as Vector3)
	var sd := dv.cross(Vector3.UP).normalized()
	(main.get("rail") as Rail)._push_holes()
	if OS.get_environment("OJS_AERIAL") != "":
		_look(top + Vector3(0.1, 40.0, 0), top)
	else:
		_look(top - dv * 10.0 + sd * 6.0 + Vector3(0, 2.4, 0), top + dv * 3.0 + Vector3(0, 7.0, 0))
	print("[autotest] formosa exit ", e["ref"], " top=", top)

func _s_formosa_well() -> void:
	var st := _formosa("krt_red")
	if st == null:
		return
	var xs: float = st.wells[0][0]
	var sx: float = st.wells[0][1]
	_look(st.to_global(Vector3(xs + sx * 0.5, st.yc + 3.2, 4.0)), st.to_global(Vector3(xs + sx * 20.0, st.yc - 10.0, 0)))

func _s_formosa_red() -> void:
	var st := _formosa("krt_red")
	if st == null:
		return
	_look(st.to_global(Vector3(-40, StationUnder.FLOOR + 1.6, 1.5)), st.to_global(Vector3(10, StationUnder.FLOOR + 1.5, -1.0)))

func _s_formosa_orange() -> void:
	var st := _formosa("krt_orange")
	if st == null:
		print("[autotest] no orange 美麗島")
		return
	_look(st.to_global(Vector3(st.cx0 + 30, st.yc + 1.7, 4)), st.to_global(Vector3(st.cx0 - 10, st.yc + 2.0, 0)))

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
