class_name War
extends Node3D
## War mode: alerts, enemy teams shown as red markers, and the fire support you can call on them.
## Peace mode: none of this runs.

signal state_changed(at_war: bool)

var active := false
var hud: HUD
var vfx: VFX
var sound: Sound
var player: Player
var weather: Weather
var enemies: Array = []    # {pos, kind, node, hp}
var selected := -1
var day := 1
var _event_t := 0.0
var _spawn_t := 0.0
var _beacon_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var score := 0

const KINDS := [
	{"name": "解放軍兩棲偵察分隊", "info": "約 6 人，從港區上岸，帶著無線電和輕兵器。", "hp": 1},
	{"name": "解放軍空降突擊組", "info": "約 10 人，夜間傘降，正往變電所移動。", "hp": 2},
	{"name": "無人機操控小組", "info": "躲在頂樓，替遠方火砲標定目標。", "hp": 1},
	{"name": "05 式兩棲突擊車", "info": "兩輛，沿著海邊道路往市區開。", "hp": 3},
]
const STRATS := ["120 迫砲射擊", "海馬士火箭", "劍翔無人機", "派步兵班"]

func _ready() -> void:
	_beacon_mat = U.glow_material(Color(1.0, 0.1, 0.06, 1.0), 3.0)
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat.albedo_color = Color(1.0, 0.12, 0.08, 0.35)
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	if on:
		sound.play_siren("siren_air_raid")
		sound.play2d("pws_alert", -2.0, "SFX")
		Settings.vibrate(900)
		hud.show_alert("國家級警報", "空襲警報。請立刻到最近的地下室或避難處所，遠離窗戶，等候解除通知。", 14.0)
		hud.subtitle("「全體注意，空襲警報，所有人往地下室走！」", 5.0)
		_spawn_t = 3.0
		_event_t = 6.0
	else:
		sound.play_siren("siren_all_clear")
		hud.show_alert("警報解除", "空襲警報解除，可以回到地面，注意掉落物和破損的電線。", 8.0)
		for e in enemies:
			(e["node"] as Node3D).queue_free()
		enemies.clear()
		selected = -1
		hud.hide_war_panel()
	state_changed.emit(on)

func _process(dt: float) -> void:
	weather.war_glow = move_toward(weather.war_glow, 1.0 if active else 0.0, dt * 0.2)
	if not active:
		_sync_markers()
		return
	_spawn_t -= dt
	if _spawn_t <= 0.0 and enemies.size() < 6:
		_spawn_t = randf_range(10.0, 22.0)
		_spawn_enemy()
	_event_t -= dt
	if _event_t <= 0.0:
		_event_t = randf_range(5.0, 14.0)
		_ambient_event()
	var t := Time.get_ticks_msec() * 0.004
	for i in enemies.size():
		var n: Node3D = enemies[i]["node"]
		var s := 1.0 + 0.25 * sin(t + i) + (0.6 if i == selected else 0.0)
		(n.get_child(0) as Node3D).scale = Vector3.ONE * s
	_sync_markers()

func _sync_markers() -> void:
	var arr: Array = []
	for e in enemies:
		arr.append(e["pos"])
	hud.minimap.enemies = arr
	hud.minimap.selected = selected
	hud.world_markers = arr

func _spawn_enemy() -> void:
	var p := player.global_position
	var ang := randf() * TAU
	var r := randf_range(160.0, 650.0)
	var pos := p + Vector3(cos(ang) * r, 0, sin(ang) * r)
	pos.x = maxf(pos.x, City.COAST_X + 30.0)
	# put them on a street, not inside a building
	if randf() < 0.5:
		pos.x = City.road_snap(pos.x)
	else:
		pos.z = City.road_snap(pos.z)
	var kind := randi() % KINDS.size()
	if pos.x < City.COAST_X + 300.0:
		kind = 0 if randf() < 0.6 else 3
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	var dot := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(9, 9)
	dot.mesh = q
	dot.material_override = _beacon_mat
	dot.position = Vector3(0, 6, 0)
	n.add_child(dot)
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.6
	cm.height = 160.0
	cm.radial_segments = 8
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	beam.material_override = _beam_mat
	beam.position = Vector3(0, 80, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(beam)
	enemies.append({"pos": pos, "kind": kind, "node": n, "hp": int(KINDS[kind]["hp"])})
	hud.subtitle("偵察回報：發現%s，在你%s方約 %d 公尺。" % [KINDS[kind]["name"], _bearing(pos), int(p.distance_to(pos))], 5.0)
	sound.play2d("ui_click", -6.0, "SFX", 0.7)

func _bearing(pos: Vector3) -> String:
	var d := pos - player.global_position
	var a := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	var names := ["北", "東北", "東", "東南", "南", "西南", "西", "西北"]
	return names[int(roundf(a / 45.0)) % 8]

func pick(i: int) -> void:
	if i < 0 or i >= enemies.size():
		return
	selected = i
	var e: Dictionary = enemies[i]
	var k: Dictionary = KINDS[int(e["kind"])]
	var dist := int(player.global_position.distance_to(e["pos"]))
	hud.show_war_panel("%s　%d 公尺" % [k["name"], dist], k["info"], STRATS)
	sound.play2d("ui_click", -4.0)

func choose(s: int) -> void:
	if selected < 0 or selected >= enemies.size():
		return
	var e: Dictionary = enemies[selected]
	var pos: Vector3 = e["pos"]
	hud.hide_war_panel()
	selected = -1
	match s:
		0:
			hud.subtitle("「迫砲排收到，三發急速射，準備⋯⋯放！」", 4.0)
			var from := pos + Vector3(-600, 0, 300)
			for i in 3:
				var off := Vector3(randf_range(-10, 10), 0, randf_range(-10, 10))
				var land := func() -> void:
					vfx.explode(pos + off, 0.9)
					_hit(e, 1)
				var shoot := func() -> void:
					sound.play3d("artillery_far", from, 2.0, 120.0)
					vfx.fly(from, pos + off, 7.0, 380.0, Color(1, 0.8, 0.5, 0.5), land, false)
				get_tree().create_timer(i * 0.9 + 0.2, false).timeout.connect(shoot)
		1:
			hud.subtitle("「火箭連收到，座標確認，發射。」", 4.0)
			var launch := Vector3(City.COAST_X + 400.0, 2, player.global_position.z + 900.0)
			sound.play3d("missile_launch", launch, 8.0, 400.0)
			for i in 2:
				var land2 := func() -> void:
					vfx.explode(pos, 1.6)
					_hit(e, 2)
				var aim := pos + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
				var shoot2 := func() -> void:
					vfx.fly(launch, aim, 9.0, 900.0, Color(1, 0.7, 0.35, 1), land2)
				get_tree().create_timer(i * 1.4 + 0.05, false).timeout.connect(shoot2)
		2:
			hud.subtitle("「劍翔起飛，正在找目標⋯⋯鎖定，俯衝。」", 5.0)
			var from2 := player.global_position + Vector3(0, 60, 0)
			sound.play3d("jet_flyby", from2, -6.0, 30.0, 1.6)
			var land3 := func() -> void:
				vfx.explode(pos, 1.1)
				_hit(e, 2)
			vfx.fly(from2, pos, 11.0, 120.0, Color(1, 0.9, 0.6, 0.8), land3, false)
		3:
			hud.subtitle("「第二班，從左邊巷子包過去，注意頂樓。」", 5.0)
			var contact := func() -> void:
				sound.play3d("ciws_burst", pos, -4.0, 60.0, 1.4)
				_hit(e, 1)
				if enemies.has(e):
					hud.subtitle("「班長回報，有接觸，對方還在抵抗。」", 4.0)
				else:
					hud.subtitle("「班長回報，清除完畢，沒有傷亡。」", 4.0)
			get_tree().create_timer(9.0, false).timeout.connect(contact)

func _hit(e: Dictionary, dmg: int) -> void:
	if not enemies.has(e):
		return
	e["hp"] = int(e["hp"]) - dmg
	if int(e["hp"]) <= 0:
		(e["node"] as Node3D).queue_free()
		enemies.erase(e)
		score += 1
		hud.subtitle("「目標清除。」", 3.0)

func _ambient_event() -> void:
	var p := player.global_position
	var r := randf()
	if r < 0.3:
		# a fighter pair goes over the city
		var from := p + Vector3(randf_range(-800, 800), 240, -1400)
		sound.play3d("jet_flyby", p + Vector3(0, 200, 0), 2.0, 150.0)
		var nothing := func() -> void: pass
		vfx.fly(from, from + Vector3(0, 30, 2800), 9.0, 0.0, Color(1, 0.4, 0.3, 0.8), nothing, false)
	elif r < 0.6:
		# a missile hits somewhere in the city, far enough to see and late enough to hear
		var hit := p + Vector3(randf_range(-900, 900), 0, randf_range(-900, 900))
		hit.x = maxf(hit.x, City.COAST_X + 50.0)
		if hit.distance_to(p) < 250.0:
			hit = p + (hit - p).normalized() * 320.0
		var from2 := hit + Vector3(-3000, 1500, 0)
		var boom := func() -> void: vfx.explode(hit, 2.0)
		vfx.fly(from2, hit, 8.0, 0.0, Color(1, 0.75, 0.4, 1), boom)
		# the air defence answers from the harbour
		var site := Vector3(City.COAST_X + 200.0, 2, p.z + randf_range(-500, 500))
		var sky := site + Vector3(-1800, 1400, randf_range(-400, 400))
		var pop := func() -> void: vfx.far_flash(sky)
		var answer := func() -> void:
			sound.play3d("missile_launch", site, 6.0, 300.0)
			vfx.fly(site, sky, 6.0, 300.0, Color(1, 0.85, 0.6, 1), pop)
		get_tree().create_timer(3.0, false).timeout.connect(answer)
	elif r < 0.8:
		vfx.far_flash(p + Vector3(randf_range(-2500, 2500), 0, randf_range(-2500, 2500)))
	else:
		sound.play3d("ciws_burst", Vector3(City.COAST_X + 10.0, 10, p.z - 300), 2.0, 200.0)
