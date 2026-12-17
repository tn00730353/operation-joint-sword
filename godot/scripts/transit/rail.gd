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
var khh: KHHStation = null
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
var _mat_uwall: Material = null
var _mat_strip: Material = null
var _mat_wall: StandardMaterial3D
var side := 1.0             # the track the running train is on: +1 or -1 across the line
var _exits := {}            # station name -> [{ref, x, z}] in game metres, from OpenStreetMap
var _holes_key := ""

## Platform layout of underground metro stations where it is not an island platform.
const SIDE_PLATFORMS := {"krt_orange:美麗島": true}
## Concourse floor (world y) and rail height for stations that sit deeper than usual.
const DEPTHS := {"krt_orange:美麗島": [-11.0, -18.0], "krt_red:美麗島": [-11.0, -27.5]}
## 美麗島: the round hall under the roundabout belongs to the Red line station. Exits 1 to 4 open into
## it; 9 to 11 into the Red line's north concourse; 5 to 8 into the Orange line concourse to the east.
const FORMOSA_C := Vector2(-618.3, -2788.0)
const FORMOSA_R := 26.0
const SPLIT_EXITS := {"krt_red:美麗島": ["1", "2", "3", "4", "9", "10", "11"], "krt_orange:美麗島": ["5", "6", "7", "8"]}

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
	_load_exits()
	for L: Dictionary in lines:
		_match_platforms(L)
		_set_depths(L)
		L["offs"] = _offsets(L)
	_build_tunnel()
	if TWWorld.inst:
		TWWorld.inst.rebased.connect(_on_rebased)

func _load_exits() -> void:
	var path := "res://data/station_detail.json"
	if not FileAccess.file_exists(path):
		return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(j) == TYPE_DICTIONARY:
		_exits = j

func _detail(name: String) -> Dictionary:
	var d: Dictionary = _exits[name] if _exits.has(name) else _exits.get(name.replace("臺", "台").trim_suffix("站"), {})
	# the metro stop named after a railway station (高雄車站) has no exits of its own in the map;
	# it shares the station's, so borrow those
	if name.ends_with("車站") and (d.is_empty() or (d.get("exits", []) as Array).is_empty()):
		var alt: Dictionary = _exits.get(name.trim_suffix("車站"), {})
		if not (alt.get("exits", []) as Array).is_empty():
			d = d.duplicate()
			d["exits"] = alt["exits"]
	return d

## Moves each metro stop onto its mapped platform and reads the platform's shape: one mapped platform
## along the track is an island, two are side platforms; their length, width and gap set the station.
func _match_platforms(L: Dictionary) -> void:
	if int(L["svc"].get("kind", 0)) != 2:
		return
	var stops: Array = L["stops"]
	for i in stops.size():
		var stop: Dictionary = stops[i]
		var det := _detail(String(stop["name"]))
		var sd := float(stop["d"])
		var hits: Array = []
		for pl: Dictionary in det.get("platforms", []):
			var pts: Array = pl["pts"]
			var c := Vector2.ZERO
			for q: Array in pts:
				c += Vector2(float(q[0]), float(q[1]))
			c /= pts.size()
			# long axis: the two points farthest apart
			var a := Vector2.ZERO
			var b := Vector2.ZERO
			var best := 0.0
			for q1: Array in pts:
				for q2: Array in pts:
					var v1 := Vector2(float(q1[0]), float(q1[1]))
					var v2 := Vector2(float(q2[0]), float(q2[1]))
					if v1.distance_squared_to(v2) > best:
						best = v1.distance_squared_to(v2)
						a = v1
						b = v2
			var ax := (b - a).normalized()
			var plen := sqrt(best)
			# nearest point of the line within 400 m of the stop
			var bs := sd
			var bd := INF
			var s := sd - 400.0
			while s <= sd + 400.0:
				var p := pose(L, s)
				var dd := Vector2(float(p[0]) - c.x, float(p[1]) - c.y).length()
				if dd < bd:
					bd = dd
					bs = s
				s += 4.0
			var tg: Vector2 = pose(L, bs)[3]
			if bd > 25.0 or absf(ax.dot(tg)) < 0.9 or plen < 50.0:
				continue
			var nrm := Vector2(-tg.y, tg.x)
			var w := 0.0
			for q: Array in pts:
				w = maxf(w, absf((Vector2(float(q[0]), float(q[1])) - c).dot(nrm)) * 2.0)
			var pp := pose(L, bs)
			hits.append({"s": bs, "len": plen, "w": minf(w, 14.0), "off": (c - Vector2(float(pp[0]), float(pp[1]))).dot(nrm)})
		if hits.is_empty():
			continue
		var ms := 0.0
		for h: Dictionary in hits:
			ms += float(h["s"])
		ms /= hits.size()
		# refine along the track so a 5 m sampling step does not shift the station
		stop["d"] = ms
		var info := {"kind": "island", "len": float(hits[0]["len"]), "w": float(hits[0]["w"]), "gap": 0.0}
		if hits.size() >= 2:
			hits.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["off"]) < float(q["off"]))
			var lo: Dictionary = hits[0]
			var hi: Dictionary = hits[hits.size() - 1]
			info["kind"] = "side"
			info["w"] = (float(lo["w"]) + float(hi["w"])) * 0.5
			info["len"] = maxf(float(lo["len"]), float(hi["len"]))
			info["gap"] = (float(hi["off"]) - float(hi["w"]) * 0.5) - (float(lo["off"]) + float(lo["w"]) * 0.5)
		stop["plat"] = info

## Whether stop i of line L is an underground metro station built to walk through.
func walkable(L: Dictionary, i: int) -> bool:
	var stop: Dictionary = L["stops"][i]
	return int(L["svc"].get("kind", 0)) == 2 and float(pose(L, float(stop["d"]))[2]) < -3.0

func _kind_of(L: Dictionary, i: int) -> String:
	if SIDE_PLATFORMS.has(_key(L, i)):
		return "side"
	return String(((L["stops"][i]) as Dictionary).get("plat", {}).get("kind", "island"))

func _key(L: Dictionary, i: int) -> String:
	return "%s:%s" % [String(L["svc"]["id"]), String(L["stops"][i]["name"])]

## Deeper stations: lower the line smoothly within 400 m of them.
func _set_depths(L: Dictionary) -> void:
	var stops: Array = L["stops"]
	for i in stops.size():
		var k := _key(L, i)
		if not DEPTHS.has(k):
			continue
		var want: float = DEPTHS[k][1]
		var sd := float(stops[i]["d"])
		var ds: PackedFloat64Array = L["ds"]
		var ys: PackedFloat64Array = L["ys"]
		var base := float(pose(L, sd)[2])
		for j in ds.size():
			var dd := absf(ds[j] - sd)
			if dd < 400.0:
				var t := smoothstep(400.0, 120.0, dd)
				ys[j] = lerpf(ys[j], want, t) if absf(ys[j] - base) < 0.5 else ys[j]
		L["ys"] = ys

## Track offsets from the line centre: island platforms push the two tracks apart.
func _offsets(L: Dictionary) -> Array:
	var out: Array = []
	if int(L["svc"].get("kind", 0)) != 2:
		return out
	var stops: Array = L["stops"]
	for i in stops.size():
		var o := 0.0
		if walkable(L, i):
			var pi: Dictionary = (stops[i] as Dictionary).get("plat", {})
			o = StationUnder.track_offset(_kind_of(L, i), float(pi.get("w", 9.0)), float(pi.get("gap", 0.0)))
		out.append([float(stops[i]["d"]), o])
	return out

## How far the running train sits off the line centre at distance s.
static func lateral(L: Dictionary, s: float) -> float:
	var offs: Array = L.get("offs", [])
	if offs.is_empty():
		return 0.0
	var hold := 70.0
	if s <= float(offs[0][0]):
		return float(offs[0][1]) * smoothstep(float(offs[0][0]) - 500.0, float(offs[0][0]) - hold, s)
	for i in offs.size() - 1:
		var a: float = offs[i][0]
		var b: float = offs[i + 1][0]
		if s >= a and s <= b:
			var t := clampf((s - a - hold) / maxf(1.0, b - a - hold * 2.0), 0.0, 1.0)
			return lerpf(float(offs[i][1]), float(offs[i + 1][1]), smoothstep(0.0, 1.0, t))
	var last: Array = offs[offs.size() - 1]
	return float(last[1]) * smoothstep(float(last[0]) + 500.0, float(last[0]) + hold, s)

func _on_rebased(dx: float, dz: float) -> void:
	for k: String in stations:
		(stations[k] as Node3D).position -= Vector3(dx, 0, dz)
	if khh:
		khh.position -= Vector3(dx, 0, dz)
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
	_ground_toggle()
	# a train comes in when you wait on a platform
	if state == "idle":
		var st := platform_at(player.global_position)
		if not st.is_empty():
			_call_train(st)

## Inside an exit's stair well the street slab must not hold you up.
func _ground_toggle() -> void:
	var inside := false
	var pp := player.global_position
	for k: String in stations:
		var st := stations[k] as StationUnder
		if st == null:
			continue
		var lp := st.to_local(pp)
		for h: Array in st.holes:
			var c: Vector2 = h[0]
			var hs: Vector2 = h[1]
			if absf(lp.x - c.x) < hs.x and absf(lp.z - c.y) < hs.y:
				inside = true
		if inside:
			break
	var m := 1 if inside else 1 | TWWorld.GROUND_LAYER
	if player.collision_mask != m:
		player.collision_mask = m
		player.arm.collision_mask = m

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
				stations[key] = _build_under(li, i) if walkable(L, i) else _build_station(li, i)
	for k: String in stations.keys():
		if not want.has(k):
			(stations[k] as Node).queue_free()
			stations.erase(k)
	# the hand-built 高雄車站 above ground
	if KHHStation.near(px, pz, NEAR):
		if khh == null:
			khh = KHHStation.new()
			khh.name = "KHHStation"
			khh.player = player
			add_child(khh)
			khh.position = TWWorld.geo_to_local(KHHStation.CENTRE.x, 0, KHHStation.CENTRE.y)
			khh.rotation.y = KHHStation.YAW
	elif khh:
		khh.queue_free()
		khh = null
	_push_holes()

## Hands the open stair wells of the nearest station exits to the ground, so it is not drawn there.
func _push_holes() -> void:
	if TWWorld.inst == null:
		return
	var all: Array = []
	for k: String in stations:
		var st := stations[k] as StationUnder
		if st == null:
			continue
		for h: Array in st.holes:
			var c: Vector2 = h[0]
			var g := st.to_global(Vector3(c.x, 0, c.y))
			# each hole carries its own turn in the station's frame (the round hall's exits run out radially)
			var ang := -(st.global_rotation.y + (float(h[2]) if h.size() > 2 else 0.0))
			all.append([Vector2(g.x, g.z), h[1], ang, g.distance_squared_to(player.global_position)])
	all.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) < float(b[3]))
	var key := ""
	for h: Array in all.slice(0, 8):
		key += "%.1f,%.1f;" % [(h[0] as Vector2).x, (h[0] as Vector2).y]
	if key != _holes_key:
		_holes_key = key
		TWWorld.inst.set_holes(all.slice(0, 8))

func _build_under(li: int, i: int) -> Node3D:
	var L: Dictionary = lines[li]
	var sv: Dictionary = L["svc"]
	var stop: Dictionary = L["stops"][i]
	var p := pose(L, float(stop["d"]))
	var st := StationUnder.new()
	st.transform = xform(p[0], p[1], p[2], p[3])
	st.set_meta("line", li)
	st.set_meta("stop", i)
	add_child(st)
	var k := _key(L, i)
	var sid := String(sv["id"])
	var lv: Array = LIVERY.get(sid, LIVERY["krt_red"])
	var stops: Array = L["stops"]
	var conc := -6.5
	if DEPTHS.has(k):
		conc = float(DEPTHS[k][0])
	# exits within 160 m, in the station's own frame
	var ex: Array = []
	var nm := String(stop["name"])
	for e: Dictionary in _detail(nm).get("exits", []):
		var lp := st.to_local(TWWorld.geo_to_local(float(e["x"]), 0.0, float(e["z"])))
		if Vector2(lp.x, lp.z).length() < 160.0:
			ex.append({"ref": e.get("ref", ""), "x": lp.x, "z": lp.z})
	if ex.is_empty():
		# no mapped exits: one on each street corner beyond the station ends
		ex = [{"ref": "1", "x": 66.0, "z": 15.0}, {"ref": "2", "x": 66.0, "z": -15.0}, {"ref": "3", "x": -66.0, "z": -15.0}, {"ref": "4", "x": -66.0, "z": 15.0}]
	var pi: Dictionary = stop.get("plat", {})
	if SPLIT_EXITS.has(k):
		var keep: Array = SPLIT_EXITS[k]
		ex = ex.filter(func(e: Dictionary) -> bool: return String(e["ref"]) in keep)
	var spec := {"name": nm, "en": String(_detail(nm).get("en", "")), "kind": _kind_of(L, i),
		"plat_l": float(pi.get("len", 84.0)), "plat_w": float(pi.get("w", 9.0 if _kind_of(L, i) == "island" else 5.0)),
		"o": StationUnder.track_offset(_kind_of(L, i), float(pi.get("w", 9.0)), float(pi.get("gap", 0.0))),
		"color": lv[1], "color_name": "orange" if sid == "krt_orange" else "red", "yt": float(p[2]), "conc": conc,
		"exits": ex, "ends": [String(stops[stops.size() - 1]["name"]), String(stops[0]["name"])]}
	if k == "krt_red:美麗島" or k == "krt_orange:美麗島":
		_formosa(spec, k, st)
	st.build(spec, player)
	return st

## The 美麗島 layout in a station's own frame.
func _formosa(spec: Dictionary, k: String, st: Node3D) -> void:
	var c3 := st.to_local(TWWorld.geo_to_local(FORMOSA_C.x, 0.0, FORMOSA_C.y))
	var C := Vector2(c3.x, c3.z)
	if k == "krt_red:美麗島":
		var ex: Array = spec["exits"]
		for e: Dictionary in ex:
			e["hall"] = String(e["ref"]) in ["1", "2", "3", "4"]
		# wells either side of the Orange line, which crosses above the platform under the hall
		spec["wells"] = [[-1.0, -1.0], [19.0, 1.0]]
		spec["ceil"] = FLOOR + 5.0
		spec["conc_x"] = [C.x + FORMOSA_R - 1.0, 165.0]
		spec["gates_x"] = []
		spec["ghosts"] = [[C.x + FORMOSA_R - 6.0, C.x + FORMOSA_R - 1.0, -10.0, 10.0, 4.0]]
		var bands: Array = []
		for L2: Dictionary in lines:
			if String(L2["svc"]["id"]) != "krt_orange":
				continue
			for s2: Dictionary in L2["stops"]:
				if String(s2["name"]) != "美麗島":
					continue
				var p2 := pose(L2, float(s2["d"]))
				var o3 := st.to_local(TWWorld.geo_to_local(float(p2[0]), 0.0, float(p2[1])))
				var tg: Vector2 = p2[3]
				var d3 := st.global_transform.basis.inverse() * Vector3(tg.x, 0, tg.y)
				var d2 := Vector2(d3.x, d3.z).normalized()
				var o2 := Vector2(o3.x, o3.z)
				# point the band away from the hall, toward the Orange concourse
				if (o2 - C).dot(d2) < 0.0:
					d2 = -d2
				var proj := o2 + d2 * (C - o2).dot(d2)
				var pi2: Dictionary = s2.get("plat", {})
				var off := StationUnder.track_offset("side", 5.0, float(pi2.get("gap", 0.0)))
				var hw2 := off + Metro.CAR_W * 0.5 + 0.12 + clampf(float(pi2.get("w", 5.0)), 4.0, 8.0)
				bands.append([proj, d2, hw2 + 2.0, 4.0])
		spec["hall"] = {"c": C, "r": FORMOSA_R, "dome_r": 15.0, "dome_h": 3.5, "gaps": [], "bands": bands, "name_at": atan2(-1.0, 0.0)}
	else:
		# the Orange concourse runs from the hall's east side past exits 5 to 8
		var x0 := C.x + FORMOSA_R - 1.5
		spec["conc_x"] = [x0, 130.0]
		spec["ghosts"] = [[x0 - 5.0, x0, -20.0, 20.0, 4.0]]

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
		if _mat_uwall == null:
			_mat_uwall = StationKit.mat("wall")
			_mat_strip = U.emissive(Color(0.95, 0.97, 1.0), 2.2)
		_slab(root, body, Vector3(0, fy + 5.5, 0), Vector3(long + 20.0, 0.4, hw * 2.0), _mat_wall)
		for side2: float in [-1.0, 1.0]:
			_slab(root, body, Vector3(0, fy + 2.5, side2 * hw), Vector3(long + 20.0, 6.0, 0.4), _mat_uwall)
			# a strip light down each platform and lamps along it, and the station's name on the wall
			var zc2 := side2 * (Metro.CAR_W * 0.5 + 0.08 + PLAT_W * 0.5)
			var sm := MeshInstance3D.new()
			var sbm := BoxMesh.new()
			sbm.size = Vector3(long, 0.08, 0.3)
			sbm.material = _mat_strip
			sm.mesh = sbm
			sm.position = Vector3(0, fy + 4.05, zc2)
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(sm)
			for q in 3:
				var lx := (q - 1) * long * 0.33
				var lmp := OmniLight3D.new()
				lmp.light_color = Color(0.95, 0.97, 1.0)
				lmp.light_energy = 1.3
				lmp.omni_range = 16.0
				lmp.position = Vector3(lx, fy + 3.6, zc2)
				root.add_child(lmp)
			for q in 2:
				var nb := MeshInstance3D.new()
				var nbm := BoxMesh.new()
				nbm.size = Vector3(5.0, 1.1, 0.06)
				nbm.material = U.mat(col.darkened(0.15), 0.5, 0.0)
				nb.mesh = nbm
				nb.position = Vector3((q - 0.5) * long * 0.6, fy + 2.4, side2 * (hw - 0.24))
				root.add_child(nb)
				var nl := Label3D.new()
				nl.text = String(stop["name"])
				nl.font = UIStyle.font()
				nl.font_size = 160
				nl.pixel_size = 0.005
				nl.position = nb.position + Vector3(0, 0, -side2 * 0.05)
				nl.rotation.y = 0.0 if side2 < 0.0 else PI
				root.add_child(nl)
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
		if st is StationUnder:
			var sd := (st as StationUnder).platform_side(lp)
			if sd != 0.0:
				return {"node": st, "line": st.get_meta("line"), "stop": st.get_meta("stop"), "side": sd}
			continue
		var long := 3.0 * (Metro.CAR_L + Metro.CAR_GAP) + 16.0
		if absf(lp.x) < long * 0.5 and absf(lp.z) > Metro.CAR_W * 0.5 and absf(lp.z) < Metro.CAR_W * 0.5 + PLAT_W + 0.4 and lp.y > FLOOR - 0.6 and lp.y < FLOOR + 3.0:
			return {"node": st, "line": st.get_meta("line"), "stop": st.get_meta("stop"), "side": signf(lp.z)}
	return {}

## The station entrance p stands at, or {}.
func entrance_at(p: Vector3) -> Dictionary:
	for k: String in stations:
		var st: Node3D = stations[k]
		if not st.has_node("entrance"):
			continue
		var e: Node3D = st.get_node("entrance")
		if Vector2(e.global_position.x - p.x, e.global_position.z - p.z).length() < 3.5 and absf(p.y - e.global_position.y) < 3.0:
			return {"node": st, "line": st.get_meta("line"), "stop": st.get_meta("stop")}
	# the lifts behind the gates in 高雄車站's halls go down to the TRA platforms
	if khh and is_instance_valid(khh):
		var L := khh.lift_at(p)
		if not L.is_empty():
			var st := _station_of(String(L["sid"]), "高雄")
			if st:
				return {"node": st, "line": st.get_meta("line"), "stop": st.get_meta("stop"), "lift": L}
	return {}

## The built station of service sid at the stop called name, or null.
func _station_of(sid: String, name: String) -> Node3D:
	for k: String in stations:
		var st: Node3D = stations[k]
		var L: Dictionary = lines[int(st.get_meta("line"))]
		if String(L["svc"]["id"]) == sid and String(L["stops"][int(st.get_meta("stop"))]["name"]) == name:
			return st
	return null

## Down (or up) to the platform from the street.
func go_in(e: Dictionary) -> void:
	var st: Node3D = e["node"]
	var pz := Metro.CAR_W * 0.5 + PLAT_W * 0.5
	if st is StationUnder:
		var su := st as StationUnder
		pz = 2.0 if su.kind == "island" else su.o + Metro.CAR_W * 0.5 + 0.12 + su.SIDE_W * 0.5
	player.global_position = st.to_global(Vector3(-6.0, FLOOR + 0.1, pz))
	var f := st.global_transform.basis.x
	player.yaw = atan2(-f.x, -f.z)
	var L: Dictionary = lines[int(e["line"])]
	_speak(L, "歡迎搭乘%s，列車即將進站。" % String(L["svc"]["name"]))

func go_out(pl: Dictionary) -> void:
	var st: Node3D = pl["node"]
	if st is StationUnder:
		# walk-through stations: up to the street at the nearest exit
		var su := st as StationUnder
		if su.exits.is_empty():
			return
		var best: Dictionary = su.exits[0]
		for e2: Dictionary in su.exits:
			if su.to_global(e2["top"]).distance_to(player.global_position) < su.to_global(best["top"]).distance_to(player.global_position):
				best = e2
		var dv: Vector3 = best["dir"]
		player.global_position = su.to_global((best["top"] as Vector3) - dv * 3.0 + Vector3(0, 0.2, 0))
		var f := su.global_transform.basis * (-dv)
		player.yaw = atan2(-f.x, -f.z)
		return
	# up the lift into 高雄車站's hall
	if khh and is_instance_valid(khh) and not khh.lifts.is_empty():
		var L: Dictionary = lines[int(pl["line"])]
		if String(L["stops"][int(pl["stop"])]["name"]) == "高雄":
			var best: Dictionary = khh.lifts[0]
			for l2: Dictionary in khh.lifts:
				if String(l2["sid"]) == String(L["svc"]["id"]):
					best = l2
			player.global_position = khh.to_global(best["out"])
			var fy: float = float(best["yaw"]) + khh.global_rotation.y
			var fw := Vector3(sin(fy), 0, cos(fy))
			player.yaw = atan2(-fw.x, -fw.z)
			return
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
	side = 1.0
	if (st["node"] as Node) is StationUnder:
		# each platform face has its own track and direction, like the real thing
		side = float(st["side"])
		dir = 1 if side > 0.0 else -1
		if (dir > 0 and i >= stops.size() - 1) or (dir < 0 and i <= 0):
			dir = -dir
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
	_psd()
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

## Platform screen doors follow the train's doors at the station it stands in.
func _psd() -> void:
	for k: String in stations:
		var st := stations[k] as StationUnder
		if st == null:
			continue
		var here: bool = state == "dwell" and lines[int(st.get_meta("line"))] == cur and int(st.get_meta("stop")) == at
		st.set_doors(side, car.doors_open if here else 0.0)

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
	xf.origin += xf.basis.z * (side * lateral(cur, d))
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
				if absf(float(st["d"]) - s) < 66.0:
					in_station = true
					break
			if not in_station:
				var tx := xform(p[0], p[1], float(p[2]) + FLOOR, p[3])
				tx.origin += tx.basis.z * (side * lateral(cur, s))
				xs.append(tx)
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
