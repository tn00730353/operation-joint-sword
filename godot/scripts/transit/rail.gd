class_name Rail
extends Node3D
## Real Taiwan railways on the OpenStreetMap lines: High Speed Rail, TRA and the Kaohsiung metro.
## Stations near the player get platforms and a street entrance. Stand on a platform and a train comes in;
## walk aboard, sit down, ride, and skip ahead to the next stop if you like.

signal announce(text: String)

const PLAT_W := 4.0
const FLOOR := 1.1          # train floor above the rail
const NEAR := 2500.0
const LIVERY := {
	"thsr": [Color(0.95, 0.95, 0.94), Color(0.96, 0.5, 0.1), "高鐵廣播", "台灣高鐵", 0.55],
	"tra_west": [Color(0.93, 0.93, 0.92), Color(0.86, 0.26, 0.12), "台鐵廣播", "自強號", 0.7],
	"tra_local_ks": [Color(0.8, 0.81, 0.82), Color(0.16, 0.32, 0.72), "台鐵廣播", "區間車", 0.8],
	"krt_red": [Color(0.8, 0.81, 0.82), Color(0.89, 0.0, 0.17), "捷運廣播", "紅線", 1.0],
	"krt_orange": [Color(0.8, 0.81, 0.82), Color(0.98, 0.55, 0.1), "捷運廣播", "橘線", 1.0],
}

var player: Player
var sound: Sound
var lines: Array = []       # per service: {svc, xs, zs, ys, ds (PackedFloat64Array), stops}
var stations := {}          # "sid_i" -> Node3D
var trains := {}            # sid -> Metro (detached train)
var cur: Dictionary = {}    # the line of the running train
var car: Metro
var d := 0.0
var v := 0.0
var dir := 1
var at := 0
var state := "idle"
var timer := 0.0
var aboard := false
var _grace := 0   # frames after a teleport when the rider check is skipped
var _scan := 0.0
var _said := ""
var _tunnel: MultiMeshInstance3D
var _tunnel_at := INF
var _mat_plat: StandardMaterial3D
var _mat_wall: StandardMaterial3D

func _ready() -> void:
	_mat_plat = U.mat(Color(0.55, 0.55, 0.53), 0.85, 0.0)
	_mat_wall = U.mat(Color(0.32, 0.33, 0.34), 0.9, 0.0)
	_mat_wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	for sv: Dictionary in TWData.services:
		var line: Array = sv.get("line", [])
		if line.size() < 2:
			continue
		var xs := PackedFloat64Array()
		var zs := PackedFloat64Array()
		var ys := PackedFloat64Array()
		var ds := PackedFloat64Array()
		var acc := 0.0
		for i in line.size():
			var p: Array = line[i]
			if i > 0:
				acc += Vector2(float(p[0]) - xs[i - 1], float(p[1]) - zs[i - 1]).length()
			xs.append(float(p[0]))
			zs.append(float(p[1]))
			ys.append(float(p[2]) if p.size() > 2 else 0.0)
			ds.append(acc)
		lines.append({"svc": sv, "xs": xs, "zs": zs, "ys": ys, "ds": ds, "stops": sv.get("stops", [])})
	_build_tunnel()
	if TWWorld.inst:
		TWWorld.inst.rebased.connect(_on_rebased)

func _on_rebased(dx: float, dz: float) -> void:
	for k: String in stations:
		(stations[k] as Node3D).position -= Vector3(dx, 0, dz)
	_tunnel_at = INF
	if car and state != "idle":
		_place(true)

# ------------------------------------------------------------ line geometry
## Geo pose on a line at distance s: [x, z, y, tangent Vector2].
static func pose(L: Dictionary, s: float) -> Array:
	var ds: PackedFloat64Array = L["ds"]
	var xs: PackedFloat64Array = L["xs"]
	var zs: PackedFloat64Array = L["zs"]
	var ys: PackedFloat64Array = L["ys"]
	var n := ds.size()
	s = clampf(s, 0.0, ds[n - 1])
	var i := ds.bsearch(s) - 1
	i = clampi(i, 0, n - 2)
	var seg := maxf(ds[i + 1] - ds[i], 0.001)
	var t := (s - ds[i]) / seg
	var x := lerpf(xs[i], xs[i + 1], t)
	var z := lerpf(zs[i], zs[i + 1], t)
	var y := lerpf(ys[i], ys[i + 1], t)
	var tg := Vector2(xs[i + 1] - xs[i], zs[i + 1] - zs[i]).normalized()
	return [x, z, y, tg]

static func xform(x: float, z: float, y: float, tg: Vector2) -> Transform3D:
	var b := Basis(Vector3(tg.x, 0, tg.y), Vector3.UP, Vector3(-tg.y, 0, tg.x))
	return Transform3D(b, TWWorld.geo_to_local(x, y, z))

# ------------------------------------------------------------ stations
func _process(dt: float) -> void:
	if player == null or lines.is_empty():
		return
	_scan -= dt
	if _scan <= 0.0:
		_scan = 1.0
		_update_stations()
	_update_tunnel()
	# a train comes in when you wait on a platform
	if state == "idle":
		var st := platform_at(player.global_position)
		if not st.is_empty():
			_call_train(st)

func _update_stations() -> void:
	var px := TWWorld.gx(player.global_position)
	var pz := TWWorld.gz(player.global_position)
	var want := {}
	for li in lines.size():
		var L: Dictionary = lines[li]
		var stops: Array = L["stops"]
		for i in stops.size():
			var p := pose(L, float(stops[i]["d"]))
			if absf(float(p[0]) - px) > NEAR or absf(float(p[1]) - pz) > NEAR:
				continue
			var key := "%d_%d" % [li, i]
			want[key] = true
			if not stations.has(key):
				stations[key] = _build_station(li, i)
	for k: String in stations.keys():
		if not want.has(k):
			(stations[k] as Node).queue_free()
			stations.erase(k)

func _build_station(li: int, i: int) -> Node3D:
	var L: Dictionary = lines[li]
	var sv: Dictionary = L["svc"]
	var stop: Dictionary = L["stops"][i]
	var p := pose(L, float(stop["d"]))
	var root := Node3D.new()
	root.transform = xform(p[0], p[1], p[2], p[3])
	root.set_meta("line", li)
	root.set_meta("stop", i)
	add_child(root)
	var long := 3.0 * (Metro.CAR_L + Metro.CAR_GAP) + 16.0
	var fy := FLOOR
	var body := StaticBody3D.new()
	root.add_child(body)
	var col: Color = LIVERY.get(String(sv["id"]), LIVERY["krt_red"])[1]
	for side: float in [-1.0, 1.0]:
		var zc := side * (Metro.CAR_W * 0.5 + 0.08 + PLAT_W * 0.5)
		_slab(root, body, Vector3(0, fy - 0.5, zc), Vector3(long, 1.0, PLAT_W), _mat_plat)
		# yellow safety line and a canopy
		var ln := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(long, 0.02, 0.25)
		lb.material = U.mat(Color(0.95, 0.78, 0.1), 0.6, 0.0)
		ln.mesh = lb
		ln.position = Vector3(0, fy + 0.01, zc - side * (PLAT_W * 0.5 - 0.6))
		root.add_child(ln)
		var roof := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(long, 0.2, PLAT_W + 1.0)
		rb.material = U.mat(Color(0.42, 0.44, 0.46), 0.5, 0.4)
		roof.mesh = rb
		roof.position = Vector3(0, fy + 4.2, zc)
		root.add_child(roof)
		for k in 2:
			var sign := Label3D.new()
			sign.text = "%s\n%s" % [String(stop["name"]), String(sv["name"])]
			sign.font = UIStyle.font()
			sign.font_size = 96
			sign.pixel_size = 0.006
			sign.modulate = Color.WHITE
			sign.outline_modulate = col.darkened(0.3)
			sign.outline_size = 18
			sign.position = Vector3((k - 0.5) * long * 0.5, fy + 3.2, zc + side * (PLAT_W * 0.5 - 0.2))
			sign.rotation.y = PI if side < 0.0 else 0.0
			root.add_child(sign)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(0.95, 0.97, 1.0)
		lamp.light_energy = 2.0
		lamp.omni_range = 26.0
		lamp.position = Vector3(0, fy + 3.8, zc)
		root.add_child(lamp)
	# an underground station gets a hall around it
	if float(p[2]) < -3.0:
		var hw := Metro.CAR_W * 0.5 + PLAT_W + 1.2
		_slab(root, body, Vector3(0, fy + 5.5, 0), Vector3(long + 20.0, 0.4, hw * 2.0), _mat_wall)
		for side2: float in [-1.0, 1.0]:
			_slab(root, body, Vector3(0, fy + 2.5, side2 * hw), Vector3(long + 20.0, 6.0, 0.4), _mat_wall)
	# street entrance: a lit sign; walking into it takes you down or up to the platform
	var ent := Node3D.new()
	ent.name = "entrance"
	var tg: Vector2 = p[3]
	var nrm := Vector2(-tg.y, tg.x)
	var gy := 0.0
	var ex := float(p[0]) + nrm.x * 14.0
	var ez := float(p[1]) + nrm.y * 14.0
	ent.position = root.to_local(TWWorld.geo_to_local(ex, gy, ez))
	root.add_child(ent)
	var post := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.5, 3.0, 0.5)
	pb.material = U.emissive(col, 2.5)
	post.mesh = pb
	post.position = Vector3(0, 1.5, 0)
	ent.add_child(post)
	var el := Label3D.new()
	el.text = "%s站\n進站" % String(stop["name"])
	el.font = UIStyle.font()
	el.font_size = 110
	el.pixel_size = 0.006
	el.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	el.outline_size = 20
	el.outline_modulate = col.darkened(0.4)
	el.position = Vector3(0, 3.8, 0)
	ent.add_child(el)
	return root

func _slab(root: Node3D, body: StaticBody3D, c: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	mi.mesh = bm
	mi.position = c
	root.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = c
	body.add_child(cs)

## The station whose platform p stands on, or {}.
func platform_at(p: Vector3) -> Dictionary:
	for k: String in stations:
		var st: Node3D = stations[k]
		var lp := st.to_local(p)
		var long := 3.0 * (Metro.CAR_L + Metro.CAR_GAP) + 16.0
		if absf(lp.x) < long * 0.5 and absf(lp.z) > Metro.CAR_W * 0.5 and absf(lp.z) < Metro.CAR_W * 0.5 + PLAT_W + 0.4 and lp.y > FLOOR - 0.6 and lp.y < FLOOR + 3.0:
			return {"node": st, "line": st.get_meta("line"), "stop": st.get_meta("stop"), "side": signf(lp.z)}
	return {}

## The station entrance p stands at, or {}.
func entrance_at(p: Vector3) -> Dictionary:
	for k: String in stations:
		var st: Node3D = stations[k]
		var e: Node3D = st.get_node("entrance")
		if Vector2(e.global_position.x - p.x, e.global_position.z - p.z).length() < 3.5 and absf(p.y - e.global_position.y) < 3.0:
			return {"node": st, "line": st.get_meta("line"), "stop": st.get_meta("stop")}
	return {}

## Down (or up) to the platform from the street.
func go_in(e: Dictionary) -> void:
	var st: Node3D = e["node"]
	player.global_position = st.to_global(Vector3(-6.0, FLOOR + 0.1, Metro.CAR_W * 0.5 + PLAT_W * 0.5))
	var f := st.global_transform.basis.x
	player.yaw = atan2(-f.x, -f.z)
	var L: Dictionary = lines[int(e["line"])]
	_speak(L, "歡迎搭乘%s，列車即將進站。" % String(L["svc"]["name"]))

func go_out(pl: Dictionary) -> void:
	var st: Node3D = pl["node"]
	var e: Node3D = st.get_node("entrance")
	player.global_position = e.global_position + Vector3(0, 0.3, 0) + st.global_transform.basis.z * 2.0
	var f := st.global_transform.basis.x
	player.yaw = atan2(-f.x, -f.z)

# ------------------------------------------------------------ trains
func _train_for(L: Dictionary) -> Metro:
	var sid := String(L["svc"]["id"])
	if trains.has(sid):
		return trains[sid]
	var lv: Array = LIVERY.get(sid, LIVERY["krt_red"])
	var m := Metro.new()
	m.detached = true
	m.player = player
	m.sound = sound
	m.body_col = lv[0]
	m.stripe_col = lv[1]
	m.vmax = float(L["svc"].get("vmax", 22.0))
	add_child(m)
	var names: Array = []
	for st: Dictionary in L["stops"]:
		names.append(st["name"])
	if m.strip:
		m.strip.names = names
		m.strip.line_name = String(L["svc"]["name"])
		m.strip.col = lv[1]
	m.train.visible = false
	trains[sid] = m
	return m

func _call_train(st: Dictionary) -> void:
	var L: Dictionary = lines[int(st["line"])]
	var stops: Array = L["stops"]
	var i := int(st["stop"])
	cur = L
	if car and car != _train_for(L):
		car.train.visible = false
	car = _train_for(L)
	at = i
	# head for the farther end of the line
	dir = 1 if i < stops.size() - 1 and (i == 0 or float(stops[stops.size() - 1]["d"]) - float(stops[i]["d"]) > float(stops[i]["d"])) else -1
	d = float(stops[i]["d"]) - dir * 650.0
	v = car.vmax * 0.6
	state = "arrive"
	car.train.visible = true
	car.doors_open = 0.0
	_place(true)
	_speak(L, "列車即將進站，請站在黃線後方候車。")

func _physics_process(dt: float) -> void:
	if car == null or state == "idle":
		return
	var stops: Array = cur["stops"]
	var acc := float(LIVERY.get(String(cur["svc"]["id"]), LIVERY["krt_red"])[4])
	match state:
		"arrive", "run":
			var target := float(stops[at]["d"])
			var rem := (target - d) * dir
			var brake := v * v / (2.0 * acc)
			if rem <= brake + 0.05:
				v = maxf(0.0, v - v * v / (2.0 * maxf(rem, 0.01)) * dt)
			else:
				v = minf(car.vmax, v + acc * dt)
			d += v * dir * dt
			if state == "run" and rem < 1800.0 and _said != "near%d" % at:
				_said = "near%d" % at
				_announce_near()
			if rem <= 0.02 or (v <= 0.01 and rem < 1.5):
				d = target
				v = 0.0
				state = "dwell"
				timer = 28.0
				_announce_arrive()
		"dwell":
			timer -= dt
			car.doors_open = move_toward(car.doors_open, 1.0, dt / 1.8)
			if timer < 4.0 and timer + dt >= 4.0:
				_speak(cur, "車門即將關閉，請勿強行上下車。")
				if sound and _player_near():
					sound.play2d("door_chime", -4.0)
			if timer < 3.0:
				car.doors_open = move_toward(car.doors_open, 0.0, dt / 1.2 + dt / 1.8)
			if timer <= 0.0 and car.doors_open <= 0.0:
				var nxt := at + dir
				if nxt < 0 or nxt >= stops.size():
					dir = -dir
					nxt = at + dir
				aboard = car.is_inside(player.global_position)
				if not aboard and not _player_near():
					_stop()
					return
				at = nxt
				state = "run"
				_announce_depart()
	car.v = v
	_place(false)
	if _grace > 0:
		_grace -= 1
	else:
		aboard = car.is_inside(player.global_position)
	if TWWorld.inst:
		TWWorld.inst.ride_lock = aboard and state != "dwell"
	if car.strip:
		car.strip.at = at
		car.strip.dir = dir
		car.strip.running = state == "run"
	# a train you are not on goes away once it is far off
	if not aboard and state == "run" and not _player_near(1500.0):
		_stop()

func _stop() -> void:
	state = "idle"
	if car:
		car.train.visible = false
		car.v = 0.0
	if TWWorld.inst:
		TWWorld.inst.ride_lock = false

func _player_near(r := 120.0) -> bool:
	return car != null and player.global_position.distance_to(car.train.global_position) < r

func _place(teleport: bool) -> void:
	var p := pose(cur, d)
	var xf := xform(p[0], p[1], float(p[2]) + FLOOR, p[3])
	if teleport:
		car.train.sync_to_physics = false
		car.train.global_transform = xf
		PhysicsServer3D.body_set_state(car.train.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		car.train.set_deferred("sync_to_physics", true)
		_grace = 10
	else:
		car.train.global_transform = xf

## Jump to just before the next stop (keeps you where you were inside the train).
func skip_ahead() -> void:
	if state != "run" or car == null:
		return
	var stops: Array = cur["stops"]
	var target := float(stops[at]["d"])
	var lead := v * v / (2.0 * float(LIVERY.get(String(cur["svc"]["id"]), LIVERY["krt_red"])[4])) + 250.0
	if (target - d) * dir <= lead:
		return
	var before := car.train.global_transform
	var rel := before.affine_inverse() * player.global_position
	d = target - dir * lead
	var p := pose(cur, d)
	# move the world origin to the new spot first so the numbers stay small
	if TWWorld.inst:
		TWWorld.inst.ride_lock = false
		var lp := TWWorld.geo_to_local(p[0], 0.0, p[1])
		TWWorld.inst.rebase(snappedf(lp.x, 512.0), snappedf(lp.z, 512.0))
	_place(true)
	# move the rider with the train in the same frame, or the train thinks it has left you behind
	if player.seat == null:
		player.global_position = car.train.global_transform * rel
	else:
		player.global_position = player.seat.global_position
	aboard = true
	if TWWorld.inst:
		TWWorld.inst.build_all_now()
		TWWorld.inst.ride_lock = true
	_tunnel_at = INF

func nearest_seat(p: Vector3) -> Marker3D:
	if car == null or state == "idle":
		return null
	return car.nearest_seat(p)

# ------------------------------------------------------------ tunnels
func _build_tunnel() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 3.2
	var h := 5.6
	var L := 10.0
	var quads := [
		[Vector3(-L * 0.5, -1.2, -hw), Vector3(L * 0.5, -1.2, -hw), Vector3(L * 0.5, h, -hw), Vector3(-L * 0.5, h, -hw)],
		[Vector3(-L * 0.5, -1.2, hw), Vector3(-L * 0.5, h, hw), Vector3(L * 0.5, h, hw), Vector3(L * 0.5, -1.2, hw)],
		[Vector3(-L * 0.5, h, -hw), Vector3(L * 0.5, h, -hw), Vector3(L * 0.5, h, hw), Vector3(-L * 0.5, h, hw)],
	]
	for q: Array in quads:
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[idx])
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat_wall)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	_tunnel = MultiMeshInstance3D.new()
	_tunnel.multimesh = mm
	add_child(_tunnel)

func _update_tunnel() -> void:
	var mm := _tunnel.multimesh
	if car == null or state == "idle" or not car.train.visible:
		mm.instance_count = 0
		return
	if absf(d - _tunnel_at) < 40.0:
		return
	_tunnel_at = d
	var xs: Array[Transform3D] = []
	var s := d - 400.0
	while s < d + 400.0:
		var p := pose(cur, s)
		if float(p[2]) < -3.0:
			var stops: Array = cur["stops"]
			var in_station := false
			for st: Dictionary in stops:
				if absf(float(st["d"]) - s) < 60.0:
					in_station = true
					break
			if not in_station:
				xs.append(xform(p[0], p[1], float(p[2]) + FLOOR, p[3]))
		s += 10.0
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])

# ------------------------------------------------------------ announcements
func _speak(L: Dictionary, t: String) -> void:
	var who: String = LIVERY.get(String(L["svc"]["id"]), LIVERY["krt_red"])[2]
	announce.emit(t)
	Voice.speak(who, t, false)

func _stop_name(i: int) -> String:
	var stops: Array = cur["stops"]
	return String(stops[clampi(i, 0, stops.size() - 1)]["name"])

func _end_name() -> String:
	var stops: Array = cur["stops"]
	return String(stops[stops.size() - 1 if dir > 0 else 0]["name"])

func _kind() -> int:
	return int(cur["svc"].get("kind", 2))

func _announce_depart() -> void:
	if not aboard:
		return
	match _kind():
		1:
			_speak(cur, "各位旅客您好，歡迎搭乘台灣高鐵，本列車開往%s，下一站%s。" % [_end_name(), _stop_name(at)])
		0:
			_speak(cur, "旅客您好，本列車開往%s，下一站%s。" % [_end_name(), _stop_name(at)])
		_:
			_speak(cur, "下一站，%s。本列車開往%s。" % [_stop_name(at), _end_name()])

func _announce_near() -> void:
	if not aboard:
		return
	match _kind():
		1:
			_speak(cur, "列車即將抵達%s站，要在%s站下車的旅客，請準備下車。" % [_stop_name(at), _stop_name(at)])
		0:
			_speak(cur, "%s站快到了，要下車的旅客請準備，下車時請注意月台間隙。" % _stop_name(at))
		_:
			pass

func _announce_arrive() -> void:
	if not aboard and not _player_near():
		return
	var last := at == 0 or at == (cur["stops"] as Array).size() - 1
	match _kind():
		1:
			_speak(cur, "%s站到了。%s" % [_stop_name(at), "本列車終點站到了，請全部旅客下車，謝謝搭乘。" if last else "下車時請注意月台間隙。"])
		0:
			_speak(cur, "%s站到了。%s" % [_stop_name(at), "本站為終點站，請旅客全部下車。" if last else "下車的旅客請注意自己的行李。"])
		_:
			_speak(cur, "%s到了，下車請注意月台間隙。%s" % [_stop_name(at), "本站是終點站，請全部乘客下車。" if last else ""])
