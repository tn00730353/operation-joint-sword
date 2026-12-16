class_name BattleCam
extends Camera3D
## The commander's camera over the harbour and the strait. Drag to turn, pinch or wheel to zoom.
## The campaign asks it for framings and short cinematic shots during battle.

var focus := Vector3(-1900, 0, 0)
var yaw := PI * 0.5 - 0.35
var pitch := 0.33
var dist := 1300.0
var _f := Vector3(-1900, 0, 0)
var _y := PI * 0.5 - 0.35
var _p := 0.33
var _d := 1300.0
var user_yaw := 0.0
var user_pitch := 0.0
var user_zoom := 1.0
var _shot_t := 0.0
var _shot_pos := Vector3.ZERO
var _shot_look := Vector3.ZERO
var _follow: Node3D
var _follow_back := 40.0
var _cur_look := Vector3.ZERO
var _cur_pos := Vector3.ZERO
var _blend := 0.0
var drift := 0.0     # slow automatic turn on the title screen
var _touches := {}
var _pinch0 := 0.0
var _zoom0 := 1.0
var shake_amt := 0.0

func _ready() -> void:
	fov = 55.0
	near = 0.5
	far = 12000.0
	_cur_pos = _orbit_pos()
	_cur_look = _f
	global_position = _cur_pos

func overview() -> void:
	focus = Vector3(-1750, 0, 0)
	yaw = PI * 0.5 - 0.4
	pitch = 0.27
	dist = 950.0
	_end_shot()

func frame(a: Vector3, b: Vector3) -> void:
	focus = (a + b) * 0.5
	focus.y = maxf(0.0, focus.y * 0.6)
	var d := b - a
	var side := atan2(d.x, d.z) + PI * 0.5
	yaw = side + 0.25
	pitch = 0.2 if maxf(a.y, b.y) < 60.0 else 0.08
	dist = clampf(Vector2(d.x, d.z).length() * 0.9 + 220.0, 450.0, 2200.0)
	user_yaw = 0.0
	user_pitch = 0.0
	_end_shot()

## A fixed shot from pos looking at look, for sec seconds.
func shot(pos: Vector3, look: Vector3, sec: float) -> void:
	if not Settings.get_v("battle_cam"):
		return
	_follow = null
	_shot_pos = pos
	_shot_look = look
	_shot_t = sec
	if _blend < 0.05:
		_cur_pos = pos
		_cur_look = look
	_blend = 1.0

## Ride behind a moving node (a missile) until it is freed or sec runs out.
func follow(n: Node3D, sec: float, back := 40.0) -> void:
	if not Settings.get_v("battle_cam"):
		return
	_follow = n
	_follow_back = back
	_shot_t = sec
	_blend = 1.0

func _end_shot() -> void:
	_shot_t = 0.0
	_follow = null

func shake(a: float) -> void:
	shake_amt = maxf(shake_amt, a * float(Settings.get_v("camera_shake")))

func _orbit_pos() -> Vector3:
	var y := _y + user_yaw
	var p := clampf(_p + user_pitch, 0.03, 1.35)
	var d := _d * user_zoom
	return _f + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * d

func _process(dt: float) -> void:
	yaw += drift * dt
	var k := 1.0 - exp(-dt * 1.6)
	_f = _f.lerp(focus, k)
	_y = lerp_angle(_y, yaw, k)
	_p = lerpf(_p, pitch, k)
	_d = lerpf(_d, dist, k)
	var orbit := _orbit_pos()
	var want_pos := orbit
	var want_look := _f
	if _shot_t > 0.0:
		_shot_t -= dt
		if _follow and is_instance_valid(_follow):
			var fwd := -_follow.global_transform.basis.x
			# munitions point +X forward
			fwd = _follow.global_transform.basis.x.normalized()
			want_pos = _follow.global_position - fwd * _follow_back + Vector3(0, _follow_back * 0.3, 0)
			want_look = _follow.global_position + fwd * 60.0
		elif _follow:
			_shot_t = minf(_shot_t, 0.6)
			want_pos = _cur_pos
			want_look = _cur_look
		else:
			want_pos = _shot_pos
			want_look = _shot_look
		_blend = 1.0
	else:
		_blend = move_toward(_blend, 0.0, dt * 1.2)
	var kk := 1.0 - exp(-dt * (9.0 if _shot_t > 0.0 else 2.2))
	if _shot_t > 0.0:
		_cur_pos = _cur_pos.lerp(want_pos, kk)
		_cur_look = _cur_look.lerp(want_look, kk)
	else:
		_cur_pos = _cur_pos.lerp(orbit, kk)
		_cur_look = _cur_look.lerp(_f, kk)
	var sp := _cur_pos
	if shake_amt > 0.001:
		sp += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake_amt * 4.0
		shake_amt = move_toward(shake_amt, 0.0, dt * 1.8)
	sp.y = maxf(sp.y, 3.0)
	global_position = sp
	if sp.distance_to(_cur_look) > 0.5:
		look_at(_cur_look, Vector3.UP)

func _unhandled_input(e: InputEvent) -> void:
	if not current:
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch0 = (ps[0] as Vector2).distance_to(ps[1])
			_zoom0 = user_zoom
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var ps2: Array = _touches.values()
			var nd := (ps2[0] as Vector2).distance_to(ps2[1])
			if _pinch0 > 10.0:
				user_zoom = clampf(_zoom0 * _pinch0 / maxf(nd, 10.0), 0.25, 2.5)
		else:
			user_yaw -= d.relative.x * 0.0035 * float(Settings.get_v("look_sensitivity"))
			user_pitch += d.relative.y * 0.0025 * float(Settings.get_v("look_sensitivity"))
			_end_shot()
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			user_zoom = clampf(user_zoom * 0.9, 0.25, 2.5)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			user_zoom = clampf(user_zoom * 1.1, 0.25, 2.5)
	elif e is InputEventMouseMotion and Settings.is_desktop():
		var mm := e as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			user_yaw -= mm.relative.x * 0.004
			user_pitch += mm.relative.y * 0.003
