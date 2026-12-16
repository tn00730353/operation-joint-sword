class_name TWData
extends RefCounted
## Reads the Taiwan map data made from OpenStreetMap (see ci/osm_tiles.py).
## Coordinates are metres from KRT Shihjia station, +x east and +z south, kept as 64-bit floats here.

const DIR := "res://data/tw/"
static var meta: Dictionary = {}
static var tile_set: Dictionary = {}
static var services: Array = []
static var overview: Array = []   # [kind, class, PackedFloat64Array xs, PackedFloat64Array zs]
static var places: Array = []
static var _loaded := false
static var available := false

static func init() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(DIR + "meta.json"):
		return
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "meta.json"))
	if typeof(m) != TYPE_DICTIONARY:
		return
	meta = m
	for t: Array in meta.get("tiles", []):
		tile_set[Vector2i(int(t[0]), int(t[1]))] = true
	places = meta.get("places", [])
	var sv: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "services.json"))
	if typeof(sv) == TYPE_DICTIONARY:
		services = sv.get("services", [])
	available = not tile_set.is_empty()

static func tile_size() -> float:
	return float(meta.get("tile", 2048.0))

static func has_tile(k: Vector2i) -> bool:
	return tile_set.has(k)

static func tile_of(x: float, z: float) -> Vector2i:
	var t := tile_size()
	return Vector2i(floori(x / t), floori(z / t))

static func tile_center(k: Vector2i) -> Vector2:
	# only used for small offsets; keep the big numbers in float elsewhere
	var t := tile_size()
	return Vector2((k.x + 0.5) * t, (k.y + 0.5) * t)

## Parsed tile: {"mask": PackedByteArray, "roads": [...], "rails": [...], "blds": [...], "stations": [...]}
## Each point list is a PackedVector2Array relative to the tile centre (small numbers, safe in float32).
static func load_tile(k: Vector2i) -> Dictionary:
	var path := DIR + "t_%d_%d.bin" % [k.x, k.y]
	if not FileAccess.file_exists(path):
		return {}
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 20 or b.slice(0, 4).get_string_from_ascii() != "TWT1":
		return {}
	var q := float(meta.get("q", 4.0))
	var inv := 1.0 / q
	var o := 4
	var nr := b.decode_u32(o)
	var nl := b.decode_u32(o + 4)
	var nb := b.decode_u32(o + 8)
	var ns := b.decode_u32(o + 12)
	o += 16
	var msz := int(meta.get("mask", 64))
	msz = msz * msz / 8
	var mask := b.slice(o, o + msz)
	o += msz
	var roads: Array = []
	for i in nr:
		var c := b.decode_u8(o)
		var lanes := b.decode_u8(o + 1)
		var bridge := b.decode_u8(o + 2)
		o += 3
		var nlen := b.decode_u8(o)
		var name := b.slice(o + 1, o + 1 + nlen).get_string_from_utf8()
		o += 1 + nlen
		var n := b.decode_u16(o)
		o += 2
		var pts := PackedVector2Array()
		pts.resize(n)
		for j in n:
			pts[j] = Vector2(b.decode_s16(o) * inv, b.decode_s16(o + 2) * inv)
			o += 4
		roads.append([c, lanes, bridge, name, pts])
	var rails: Array = []
	for i in nl:
		var kind := b.decode_u8(o)
		var bridge := b.decode_u8(o + 1)
		var tunnel := b.decode_u8(o + 2)
		o += 3
		var nlen := b.decode_u8(o)
		var name := b.slice(o + 1, o + 1 + nlen).get_string_from_utf8()
		o += 1 + nlen
		var n := b.decode_u16(o)
		o += 2
		var pts := PackedVector2Array()
		pts.resize(n)
		for j in n:
			pts[j] = Vector2(b.decode_s16(o) * inv, b.decode_s16(o + 2) * inv)
			o += 4
		rails.append([kind, bridge, tunnel, name, pts])
	var blds: Array = []
	for i in nb:
		var hgt := b.decode_u16(o) * 0.1
		var est := b.decode_u8(o + 2)
		var cx := b.decode_s16(o + 3) * inv
		var cz := b.decode_s16(o + 5) * inv
		var hx := b.decode_u16(o + 7) * inv
		var hz := b.decode_u16(o + 9) * inv
		var yaw := b.decode_s16(o + 11) * 0.0001
		o += 13
		var n := b.decode_u16(o)
		o += 2
		var pts := PackedVector2Array()
		pts.resize(n)
		for j in n:
			pts[j] = Vector2(b.decode_s16(o) * inv, b.decode_s16(o + 2) * inv)
			o += 4
		blds.append([hgt, est, Vector2(cx, cz), Vector2(hx, hz), yaw, pts])
	var stations: Array = []
	for i in ns:
		var kind := b.decode_u8(o)
		var x := b.decode_s16(o + 1) * inv
		var z := b.decode_s16(o + 3) * inv
		o += 5
		var nlen := b.decode_u8(o)
		var name := b.slice(o + 1, o + 1 + nlen).get_string_from_utf8()
		o += 1 + nlen
		stations.append([kind, Vector2(x, z), name])
	return {"key": k, "mask": mask, "roads": roads, "rails": rails, "blds": blds, "stations": stations}

static func load_overview() -> void:
	if not overview.is_empty() or not FileAccess.file_exists(DIR + "overview.bin"):
		return
	var b := FileAccess.get_file_as_bytes(DIR + "overview.bin")
	var n := b.decode_u32(4)
	var o := 8
	for i in n:
		var kind := b.decode_u8(o)
		var c := b.decode_u8(o + 1)
		var m := b.decode_u32(o + 2)
		o += 6
		var pts := PackedVector2Array()
		pts.resize(m)
		for j in m:
			pts[j] = Vector2(b.decode_float(o), b.decode_float(o + 4))
			o += 8
		overview.append([kind, c, pts])

static func land_at(mask: PackedByteArray, u: float, v: float) -> bool:
	## u, v in 0..1 across the tile
	var m := int(meta.get("mask", 64))
	var i := clampi(int(u * m), 0, m - 1)
	var j := clampi(int(v * m), 0, m - 1)
	var bit := j * m + i
	return (mask[bit >> 3] >> (7 - (bit & 7))) & 1 == 1

static func place_near(x: float, z: float, max_rank := 4) -> String:
	var best := ""
	var bd := 1e18
	for p: Array in places:
		if int(p[0]) > max_rank:
			continue
		var d := Vector2(float(p[2]) - x, float(p[3]) - z).length_squared()
		var lim: float = [40000.0, 12000.0, 4000.0, 2500.0, 1500.0][clampi(int(p[0]), 0, 4)]
		if d < lim * lim and d < bd:
			bd = d
			best = String(p[1])
	return best
