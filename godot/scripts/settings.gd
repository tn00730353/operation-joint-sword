extends Node
## Every tunable setting lives here. Saved to user://settings.cfg on the phone.

signal changed(key: String)

const PATH := "user://settings.cfg"
const FPS_CHOICES := [30, 60, 90, 120, 144, 165, 0]

const PRESET_NAMES := ["流暢", "均衡", "精緻", "極致", "自訂"]
const PRESETS := [
	{"render_scale": 0.6, "shadows": false, "shadow_distance": 60.0, "view_distance": 500.0, "rain_density": 0.5, "glow": false, "fog": 1.2, "lamp_lights": 4, "traffic": 0.5, "crowd": 0.5},
	{"render_scale": 0.75, "shadows": true, "shadow_distance": 80.0, "view_distance": 700.0, "rain_density": 0.8, "glow": true, "fog": 1.0, "lamp_lights": 8, "traffic": 0.8, "crowd": 0.8},
	{"render_scale": 0.85, "shadows": true, "shadow_distance": 120.0, "view_distance": 900.0, "rain_density": 1.0, "glow": true, "fog": 1.0, "lamp_lights": 12, "traffic": 1.0, "crowd": 1.0},
	{"render_scale": 1.0, "shadows": true, "shadow_distance": 200.0, "view_distance": 1500.0, "rain_density": 1.4, "glow": true, "fog": 1.0, "lamp_lights": 16, "traffic": 1.5, "crowd": 1.6},
]
const PRESET_KEYS := ["render_scale", "shadows", "shadow_distance", "view_distance", "rain_density", "glow", "fog", "lamp_lights", "traffic", "crowd"]

var defaults := {
	"preset": 2,
	"fps_cap": 120,          # 0 = unlimited
	"vsync": true,
	"render_scale": 0.85,    # 0.5 .. 1.0
	"shadows": true,
	"shadow_distance": 120.0,
	"view_distance": 900.0,
	"rain_density": 1.0,     # 0 .. 2
	"glow": true,
	"fog": 1.0,              # 0 .. 2
	"lamp_lights": 12,       # real lights around the player
	"traffic": 1.0,          # 0 .. 2
	"crowd": 1.0,            # 0 .. 2
	"fov": 70.0,
	"look_sensitivity": 1.0,
	"look_sens_x": 1.0,
	"look_sens_y": 0.8,
	"look_smooth": 0.35,     # 0 = raw, 0.9 = very smooth
	"look_accel": 0.4,       # faster swipes turn further
	"look_deadzone": 2.0,    # pixels ignored per frame
	"look_area": 0.58,       # share of the screen (from the right) that turns the view
	"invert_x": false,
	"invert_y": false,
	"view_mode": 0,          # 0 third person, 1 over the shoulder, 2 first person
	"hud_opacity": 0.85,
	"hud_scale": 1.0,
	"hud_layout": {},
	"keys": {},
	"mouse_sens": 1.0,
	"camera_distance": 4.2,
	"camera_shake": 1.0,
	"vol_master": 0.9,
	"vol_sfx": 0.9,
	"vol_voice": 1.0,
	"vol_ambience": 0.8,
	"vol_music": 0.6,
	"vibration": true,
	"subtitles": true,
	"show_fps": true,
	"siren": true,
	"voice_on": true,
	"world": 0,
	"brightness": 1.0,      # 0.5 .. 2.5
	"time_of_day": 0,       # 0 follows the war, 1 day, 2 dusk, 3 night
	"battle_cam": true,     # cinematic shots in battle
	"auto_battle": false,   # let the commander pick for you
	"battle_speed": 1.0,
}
var values := {}
var _cfg := ConfigFile.new()

const ACTIONS := {
	"move_f": ["往前", KEY_W], "move_b": ["往後", KEY_S], "move_l": ["往左", KEY_A], "move_r": ["往右", KEY_D],
	"run": ["跑步", KEY_SHIFT], "crouch": ["蹲下", KEY_C], "view": ["切換視角", KEY_V], "mode": ["平時／戰時", KEY_M],
	"map": ["放大地圖", KEY_TAB], "use": ["坐下／起身", KEY_F],
}

static func is_desktop() -> bool:
	return not OS.has_feature("mobile")

func _setup_keys() -> void:
	var custom = values.get("keys", {})
	for a in ACTIONS.keys():
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		InputMap.action_erase_events(a)
		var ev := InputEventKey.new()
		var code: int = ACTIONS[a][1]
		if custom is Dictionary and (custom as Dictionary).has(a):
			code = int(custom[a])
		ev.physical_keycode = code
		InputMap.action_add_event(a, ev)

func key_name(action: String) -> String:
	var evs := InputMap.action_get_events(action)
	if evs.is_empty():
		return "—"
	var k := evs[0] as InputEventKey
	return OS.get_keycode_string(k.physical_keycode)

func rebind(action: String, code: int) -> void:
	var custom = values.get("keys", {})
	var d: Dictionary = (custom as Dictionary).duplicate() if custom is Dictionary else {}
	d[action] = code
	set_v("keys", d)
	_setup_keys()

func _ready() -> void:
	_make_buses()
	values = defaults.duplicate()
	if _cfg.load(PATH) == OK:
		for k in defaults.keys():
			values[k] = _cfg.get_value("s", k, defaults[k])
	apply_all()
	_setup_keys()
	if is_desktop():
		Input.emulate_touch_from_mouse = false

func get_v(key: String):
	return values.get(key, defaults.get(key))

func set_v(key: String, v) -> void:
	values[key] = v
	_cfg.set_value("s", key, v)
	_cfg.save(PATH)
	_apply(key)
	changed.emit(key)

func set_preset(i: int) -> void:
	values["preset"] = i
	_cfg.set_value("s", "preset", i)
	if i >= 0 and i < PRESETS.size():
		var pr: Dictionary = PRESETS[i]
		for k in pr.keys():
			values[k] = pr[k]
			_cfg.set_value("s", k, pr[k])
			_apply(k)
	_cfg.save(PATH)
	changed.emit("*")

## Changing one picture setting by hand switches the preset to 自訂.
func set_v_custom(key: String, v) -> void:
	if PRESET_KEYS.has(key) and int(get_v("preset")) != 4:
		values["preset"] = 4
		_cfg.set_value("s", "preset", 4)
		changed.emit("preset")
	set_v(key, v)

func reset_all() -> void:
	values = defaults.duplicate()
	for k in values.keys():
		_cfg.set_value("s", k, values[k])
	_cfg.save(PATH)
	apply_all()
	changed.emit("*")

func apply_all() -> void:
	for k in values.keys():
		_apply(k)

# Android keeps games at 60Hz unless they ask: find the game's SurfaceView and ask the panel for
# the rate the frame cap allows (165 on a 165Hz panel, 120 on a 120Hz one).
func _high_refresh() -> void:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return
	var rt = Engine.get_singleton("AndroidRuntime")
	var act = rt.getActivity()
	if act == null:
		return
	var win = act.getWindow()
	if win == null:
		return
	var sv = _find_surface_view(win.getDecorView(), 0)
	if sv == null:
		print("[refresh] no SurfaceView")
		return
	var cap := int(get_v("fps_cap"))
	var want := 165.0 if cap <= 0 else float(cap)
	var sf = sv.getHolder().getSurface()
	if sf != null and sf.isValid():
		sf.setFrameRate(want, 0)
		print("[refresh] asked for ", want, "Hz")

func _find_surface_view(v, depth: int):
	if v == null or depth > 8:
		return null
	var cls = JavaClassWrapper.wrap("java.lang.Class")
	var sv_cls = cls.forName("android.view.SurfaceView")
	var vg_cls = cls.forName("android.view.ViewGroup")
	if sv_cls != null and sv_cls.isInstance(v):
		return v
	if vg_cls == null or not vg_cls.isInstance(v):
		return null
	for i in int(v.getChildCount()):
		var r = _find_surface_view(v.getChildAt(i), depth + 1)
		if r != null:
			return r
	return null

func _apply(key: String) -> void:
	match key:
		"fps_cap":
			Engine.max_fps = int(get_v("fps_cap"))
			_high_refresh.call_deferred()
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_v("vsync") else DisplayServer.VSYNC_DISABLED)
		"render_scale":
			var vp := get_viewport()
			if vp:
				vp.scaling_3d_scale = clampf(float(get_v("render_scale")), 0.4, 1.0)
		"vol_master":
			_bus_vol("Master", get_v(key))
		"vol_sfx":
			_bus_vol("SFX", get_v(key))
		"vol_voice":
			_bus_vol("Voice", get_v(key))
		"vol_ambience":
			_bus_vol("Ambience", get_v(key))
		"vol_music":
			_bus_vol("Music", get_v(key))

func _bus_vol(bus: String, lin) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		var l := clampf(float(lin), 0.0, 1.0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(l, 0.0001)))
		AudioServer.set_bus_mute(i, l <= 0.001)

func _make_buses() -> void:
	for b in ["SFX", "Voice", "Ambience", "Music"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	# A gentle limiter on the master keeps explosions and sirens from clipping.
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, lim)
	# Big outdoor space reverb on SFX.
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.75
		rv.damping = 0.45
		rv.wet = 0.18
		rv.dry = 1.0
		AudioServer.add_bus_effect(sfx, rv)

func vibrate(ms: int) -> void:
	if get_v("vibration") and OS.get_name() == "Android":
		Input.vibrate_handheld(ms)
