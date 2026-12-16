class_name Voice
extends RefCounted
## Plays lines recorded ahead of time with a Taiwan Mandarin voice model (res://assets/voice).
## A whole line plays as one clip when it was recorded that way. Otherwise it is put together
## from recorded pieces: a template's fixed words, station and unit names, numbers.
## A line that can't be put together fully stays silent and shows as a subtitle only.
## The phone's own text to speech is never used.
## The text rules match ci/voice_lines.py, so keep the two the same.

const DIR := "res://assets/voice/"
const NUM := "零一二三四五六七八九"

static var _ready := false
static var _keys := {}       # set -> {key: true}
static var _maxlen := {}     # set -> longest key length
static var _player: AudioStreamPlayer
static var _queue: Array = []
static var _re_en: RegEx
static var _re_pct: RegEx
static var _re_int: RegEx
static var _re_punct: RegEx

static func _init_once() -> void:
	_ready = true
	_re_en = RegEx.create_from_string("[A-Za-z][A-Za-z ,.'’!?-]{6,}")
	_re_pct = RegEx.create_from_string("(?<![A-Za-z0-9-])(\\d+)\\s*%")
	_re_int = RegEx.create_from_string("(?<![A-Za-z0-9-])(\\d+)(?![A-Za-z0-9-])")
	_re_punct = RegEx.create_from_string("[，。、！？：；．,.!?:;（）()「」『』《》〈〉　…—・\\t\\n]+")
	if not FileAccess.file_exists(DIR + "index.json"):
		return
	var idx = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	if not idx is Dictionary:
		return
	for s: String in idx:
		var d := {}
		var m := 0
		for k: String in idx[s]:
			d[k] = true
			m = maxi(m, k.length())
		_keys[s] = d
		_maxlen[s] = m

static func available() -> bool:
	if not _ready:
		_init_once()
	return not _keys.is_empty()

static func _d(i: int) -> String:
	return NUM.substr(i, 1)

static func zh_num(n: int) -> String:
	if n < 10:
		return _d(n)
	if n < 20:
		return "十" + (_d(n % 10) if n % 10 else "")
	if n < 100:
		return _d(int(n / 10.0)) + "十" + (_d(n % 10) if n % 10 else "")
	if n < 1000:
		var r := _d(int(n / 100.0)) + "百"
		var m := n % 100
		if m == 0:
			return r
		if m < 10:
			return r + "零" + _d(m)
		return r + _d(int(m / 10.0)) + "十" + (_d(m % 10) if m % 10 else "")
	var out := ""
	for c in str(n):
		out += _d(int(c))
	return out

static func _sub_num(re: RegEx, t: String, prefix: String) -> String:
	var out := ""
	var last := 0
	for m: RegExMatch in re.search_all(t):
		out += t.substr(last, m.get_start() - last) + prefix + zh_num(int(m.get_string(1)))
		last = m.get_end()
	return out + t.substr(last)

## Spoken form: English phrases dropped, numbers read out, pauses marked with "|".
static func norm(t: String) -> String:
	if not _ready:
		_init_once()
	t = t.replace("臺", "台")
	t = _re_en.sub(t, "", true)
	t = t.replace(" ", "")
	t = _sub_num(_re_pct, t, "百分之")
	t = _sub_num(_re_int, t, "")
	t = _re_punct.sub(t, "|", true)
	var parts := PackedStringArray()
	for p in t.split("|", false):
		if p.strip_edges() != "":
			parts.append(p)
	return "|".join(parts)

static func clip_path(vset: String, key: String) -> String:
	return DIR + vset + "/" + key.sha1_text().substr(0, 16) + ".ogg"

## Pieces for one stretch with no pause in it, longest match first. [] when it can't be done.
static func _cover(vset: String, unit: String) -> Array:
	var keys: Dictionary = _keys.get(vset, {})
	var ml := int(_maxlen.get(vset, 0))
	var out: Array = []
	var i := 0
	while i < unit.length():
		var found := ""
		for L in range(mini(ml, unit.length() - i), 0, -1):
			var piece := unit.substr(i, L)
			if keys.has(piece):
				found = piece
				break
		if found == "":
			return []
		out.append(found)
		i += found.length()
	return out

## The clips (and "|" pauses) that say this text, or [] when it can't be said in full.
static func plan(vset: String, text: String) -> Array:
	if not available():
		return []
	var n := norm(text)
	var whole := n.replace("|", "")
	if whole == "":
		return []
	var keys: Dictionary = _keys.get(vset, {})
	if keys.has(whole):
		return [whole]
	var out: Array = []
	for unit in n.split("|", false):
		var c := _cover(vset, unit)
		if c.is_empty():
			return []
		out.append_array(c)
		out.append("|")
	return out

static func _set_for(who: String) -> String:
	for w in ["廣播", "高鐵", "台鐵", "臺鐵", "捷運", "列車"]:
		if who.contains(w):
			return "ann"
	return "tw"

static func speak(who: String, text: String, interrupt := true) -> void:
	if not Settings.get_v("voice_on"):
		return
	if not available():
		return
	var vset := _set_for(who)
	var p := plan(vset, text)
	if p.is_empty() and vset == "ann":
		vset = "tw"
		p = plan(vset, text)
	if p.is_empty():
		return
	if _player == null or not is_instance_valid(_player):
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null:
			return
		_player = AudioStreamPlayer.new()
		_player.name = "VoicePlayer"
		if AudioServer.get_bus_index("Voice") >= 0:
			_player.bus = "Voice"
		tree.root.add_child(_player)
		_player.finished.connect(_next)
	if interrupt:
		_queue.clear()
		_player.stop()
	for k in p:
		_queue.append([vset, k])
	if not _player.playing:
		_next()

static func _next() -> void:
	while not _queue.is_empty():
		var item: Array = _queue.pop_front()
		var key: String = item[1]
		if key == "|":
			if not _queue.is_empty():
				var tree := Engine.get_main_loop() as SceneTree
				tree.create_timer(0.14).timeout.connect(_next)
				return
			continue
		var path := clip_path(String(item[0]), key)
		if not ResourceLoader.exists(path):
			continue
		var st := load(path) as AudioStream
		if st == null:
			continue
		_player.stream = st
		var vol := clampf(float(Settings.get_v("vol_voice")) * float(Settings.get_v("vol_master")), 0.0, 1.0)
		_player.volume_db = linear_to_db(maxf(0.001, vol))
		_player.play()
		return

static func stop() -> void:
	_queue.clear()
	if _player and is_instance_valid(_player):
		_player.stop()
