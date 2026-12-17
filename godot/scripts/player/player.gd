class_name Player
extends CharacterBody3D
## Third-person character. Move with the left stick, look by dragging the right side.

signal footstep

var move_input := Vector2.ZERO
var look_delta := Vector2.ZERO
var sprint := false
var crouching := false
var yaw := 0.0
var pitch := -0.12
var body: Human
var yaw_pivot: Node3D
var pitch_pivot: Node3D
var arm: SpringArm3D
var _shoulder := Vector3(0.55, 0.0, 0)
var cam: Camera3D
var _shake := 0.0
var _step_acc := 0.0
var cinematic := false
var seat: Marker3D
var _stand_pos := Vector3.ZERO

const WALK := 1.7
const RUN := 5.6
const GRAV := 22.0

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | TWWorld.GROUND_LAYER
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.88, 0)
	cs.name = "Shape"
	add_child(cs)
	body = Human.new()
	body.top = Color(0.18, 0.24, 0.3)
	body.bottom = Color(0.2, 0.21, 0.24)
	body.hair = Color(0.03, 0.03, 0.03)
	body.poncho = false
	body.sex = "m"
	body.look_id = 5   # Male_Adult_10: a young Taiwanese man in a red track jacket
	body.build()
	add_child(body)
	yaw_pivot = Node3D.new()
	yaw_pivot.position = Vector3(0, 1.55, 0)
	add_child(yaw_pivot)
	pitch_pivot = Node3D.new()
	yaw_pivot.add_child(pitch_pivot)
	arm = SpringArm3D.new()
	arm.spring_length = float(Settings.get_v("camera_distance"))
	arm.collision_mask = 1 | TWWorld.GROUND_LAYER
	arm.margin = 0.25
	# a ball, not a thin ray, so the near plane never slips through a corner into the wall
	var ball := SphereShape3D.new()
	ball.radius = 0.22
	arm.shape = ball
	arm.add_excluded_object(get_rid())
	arm.position = Vector3(0.55, 0.0, 0)
	pitch_pivot.add_child(arm)
	cam = Camera3D.new()
	cam.fov = float(Settings.get_v("fov"))
	cam.far = 3000.0
	cam.near = 0.08
	arm.add_child(cam)
	cam.make_current()
	Settings.changed.connect(_on_setting)
	_apply_view()

func _on_setting(key: String) -> void:
	if key == "fov" or key == "*":
		cam.fov = float(Settings.get_v("fov"))
	if key == "camera_distance" or key == "view_mode" or key == "*":
		_apply_view()

## Sit on a seat marker (a train bench, a sofa). The marker's -Z is where you face.
func sit_on(m: Marker3D) -> void:
	seat = m
	m.set_meta("taken", true)
	crouching = false
	sprint = false
	$Shape.disabled = true

func stand_up() -> void:
	if seat == null:
		return
	var fwd := -seat.global_transform.basis.z
	seat.remove_meta("taken")
	global_position = seat.global_position + fwd * 0.55 + Vector3(0, 0.05, 0)
	seat = null
	$Shape.disabled = false

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount * float(Settings.get_v("camera_shake")))

func _physics_process(dt: float) -> void:
	if cinematic:
		return
	_look(dt)
	yaw_pivot.rotation.y = yaw
	pitch_pivot.rotation.x = pitch
	if seat:
		global_position = seat.global_position
		velocity = Vector3.ZERO
		body.global_rotation.y = seat.global_rotation.y
		body.speed = 0.0
		body.sit = minf(1.0, body.sit + dt * 3.0)
		return
	body.sit = maxf(0.0, body.sit - dt * 4.0)
	var basis := Basis(Vector3.UP, yaw)
	var dir := basis * Vector3(move_input.x, 0, move_input.y)
	var mag := clampf(move_input.length(), 0.0, 1.0)
	var spd := (RUN if sprint else WALK) * mag
	if crouching:
		spd *= 0.45
	var hv := Vector3(velocity.x, 0, velocity.z)
	var want := dir.normalized() * spd if dir.length() > 0.05 else Vector3.ZERO
	hv = hv.lerp(want, clampf(dt * 9.0, 0.0, 1.0))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= GRAV * dt
	else:
		velocity.y = -0.5
	move_and_slide()
	_keep_clear_of_people()
	_fit_shoulder()
	if hv.length() > 0.2:
		var target_yaw := atan2(-hv.x, -hv.z)
		body.rotation.y = lerp_angle(body.rotation.y, target_yaw - 0.0, clampf(dt * 10.0, 0.0, 1.0))
	body.speed = hv.length()
	body.crouch = lerpf(body.crouch, 1.0 if crouching else 0.0, clampf(dt * 8.0, 0.0, 1.0))
	_step_acc += hv.length() * dt
	var stride := 0.75 if hv.length() < 3.0 else 1.25
	if _step_acc > stride:
		_step_acc = 0.0
		footstep.emit()

var _smooth_v := Vector2.ZERO

## Swipe to turn: per-axis sensitivity, dead zone, acceleration and smoothing, all from the settings.
func _look(dt: float) -> void:
	var d := look_delta
	look_delta = Vector2.ZERO
	var dz := float(Settings.get_v("look_deadzone"))
	if d.length() < dz:
		d = Vector2.ZERO
	var base := float(Settings.get_v("look_sensitivity")) * 0.0042
	var speed := d.length() / maxf(dt, 0.001) / 1000.0  # thousands of pixels per second
	var accel := 1.0 + float(Settings.get_v("look_accel")) * clampf(speed - 0.4, 0.0, 3.0) * 0.5
	var sx := base * float(Settings.get_v("look_sens_x")) * accel * (-1.0 if Settings.get_v("invert_x") else 1.0)
	var sy := base * float(Settings.get_v("look_sens_y")) * accel * (-1.0 if Settings.get_v("invert_y") else 1.0)
	var want := Vector2(d.x * sx, d.y * sy)
	var sm := clampf(float(Settings.get_v("look_smooth")), 0.0, 0.95)
	var k := 1.0 - pow(sm, dt * 60.0)
	_smooth_v = _smooth_v.lerp(want / maxf(dt, 0.001), k if sm > 0.0 else 1.0)
	yaw -= _smooth_v.x * dt
	pitch = clampf(pitch - _smooth_v.y * dt, -1.3, 0.6)
	yaw_pivot.rotation.y = yaw
	pitch_pivot.rotation.x = pitch

func _apply_view() -> void:
	var m := int(Settings.get_v("view_mode"))
	match m:
		0:
			arm.spring_length = float(Settings.get_v("camera_distance"))
			_shoulder = Vector3(0.55, 0.0, 0)
			yaw_pivot.position = Vector3(0, 1.55, 0)
			body.visible = true
		1:
			arm.spring_length = 1.6
			_shoulder = Vector3(0.62, 0.05, 0)
			yaw_pivot.position = Vector3(0, 1.62, 0)
			body.visible = true
		2:
			arm.spring_length = 0.0
			_shoulder = Vector3(0, 0.0, -0.12)
			yaw_pivot.position = Vector3(0, 1.66, 0)
			body.visible = false
	arm.position = _shoulder

func _process(dt: float) -> void:
	body.animate(dt)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt * 1.8)
		var s := _shake * _shake
		cam.h_offset = randf_range(-1, 1) * 0.18 * s
		cam.v_offset = randf_range(-1, 1) * 0.18 * s
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0

## People are solid: the player can't walk through anyone on the pavement.
func _keep_clear_of_people() -> void:
	if Crowd.inst == null:
		return
	for q: Vector3 in Crowd.inst.near(global_position, 1.2):
		var d := global_position - q
		d.y = 0.0
		var l := d.length()
		if l < 0.52 and l > 0.0001:
			global_position += d / l * (0.52 - l)

## The over-the-shoulder offset shrinks when a wall is beside the player, so the camera never starts
## inside it.
func _fit_shoulder() -> void:
	if arm == null or pitch_pivot == null or _shoulder.length() < 0.01:
		if arm:
			arm.position = _shoulder
		return
	var from := pitch_pivot.global_position
	var to := pitch_pivot.global_transform * _shoulder
	var q := PhysicsRayQueryParameters3D.create(from, to, arm.collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var k := 1.0
	if not hit.is_empty():
		k = clampf((from.distance_to(hit["position"]) - 0.3) / maxf(from.distance_to(to), 0.01), 0.0, 1.0)
	arm.position = arm.position.lerp(_shoulder * k, 0.5)
