class_name Crowd
extends Node3D
## People on the sidewalks near the player. In war mode they run for shelter.

var target: Node3D
var people: Array[Human] = []
var count := 28
var panic := false
const RANGE := 140.0

func _process(dt: float) -> void:
	if target == null:
		return
	while people.size() < count:
		var h := _make()
		people.append(h)
		_place(h, true)
	while people.size() > count:
		people.pop_back().queue_free()
	var p := target.global_position
	var cam := get_viewport().get_camera_3d()
	for h in people:
		var dir: Vector3 = h.get_meta("dir")
		var v: float = h.get_meta("v") * (3.1 if panic else 1.0)
		h.speed = v
		h.global_position += dir * v * dt
		var flat := Vector3(h.global_position.x - p.x, 0, h.global_position.z - p.z)
		if flat.length() > RANGE:
			_place(h, false)
			continue
		# only animate people the camera can plausibly see
		if cam == null or flat.length() < 60.0:
			h.animate(dt)

func _make() -> Human:
	var h := Human.new()
	var skins := [Color(0.86, 0.69, 0.56), Color(0.78, 0.6, 0.47), Color(0.7, 0.52, 0.4), Color(0.9, 0.74, 0.62)]
	var tops := [Color(0.1, 0.12, 0.16), Color(0.75, 0.75, 0.72), Color(0.35, 0.1, 0.1), Color(0.12, 0.25, 0.4), Color(0.4, 0.38, 0.3), Color(0.15, 0.3, 0.2), Color(0.85, 0.55, 0.15)]
	var bots := [Color(0.08, 0.09, 0.12), Color(0.2, 0.22, 0.3), Color(0.35, 0.32, 0.28), Color(0.1, 0.1, 0.1)]
	h.skin = skins[randi() % skins.size()]
	h.top = tops[randi() % tops.size()]
	h.bottom = bots[randi() % bots.size()]
	h.body_scale = randf_range(0.9, 1.06)
	h.umbrella = randf() < 0.62
	h.poncho = not h.umbrella and randf() < 0.4
	h.umbrella_color = [Color(0.05, 0.05, 0.06), Color(0.6, 0.08, 0.1), Color(0.1, 0.2, 0.45), Color(0.7, 0.7, 0.72), Color(0.08, 0.3, 0.2)][randi() % 5]
	if h.poncho:
		h.top = [Color(0.85, 0.75, 0.1), Color(0.2, 0.35, 0.7), Color(0.7, 0.15, 0.2)][randi() % 3]
	h.build()
	add_child(h)
	return h

func _place(h: Human, near: bool) -> void:
	var p := target.global_position
	var axis := randi() % 2
	var side := 1.0 if randf() < 0.5 else -1.0
	var off := (City.ROAD_W * 0.5 + randf_range(1.0, City.WALK_W - 0.6)) * side
	var line := City.road_snap((p.z if axis == 0 else p.x) + randf_range(-RANGE * 0.8, RANGE * 0.8)) + off
	var dsign := 1.0 if randf() < 0.5 else -1.0
	var along := (p.x if axis == 0 else p.z) + (randf_range(-RANGE, RANGE) * 0.9 if near else -dsign * RANGE * 0.95)
	var pos := Vector3(along, 0, line) if axis == 0 else Vector3(line, 0, along)
	if not City.is_land(pos.x):
		pos.x = City.COAST_X + 60.0 + randf() * 200.0
	h.global_position = pos
	var dir := Vector3(dsign, 0, 0) if axis == 0 else Vector3(0, 0, dsign)
	h.set_meta("dir", dir)
	h.set_meta("v", randf_range(1.0, 1.55))
	h.look_at(pos + dir, Vector3.UP)
