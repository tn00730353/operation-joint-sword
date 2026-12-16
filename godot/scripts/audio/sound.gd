class_name Sound
extends Node
## Plays sound effects with real speed-of-sound delay, and mixes the rain, wind, sea and city beds.

const DIR := "res://assets/audio/"
var _cache := {}
var listener_pos := Vector3.ZERO
var beds := {}
var siren: AudioStreamPlayer
var _siren_tw: Tween
static var inst: Sound

func _ready() -> void:
	inst = self
	for n in ["rain_light_loop", "rain_heavy_loop", "wind_loop", "sea_loop", "city_loop"]:
		var p := AudioStreamPlayer.new()
		p.stream = U.load_stream(DIR + n + ".ogg", true)
		p.bus = "Ambience"
		p.volume_db = -80.0
		add_child(p)
		p.play()
		beds[n] = p
	siren = AudioStreamPlayer.new()
	siren.bus = "SFX"
	add_child(siren)

func stream(n: String) -> AudioStream:
	if not _cache.has(n):
		_cache[n] = U.load_stream(DIR + n + ".ogg")
	return _cache[n]

func bed(n: String, lin: float, dt: float, rate := 1.5) -> void:
	var p: AudioStreamPlayer = beds[n]
	var cur := db_to_linear(p.volume_db)
	var v := move_toward(cur, clampf(lin, 0.0, 1.5), dt * rate)
	p.volume_db = linear_to_db(maxf(v, 0.00001))

func play2d(n: String, vol_db := 0.0, bus := "SFX", pitch := 1.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream(n)
	p.bus = bus
	p.volume_db = vol_db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p

## Distance delay at 343 m/s, so far explosions are seen before they are heard.
func play3d(n: String, pos: Vector3, vol_db := 0.0, unit := 30.0, pitch := 1.0) -> void:
	var dist := pos.distance_to(listener_pos)
	var delay := dist / 343.0
	if delay > 0.03:
		await get_tree().create_timer(delay, false).timeout
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(n)
	p.bus = "SFX"
	p.volume_db = vol_db
	p.unit_size = unit
	p.max_db = 6.0
	p.max_distance = 6000.0
	p.attenuation_filter_cutoff_hz = clampf(20000.0 * exp(-dist / 900.0), 600.0, 20500.0)
	p.attenuation_filter_db = -18.0
	p.pitch_scale = pitch
	add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)

func play_siren(n: String) -> void:
	if not Settings.get_v("siren"):
		return
	if _siren_tw:
		_siren_tw.kill()
	siren.stream = stream(n)
	siren.volume_db = -6.0
	siren.play()
	# Keep it short: fade out after about twelve seconds.
	_siren_tw = create_tween()
	_siren_tw.tween_interval(10.0)
	_siren_tw.tween_property(siren, "volume_db", -60.0, 2.5)
	_siren_tw.tween_callback(siren.stop)

func stop_siren() -> void:
	if _siren_tw:
		_siren_tw.kill()
	siren.stop()
