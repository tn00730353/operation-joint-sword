class_name Crowd
extends Node3D
## People on the sidewalks near the player. In war mode they run for shelter.

var target: Node3D
var people: Array[Human] = []
var count := 28
var _look := randi() % 97
var panic := false
const RANGE := 140.0
static var inst: Crowd

func _enter_tree() -> void:
	inst = self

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
	var real := TWWorld.active() and TWWorld.inst.visible
	var placed := 0
	# where everyone stood last frame, so people can keep out of each other's way
	var prev: Array[Vector3] = []
	for h in people:
		prev.append(h.global_position)
	for hi in people.size():
		var h := people[hi]
		if real != h.has_meta("path"):
			if placed < 3:
				placed += 1
				_place(h, true)
			continue
		if real:
			var pts: PackedVector2Array = h.get_meta("path")
			if pts.size() < 2:
				if placed < 3:
					placed += 1
					_place(h, true)
				continue
			var seg: int = h.get_meta("seg")
			var fw: Vector3 = h.get_meta("fwd", Vector3.FORWARD)
			var avoid := _avoid(hi, prev, fw, p)
			var scale: float = avoid[0]
			var side: float = clampf(float(h.get_meta("side", 0.0)) + float(avoid[1]) * dt, -1.1, 1.1)
			if is_zero_approx(float(avoid[1])):
				side = move_toward(side, 0.0, 0.25 * dt)
			h.set_meta("side", side)
			var t: float = float(h.get_meta("t")) + float(h.get_meta("v")) * (3.1 if panic else 1.0) * scale * dt
			while seg < pts.size() - 1 and t > pts[seg].distance_to(pts[seg + 1]):
				t -= pts[seg].distance_to(pts[seg + 1])
				seg += 1
			if seg >= pts.size() - 1:
				h.set_meta("path", PackedVector2Array())
				continue
			h.set_meta("seg", seg)
			h.set_meta("t", t)
			var pose := Traffic.path_pose(pts, seg, t, float(h.get_meta("off")) + side)
			var pos: Vector3 = pose[0]
			var f: Vector3 = pose[1]
			h.set_meta("fwd", f)
			h.speed = float(h.get_meta("v")) * (3.1 if panic else 1.0) * scale
			h.global_position = pos
			# stopped by the player: turn to them, as anyone would when someone walks into them
			var tp := Vector3(p.x, pos.y, p.z)
			if bool(avoid[2]) and tp.distance_to(pos) > 0.2:
				var cur := -h.global_transform.basis.z
				var want := (tp - pos).normalized()
				h.look_at(pos + cur.slerp(want, clampf(dt * 5.0, 0.0, 1.0)).normalized(), Vector3.UP)
			else:
				h.look_at(pos + f, Vector3.UP)
			var fl := Vector3(pos.x - p.x, 0, pos.z - p.z)
			if fl.length() > RANGE:
				h.set_meta("path", PackedVector2Array())
				continue
			if cam == null or fl.length() < 60.0:
				h.animate(dt)
			continue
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

## How person hi should walk this frame: [speed scale, sideways push in m/s, stopped by the player].
## They slow behind someone, step aside to pass, and stop for the player in their way.
func _avoid(hi: int, prev: Array[Vector3], fw: Vector3, player: Vector3) -> Array:
	var me := prev[hi]
	var scale := 1.0
	var push := 0.0
	var by_player := false
	for j in prev.size():
		if j == hi:
			continue
		var d := prev[j] - me
		d.y = 0.0
		var dl := d.length()
		if dl > 1.8 or dl < 0.0001:
			continue
		var ahead := d.dot(fw)
		var lat := d.cross(fw).y
		if ahead > 0.0 and ahead < 1.6 and absf(lat) < 0.65:
			scale = minf(scale, clampf((ahead - 0.5) / 1.0, 0.25, 1.0))
			push += 0.9 * (-1.0 if lat > 0.0 else 1.0)
		if dl < 0.6:
			push += 1.4 * (-1.0 if lat > 0.0 else 1.0)
	var dp := player - me
	dp.y = 0.0
	var pl := dp.length()
	if pl < 1.3:
		var ahead := dp.dot(fw)
		var lat := dp.cross(fw).y
		if ahead > -0.3 and absf(lat) < 0.8:
			scale = 0.0
			by_player = true
		if pl < 0.75:
			push += 2.2 * (-1.0 if lat > 0.0 else 1.0)
	return [scale, push, by_player]

## People within r of p (for the player and traffic to keep clear of).
func near(p: Vector3, r: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for h in people:
		var q := h.global_position
		if absf(q.x - p.x) < r and absf(q.z - p.z) < r and q.y > -10.0:
			out.append(q)
	return out

## Puts everyone somewhere new (after the world moved or changed).
func reset() -> void:
	if target == null:
		return
	for h in people:
		_place(h, true)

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
	# go round the scanned people so the same face doesn't walk by twice in a row
	_look += 1
	h.look_id = _look
	h.phone = not h.umbrella and randf() < 0.3
	h.build()
	add_child(h)
	return h

func _place(h: Human, near: bool) -> void:
	var p := target.global_position
	if TWWorld.active() and TWWorld.inst.visible:
		var r: Array = TWWorld.inst.random_road(p, RANGE * 0.8, false)
		var pts := PackedVector2Array()
		if not r.is_empty():
			pts = r[2]
		h.set_meta("path", pts)
		if pts.size() < 2:
			h.global_position = Vector3(p.x, -50.0, p.z)
			return
		if randf() < 0.5:
			pts.reverse()
			h.set_meta("path", pts)
		var hw := TWMesh.road_half(int(r[0]), int(r[1]))
		h.set_meta("seg", randi() % (pts.size() - 1))
		h.set_meta("t", randf() * pts[h.get_meta("seg")].distance_to(pts[int(h.get_meta("seg")) + 1]))
		h.set_meta("off", hw + randf_range(1.0, 2.4))
		h.set_meta("v", randf_range(1.0, 1.55))
		var pose := Traffic.path_pose(pts, h.get_meta("seg"), h.get_meta("t"), h.get_meta("off"))
		h.global_position = pose[0]
		return
	if h.has_meta("path"):
		h.remove_meta("path")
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
