class_name Campaign
extends Node3D
## The war: pick a branch, hold Kaohsiung harbour wave after wave, day after day.
## Every fourth wave is the 殲滅台北計畫 strike. The war has no last day.

signal ended_battle

var ui: WarUI
var vfx: VFX
var sound: Sound
var weather: Weather
var cam: BattleCam
var focus_node := Node3D.new()

var running := false
var branch := ""
var B: Dictionary = {}
var allies: Array = []
var reactions: Array = []
var contacts: Array = []
var wave := -1
var wave_of_day := 0
var day := 1
var _siren_played := false
var kills := 0
var evac := 0.0
var khh := 0.0
var tpe := 0.0
var battles := 0
var reinforce := 0
var shots_fired := 0
var shots_hit := 0
var resting := false
var battle: Dictionary = {}
var _next_wave_t := -1.0
var _amb_t := 4.0
var _next_id := 1
var _night_due := false
var _time := 0.0
var _label_font: Font

const ALLY_POS := {
	"army": [Vector3(-1128, 0.4, -70), Vector3(-1124, 0.4, 10), Vector3(-1128, 0.4, 90)],
	"navy": [Vector3(-1480, 0, -60), Vector3(-1420, 0, 40), Vector3(-1380, 38, 120)],
	"air": [Vector3(-1500, 260, -40), Vector3(-1440, 290, 60), Vector3(-1560, 240, 140)],
}

func _ready() -> void:
	add_child(focus_node)
	focus_node.position = Vector3(-1000, 0, 0)
	_label_font = UIStyle.font()

# ------------------------------------------------------------ setup

func begin(key: String) -> void:
	branch = key
	B = OOB.BRANCHES[key]
	_siren_played = false
	for a in allies:
		(a["node"] as Node3D).queue_free()
	allies.clear()
	var units: Array = B["units"]
	for i in units.size():
		var u: Dictionary = units[i]
		var n := _ally_model(u["model"], i)
		add_child(n)
		var pos: Vector3 = ALLY_POS[key][i]
		n.global_position = pos
		n.rotation.y = PI  # face west, out to sea
		var tag := Label3D.new()
		tag.font = _label_font
		tag.font_size = 30
		tag.outline_size = 8
		tag.modulate = Color(0.55, 0.82, 1.0)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.fixed_size = true
		tag.pixel_size = 0.001
		tag.text = String(u["name"]).get_slice(" ", 0)
		n.add_child(tag)
		tag.position = Vector3(0, float(n.get_meta("H", 10.0)) + 22.0, 0)
		allies.append({"name": u["name"], "model": u["model"], "hp": float(u["hp"]), "max": float(u["hp"]), "alive": true,
			"status": {}, "cds": {}, "skills": u["skills"], "node": n, "anchor": pos, "idx": i})
	reactions.clear()
	for r: Dictionary in B["reactions"]:
		var rr := r.duplicate()
		rr["left"] = int(r["charges"])
		reactions.append(rr)
	wave = -1
	wave_of_day = 0
	day = 1
	kills = 0
	evac = 0.0
	khh = 0.0
	tpe = 0.0
	running = true
	resting = false
	weather.auto_day = 1.0
	weather.set_rain(0.7)
	cam.overview()
	ui.show_play()
	_mission()
	ui.banner(B["name"], B["ready"], true, 4.0)
	_say(OOB.CMD, "全體注意，這裡是作戰中心。共軍艦機正朝高雄外海接近，各單位依計畫接敵。", 6.0)
	_next_wave_t = 7.0

func stop() -> void:
	running = false

func _ally_model(model: String, i: int) -> Node3D:
	match model:
		"hf", "tk3", "rt2000":
			return Models.ground(model)
		"kangding", "tuojiang":
			return Models.vessel(model, false)
		"s70":
			return Models.heli("s70", false)
	return Models.flight(model, 2, false)

func _enemy_model(def: Dictionary) -> Node3D:
	var m: String = def["model"]
	match m:
		"t054a", "t052d", "t055", "t075":
			return Models.vessel(m, true)
		"rv":
			return Models.rv_cluster(int(def.get("n", 6)))
	return Models.flight(m, int(def.get("n", 2)), true)

# ------------------------------------------------------------ waves

func start_wave() -> void:
	wave += 1
	var defs := OOB.wave_def(wave)
	var sc := OOB.wave_scale(wave)
	var tp := OOB.is_taipei_wave(wave)
	for k: String in defs:
		_spawn_contact(k, sc)
	_mission()
	if tp:
		ui.banner("殲滅台北計畫", "共軍啟動聯合火力打擊，彈道飛彈飛向台北。攔下它們。", false, 5.0)
		sound.play2d("pws_alert", -2.0, "SFX")
		Settings.vibrate(900)
		_say(OOB.RADAR, "偵測到大量彈道飛彈升空，目標台北！重複，目標台北！", 6.0)
	else:
		ui.banner(OOB.wave_name(wave), "開戰第%s天．%s" % [OOB.zh(day), "敵軍接近中，點紅點下達對策"], false, 3.5)
		if not _siren_played:
			_siren_played = true
			sound.play_siren("siren_air_raid")
		_say(OOB.RADAR, "雷達發現新目標，共 %d 批，正向港區接近。" % defs.size(), 5.0)
	ui.news(OOB.wave_news(wave, defs))

func _spawn_contact(key: String, sc: Vector2) -> void:
	var def: Dictionary = OOB.ENEMY[key]
	var n := _enemy_model(def)
	add_child(n)
	var air: bool = def["domain"] == "air"
	var ballistic := bool(def.get("ballistic", false))
	var z := randf_range(-700, 700)
	var start := Vector3(-4300, 0, z)
	var arena := Vector3(-2500, 0, clampf(z * 0.35, -250, 250))
	if air:
		start.y = 380.0
		arena = Vector3(-2250, 320, clampf(z * 0.3, -220, 220))
	if ballistic:
		start = Vector3(-4600, 1800, z - 800)
		arena = Vector3(-2600, 900, clampf(z * 0.3, -200, 200))
	n.global_position = start
	var hp := float(def["hp"]) * sc.x
	var marker := Label3D.new()
	marker.font = _label_font
	marker.font_size = 34
	marker.outline_size = 9
	marker.modulate = Color(1.0, 0.32, 0.26)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.fixed_size = true
	marker.pixel_size = 0.0011
	marker.render_priority = 10
	add_child(marker)
	var dot := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	dot.mesh = q
	var dm := U.glow_material(Color(1, 0.12, 0.06), 4.0)
	dm.no_depth_test = true
	dm.fixed_size = true
	dot.material_override = dm
	dot.scale = Vector3.ONE * 0.05
	add_child(dot)
	var c := {"id": _next_id, "key": key, "def": def, "hp": hp, "max": hp, "dmg_mul": sc.y, "node": n, "start": start, "arena": arena,
		"t": 0.0, "eta": float(def["eta"]), "delay": 0.0, "tracked": false, "alive": true, "marker": marker, "dot": dot, "acc_bonus": 0.0, "jammed": 0, "phase": randf() * TAU}
	_next_id += 1
	contacts.append(c)
	_face(n, arena - start)

func _face(n: Node3D, dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		n.rotation.y = atan2(-dir.z, dir.x)

func alive_contacts() -> Array:
	return contacts.filter(func(c: Dictionary) -> bool: return c["alive"])

func alive_allies() -> Array:
	return allies.filter(func(a: Dictionary) -> bool: return a["alive"])

func _mission() -> void:
	ui.mission({"day": day, "wave": maxi(1, wave + 1), "enemy": alive_contacts().size(), "evac": evac, "khh": khh, "tpe": tpe,
		"tpe_hot": tpe > 0.0 or OOB.is_taipei_wave(maxi(0, wave)), "kills": kills})
	var list: Array = []
	for c: Dictionary in alive_contacts():
		var d: Dictionary = c["def"]
		list.append({"id": c["id"], "name": d["name"], "domain": "彈道" if d.get("ballistic", false) else ("海" if d["domain"] == "sea" else "空"),
			"km": int(lerpf(140.0, 24.0, float(c["t"]))), "eta": int(maxf(0.0, (1.0 - float(c["t"])) * float(c["eta"]) + float(c["delay"]))),
			"hp": float(c["hp"]) / float(c["max"]), "tracked": c["tracked"]})
	ui.set_contacts(list)

# ------------------------------------------------------------ per frame

func _process(dt: float) -> void:
	_time += dt
	if not running:
		return
	_animate(dt)
	if resting:
		return
	if battle.is_empty():
		for c: Dictionary in contacts:
			if not c["alive"]:
				continue
			if float(c["delay"]) > 0.0:
				c["delay"] = float(c["delay"]) - dt
				continue
			c["t"] = minf(1.0, float(c["t"]) + dt / float(c["eta"]))
			if float(c["t"]) >= 1.0:
				run_battle(c, "forced")
				break
		if _next_wave_t > 0.0:
			_next_wave_t -= dt
			if _next_wave_t <= 0.0:
				start_wave()
	for c: Dictionary in contacts:
		if not c["alive"]:
			continue
		var n: Node3D = c["node"]
		var e := _ease(float(c["t"]))
		var p: Vector3 = (c["start"] as Vector3).lerp(c["arena"], e)
		var dom: String = c["def"]["domain"]
		if dom == "air":
			p += Vector3(0, sin(_time * 0.7 + float(c["phase"])) * 8.0, cos(_time * 0.5 + float(c["phase"])) * 20.0)
		if battle.has("contact") and battle["contact"]["id"] == c["id"]:
			p = c["arena"]
			if dom == "air" and not c["def"].get("ballistic", false):
				var ph := _time * 0.25 + float(c["phase"])
				p += Vector3(cos(ph) * 160.0, sin(ph * 2.0) * 12.0, sin(ph) * 160.0)
				_face(n, Vector3(-sin(ph), 0, cos(ph)))
		if dom == "sea":
			n.rotation.z = sin(_time * 0.6 + float(c["phase"])) * 0.012
			n.rotation.x = sin(_time * 0.45 + float(c["phase"])) * 0.02
		n.global_position = n.global_position.lerp(p, 1.0 - exp(-dt * 3.0))
		var lbl: Label3D = c["marker"]
		var d: Dictionary = c["def"]
		var h := float(n.get_meta("H", 20.0))
		lbl.global_position = n.global_position + Vector3(0, h + 40.0 + float(int(c["id"]) % 3) * 26.0, 0)
		var km := int(lerpf(140.0, 24.0, float(c["t"])))
		lbl.text = "%s　%d 公里" % [String(d["name"]).replace("共軍 ", "").replace("火箭軍 ", "").get_slice(" ", 0), km]
		(c["dot"] as Node3D).global_position = n.global_position + Vector3(0, h + 14.0, 0)
	_amb_t -= dt
	if _amb_t <= 0.0:
		_amb_t = randf_range(3.0, 9.0)
		_ambient()
	if Engine.get_process_frames() % 30 == 0:
		_mission()

func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t) * 0.4 + t * 0.6

func _animate(dt: float) -> void:
	for a: Dictionary in allies:
		var n: Node3D = a["node"]
		if n.has_meta("radar"):
			(n.get_meta("radar") as Node3D).rotation.y += dt * 1.6
		if n.has_meta("rotor"):
			(n.get_meta("rotor") as Node3D).rotation.y += dt * 24.0
		if not a["alive"]:
			continue
		var anchor: Vector3 = a["anchor"]
		match a["model"]:
			"f16v", "idf", "m2000":
				var ph := _time * 0.22 + float(a["idx"]) * 2.1
				var p := anchor + Vector3(cos(ph) * 140.0, sin(ph * 2.0) * 10.0, sin(ph) * 90.0)
				n.global_position = p
				_face(n, Vector3(-sin(ph) * 140.0, 0, cos(ph) * 90.0))
				n.rotation.x = 0.35
			"s70":
				n.global_position = anchor + Vector3(sin(_time * 0.3) * 12.0, sin(_time * 0.9) * 1.5, cos(_time * 0.3) * 8.0)
			"kangding", "tuojiang":
				n.rotation.z = sin(_time * 0.6 + float(a["idx"])) * 0.015
				n.rotation.x = sin(_time * 0.45 + float(a["idx"])) * 0.025
				n.global_position.y = sin(_time * 0.8 + float(a["idx"])) * 0.4
	for c: Dictionary in contacts:
		if not is_instance_valid(c["node"]):
			continue
		var n2: Node3D = c["node"]
		if n2.has_meta("radar"):
			(n2.get_meta("radar") as Node3D).rotation.y += dt * 1.4
		if n2.has_meta("members") and c["key"] == "df15":
			for mm: Node3D in n2.get_meta("members"):
				mm.rotation.z = -0.6

func _ambient() -> void:
	# fighting elsewhere on the coast: flashes, tracers, a jet passing
	var r := randf()
	if r < 0.45:
		vfx.far_flash(Vector3(randf_range(-3800, -2600), 0, randf_range(-2600, 2600)))
	elif r < 0.75:
		var a := Vector3(-1140, 2, randf_range(-600, 600))
		_tracers(a, a + Vector3(randf_range(-600, -200), randf_range(300, 600), randf_range(-200, 200)), 1.4)
	else:
		sound.play2d("jet_flyby", -8.0, "SFX", randf_range(0.9, 1.1))

# ------------------------------------------------------------ strategy on a contact

func contact_by_id(id: int) -> Dictionary:
	for c: Dictionary in contacts:
		if c["id"] == id and c["alive"]:
			return c
	return {}

func open_strat(id: int) -> void:
	if not battle.is_empty() or resting:
		return
	var c := contact_by_id(id)
	if c.is_empty():
		return
	sound.play2d("ui_click", -4.0)
	var d: Dictionary = c["def"]
	var km := int(lerpf(140.0, 24.0, float(c["t"])))
	var eta := int(maxf(0.0, (1.0 - float(c["t"])) * float(c["eta"]) + float(c["delay"])))
	var info := "%s．距離 %d 公里．約 %d 秒後接敵\n估計戰力 %s．我軍：%s" % ["海上" if d["domain"] == "sea" else "空中", km, eta, str(int(c["max"])) if c["tracked"] else "不明", B["name"]]
	var opts: Array = []
	for s: Dictionary in OOB.STRATS:
		opts.append({"name": B["strike"] if s["id"] == "strike" else s["name"], "desc": s["desc"]})
	ui.show_strat(id, d["name"], d["en"], info, opts)
	cam.shot((c["node"] as Node3D).global_position + Vector3(260, 90, 180), (c["node"] as Node3D).global_position, 3.0)

func choose_strat(id: int, i: int) -> void:
	var c := contact_by_id(id)
	ui.hide_strat()
	if c.is_empty():
		return
	var s: Dictionary = OOB.STRATS[i]
	match s["id"]:
		"track":
			c["delay"] = float(c["delay"]) + 20.0
			c["tracked"] = true
			c["acc_bonus"] = 0.1
			_say(OOB.RADAR, "持續追蹤%s，資料已傳給各單位。" % c["def"]["name"], 4.0)
		"jam":
			c["delay"] = float(c["delay"]) + 12.0
			c["jammed"] = 3
			_say("電戰中心", "對%s實施電子干擾，敵方火控受到壓制。" % c["def"]["name"], 4.0)
		"evac":
			evac = minf(100.0, evac + 20.0)
			_say(OOB.CIV, "港區周邊民眾正在進入避難所，疏散到 %d%%。" % int(evac), 4.0)
		"strike":
			run_battle(c, "preempt")
		"flank":
			run_battle(c, "flank")
	_mission()

# ------------------------------------------------------------ battle

func wait(sec: float) -> void:
	await get_tree().create_timer(sec / float(Settings.get_v("battle_speed")), false).timeout

func ally_center() -> Vector3:
	var s := Vector3.ZERO
	var n := 0
	for a: Dictionary in alive_allies():
		s += (a["node"] as Node3D).global_position
		n += 1
	return s / maxf(1.0, n) if n > 0 else Vector3(-1300, 0, 0)

func enemy_point(c: Dictionary, jitter := false) -> Vector3:
	var n: Node3D = c["node"]
	var p := n.global_position + Vector3(0, float(n.get_meta("H", 20.0)) * 0.35, 0)
	if jitter:
		var L := float(n.get_meta("L", 60.0))
		p += Vector3(randf_range(-0.3, 0.3) * L, randf_range(0.0, 4.0), randf_range(-0.08, 0.08) * L)
	return p

func ally_point(a: Dictionary) -> Vector3:
	var n: Node3D = a["node"]
	return n.global_position + Vector3(0, float(n.get_meta("H", 6.0)) * 0.35, 0)

func muzzle(a: Dictionary) -> Vector3:
	var n: Node3D = a["node"]
	if n.has_meta("members"):
		var ms: Array = n.get_meta("members")
		return (ms[randi() % ms.size()] as Node3D).global_position
	return n.to_global(n.get_meta("muzzle", Vector3(0, 5, 0)))

func run_battle(c: Dictionary, mode: String) -> void:
	if not battle.is_empty():
		return
	battles += 1
	var def: Dictionary = c["def"]
	c["t"] = 1.0
	c["delay"] = 0.0
	battle = {"contact": c, "mode": mode, "round": 1, "team": {}, "estatus": {}, "preempt": mode == "preempt", "intent": {}}
	if int(c["jammed"]) > 0:
		battle["estatus"]["jam"] = 3
	if mode == "flank":
		battle["estatus"]["vuln"] = 99
	for a: Dictionary in allies:
		a["status"] = {}
	var title: String = {"forced": "敵軍突襲", "preempt": B["strike"], "flank": "誘敵包夾"}.get(mode, "交戰開始")
	ui.banner(title, "ENGAGEMENT．%s" % def["en"], mode == "preempt", 2.4)
	sound.play2d("pws_alert", -10.0, "SFX", 1.3)
	var line: String = {"forced": "警告，%s已進入攻擊範圍，對港區發動突襲！" % def["name"], "preempt": "%s，全部單位開火！" % B["strike"], "flank": "誘敵成功，%s已進入包夾範圍。" % def["name"]}.get(mode, "與%s接戰。" % def["name"])
	_say(OOB.CMD, line, 4.0)
	ui.show_battle(_ally_view(-1), _enemy_view())
	ui.log_line("與 %s 交戰" % def["name"])
	cam.frame(ally_center(), c["arena"])
	await wait(2.6)
	if mode == "forced":
		ui.log_line("%s 搶先攻擊港區！" % def["name"])
		for i in 2:
			var tgt := _city_point()
			var sh := _shoot("missile", "yj", "arc", enemy_point(c), tgt, 3.0)
			sh.arrived.connect(func(p: Vector3, _x: bool) -> void:
				_city_hit(p, 5.0))
			await wait(0.5)
		await wait(2.5)
	await _battle_loop()

func _battle_loop() -> void:
	var c: Dictionary = battle["contact"]
	var enemy_first: bool = battle["mode"] == "flank" or battle["mode"] == "forced"
	battle["intent"] = _pick_attack(c)
	ui.update_enemy(_enemy_view())
	if enemy_first:
		ui.turn_label("第 %d 回合．敵方行動" % battle["round"])
		await _enemy_turn()
		if _check_end():
			await _finish()
			return
	while true:
		ui.turn_label("第 %d 回合．我方行動" % battle["round"])
		for i in allies.size():
			var a: Dictionary = allies[i]
			if not a["alive"]:
				continue
			ui.update_allies(_ally_view(i))
			ui.log_line("%s 待命，請下達指令" % a["name"])
			var k := await _ask_command(a)
			if k == 2:
				a["status"]["guard"] = 1
				ui.log_line("%s 進入防禦姿態" % a["name"])
				_pop(ally_point(a) + Vector3(0, 20, 0), "防禦", Color(0.6, 0.85, 1.0))
				await wait(0.7)
			else:
				await _ally_action(a, a["skills"][k])
			ui.update_enemy(_enemy_view())
			if float(c["hp"]) <= 0.0:
				await _finish()
				return
		ui.update_allies(_ally_view(-1))
		battle["preempt"] = false
		ui.turn_label("第 %d 回合．敵方行動" % battle["round"])
		await wait(0.6)
		await _enemy_turn()
		if _check_end():
			await _finish()
			return
		_end_round()

func _ask_command(a: Dictionary) -> int:
	var opts: Array = []
	var skills: Array = a["skills"]
	var dom := _dom(battle["contact"])
	for s: Dictionary in skills:
		var cd := int(a["cds"].get(s["name"], 0))
		var vs := 1.0
		if s.has("dmg"):
			vs = float(s["vs"][dom])
		opts.append({"name": s["name"], "desc": s["desc"], "cd": cd, "weak": vs < 0.5 and s.has("dmg")})
	opts.append({"name": "防禦", "desc": "本回合受到的傷害減少", "cd": 0, "weak": false})
	if Settings.get_v("auto_battle"):
		await wait(0.6)
		var best := 2
		var bv := 0.0
		for i in skills.size():
			if int(opts[i]["cd"]) > 0:
				continue
			var s2: Dictionary = skills[i]
			var v := 0.6 if not s2.has("dmg") else float(s2["vs"][dom]) * (float(s2["dmg"][0]) + float(s2["dmg"][1])) * 0.5 * float(s2["hits"])
			if v > bv:
				bv = v
				best = i
		return best
	ui.ask_command(a["name"], opts)
	var k: int = await ui.command_chosen
	return k

func _dom(c: Dictionary) -> String:
	var d: Dictionary = c["def"]
	return "ballistic" if d.get("ballistic", false) else String(d["domain"])

func _check_end() -> bool:
	return float(battle["contact"]["hp"]) <= 0.0 or alive_allies().is_empty()

func _end_round() -> void:
	battle["round"] = int(battle["round"]) + 1
	for o: Dictionary in [battle["estatus"], battle["team"]]:
		for k in o.keys():
			if k in ["vuln", "shield", "cover", "spot"]:
				continue
			o[k] = int(o[k]) - 1
			if int(o[k]) <= 0:
				o.erase(k)
	for a: Dictionary in allies:
		a["status"].erase("guard")
		for s in a["cds"].keys():
			a["cds"][s] = int(a["cds"][s]) - 1
			if int(a["cds"][s]) <= 0:
				a["cds"].erase(s)
	battle["intent"] = _pick_attack(battle["contact"])
	ui.update_enemy(_enemy_view())
	ui.update_allies(_ally_view(-1))

func _pick_attack(c: Dictionary) -> Dictionary:
	var atks: Array = c["def"]["attacks"]
	var tot := 0.0
	for x: Dictionary in atks:
		tot += float(x["w"])
	var r := randf() * tot
	for x: Dictionary in atks:
		r -= float(x["w"])
		if r <= 0.0:
			return x
	return atks[0]

func _roll(d: Array) -> float:
	return randf_range(float(d[0]), float(d[1]))

func _weather_acc() -> float:
	return lerpf(0.92, 1.0, clampf(1.6 - weather.rain_amount, 0.0, 1.0))

func _ally_action(a: Dictionary, s: Dictionary) -> void:
	var c: Dictionary = battle["contact"]
	var es: Dictionary = battle["estatus"]
	var dom := _dom(c)
	if int(s["cd"]) > 0:
		a["cds"][s["name"]] = int(s["cd"]) + 1
	var kind: String = s["kind"]
	if kind == "buff":
		match s["effect"]:
			"shield":
				battle["team"]["shield"] = 1
				ui.log_line("區域防空傘展開，下次敵方攻擊減傷")
			"evade":
				battle["team"]["evade"] = 2
				ui.log_line("煙幕施放，全隊閃避提升")
				for x: Dictionary in alive_allies():
					_smoke(ally_point(x), 1.6)
			"cover":
				battle["team"]["cover"] = 1
				ui.log_line("攔截機進入掩護位置")
		_ring(ally_point(a), Color(0.4, 0.8, 1.0))
		_say(a["name"], s["name"] + "。", 2.5)
		await wait(1.1)
		return
	if kind == "ew":
		_ring(enemy_point(c), Color(0.7, 0.4, 1.0))
		if s["effect"] == "jam":
			es["jam"] = 3
			ui.log_line("%s：%s，敵方火控受擾" % [a["name"], s["name"]])
			_pop(enemy_point(c) + Vector3(0, 30, 0), "干擾", Color(0.75, 0.6, 1.0))
		else:
			es["mark"] = 3
			ui.log_line("%s：%s，目標已鎖定" % [a["name"], s["name"]])
			_pop(enemy_point(c) + Vector3(0, 30, 0), "標定", Color(0.75, 0.6, 1.0))
		_say(a["name"], s["name"] + "。", 2.5)
		await wait(1.2)
		return
	ui.log_line("%s：%s" % [a["name"], s["name"]])
	var msl := kind in ["missile", "interceptor", "rocket"]
	_say(a["name"], ("%s，發射！" % s["name"]) if msl else ("魚雷入水！" if kind == "torpedo" else s["name"] + "！"), 2.5)
	var from := muzzle(a)
	var to := enemy_point(c)
	var first := true
	var vs := float(s["vs"][dom])
	var pending := [0]
	var hits := int(s["hits"])
	if Settings.get_v("battle_cam"):
		var back := (from - to).normalized()
		cam.shot(from + back * 70.0 + Vector3(0, 22, 0) + back.cross(Vector3.UP) * 30.0, to, 1.4)
	for h in hits:
		var acc := (float(s["acc"]) + float(c["acc_bonus"]) - (0.12 if battle["team"].has("jammed") else 0.0)) * _weather_acc()
		var hit := randf() < acc
		var tgt := enemy_point(c, true)
		if not hit:
			tgt += Vector3(randf_range(-40, 40), -tgt.y + 0.5 if dom == "sea" else randf_range(-30, 30), randf_range(-40, 40))
		shots_fired += 1
		var dur := _flight_time(kind, String(s["profile"]), from, tgt)
		var sh := _shoot(kind, String(s["look"]), String(s["profile"]), from + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), tgt, dur)
		if first and msl and Settings.get_v("battle_cam") and hits <= 3:
			_follow_later(sh, 1.2, dur)
		first = false
		pending[0] += 1
		var big := msl or kind == "torpedo"
		sh.arrived.connect(func(p: Vector3, _x: bool) -> void:
			pending[0] -= 1
			if not hit:
				vfx.explode(p, 0.5)
				_pop(p + Vector3(0, 14, 0), "未命中", Color(0.8, 0.8, 0.8))
				return
			shots_hit += 1
			var d := _roll(s["dmg"]) * vs
			if battle.get("preempt", false):
				d *= 1.3
			if es.has("mark"):
				d *= 1.25
			if es.has("vuln"):
				d *= 1.35
			var crit := randf() < 0.12
			if crit:
				d *= 1.5
			d = roundf(d)
			c["hp"] = float(c["hp"]) - d
			vfx.explode(p, 1.6 if big else 0.8)
			cam.shake(0.25 if big else 0.1)
			_pop(p + Vector3(0, 18, 0), ("暴擊 %d" % d) if crit else str(int(d)), Color(1.0, 0.85, 0.3) if crit else Color(1, 1, 1))
			if s.get("effect", "") == "suppress":
				es["suppress"] = 2
			if s.get("effect", "") == "mark":
				es["mark"] = 3
			if c["def"]["domain"] == "sea" and float(c["hp"]) < float(c["max"]) * 0.6 and not (c["node"] as Node3D).has_meta("burning"):
				(c["node"] as Node3D).set_meta("burning", true)
				_burn(c["node"], Vector3(randf_range(-0.2, 0.2) * float((c["node"] as Node3D).get_meta("L", 100.0)), 10, 0))
			ui.update_enemy(_enemy_view()))
		if kind == "rocket":
			sound.play3d("missile_launch", from, -6.0, 80.0, randf_range(1.2, 1.5))
		await wait(0.12 if kind == "rocket" else 0.45)
	while pending[0] > 0:
		await get_tree().process_frame
	if Settings.get_v("battle_cam"):
		cam.shot(enemy_point(c) + Vector3(220, 70, 160), enemy_point(c), 1.6)
	await wait(0.8)

func _follow_later(sh: Node3D, delay: float, dur: float) -> void:
	await wait(delay)
	if is_instance_valid(sh):
		cam.follow(sh, maxf(0.5, dur - delay - 0.2), 36.0)

func _flight_time(kind: String, profile: String, a: Vector3, b: Vector3) -> float:
	var d := a.distance_to(b)
	var v := 360.0
	match kind:
		"shell":
			v = 700.0
		"rocket":
			v = 420.0
		"torpedo":
			v = 220.0
		"ballistic":
			v = 520.0
	if profile == "sprint":
		v *= 1.35
	return clampf(d / v, 1.2, 6.0)

func _enemy_turn() -> void:
	var c: Dictionary = battle["contact"]
	var es: Dictionary = battle["estatus"]
	var atk: Dictionary = battle["intent"] if not (battle["intent"] as Dictionary).is_empty() else _pick_attack(c)
	battle["intent"] = {}
	ui.update_enemy(_enemy_view())
	var def: Dictionary = c["def"]
	if atk["kind"] == "ew":
		ui.log_line("%s：%s" % [def["name"], atk["name"]])
		_ring(ally_center() + Vector3(0, 20, 0), Color(1.0, 0.3, 0.3))
		battle["team"]["jammed"] = 2
		_pop(ally_center() + Vector3(0, 40, 0), "我方命中下降", Color(1.0, 0.5, 0.4))
		_say("作戰中心", "敵方電子干擾，我方雷達受擾。", 3.0)
		await wait(1.4)
		return
	if atk["kind"] == "spot":
		ui.log_line("%s：%s" % [def["name"], atk["name"]])
		es["spot"] = 1
		_ring(ally_center() + Vector3(0, 20, 0), Color(1.0, 0.3, 0.3))
		_say("作戰中心", "敵方無人機正在標定我方位置。", 3.0)
		await wait(1.2)
		return
	var alive := alive_allies()
	var targets: Array = alive if atk["all"] else [alive[randi() % alive.size()]]
	ui.log_line("警告：%s 發動 %s" % [def["name"], atk["name"]])
	_say("作戰中心", "敵方%s，來襲！" % atk["name"], 2.5)
	sound.play2d("pws_alert", -14.0, "SFX", 1.6)
	var names: Array = []
	for t: Dictionary in targets:
		names.append(t["name"])
	var choice := await _ask_reaction(atk, names)
	var rx: Dictionary = {}
	if choice >= 0:
		rx = reactions[choice]
		rx["left"] = int(rx["left"]) - 1
	var blocked := false
	var reduce := 0.0
	if not rx.is_empty():
		var ch := minf(0.95, float(rx["chance"]) + (0.25 if float(rx["chance"]) < 1.0 and battle["team"].has("cover") else 0.0))
		battle["team"].erase("cover")
		var ok := randf() < ch
		if bool(rx["full"]):
			if ok:
				blocked = true
			else:
				reduce = float(rx.get("fail", 0.0))
		else:
			reduce = float(rx.get("reduce", 0.0))
		ui.log_line("%s：%s" % [rx["name"], "成功" if (blocked or not bool(rx["full"])) else "未完全成功"])
	if battle["team"].has("shield"):
		reduce = minf(0.9, reduce + 0.45)
		battle["team"].erase("shield")
	var dmg_mul := float(c["dmg_mul"])
	if es.has("suppress"):
		dmg_mul *= 0.8
	var acc_mul := 0.7 if es.has("jam") else 1.0
	if es.has("spot"):
		acc_mul *= 1.15
		es.erase("spot")
	var kind: String = atk["kind"]
	var pending := [0]
	var from := enemy_point(c)
	var city_hits := 0
	for t: Dictionary in targets:
		for h in int(atk["hits"]):
			var to := ally_point(t)
			var city := bool(atk["city"]) and h % 2 == 1
			if city:
				to = Vector3(randf_range(-600, 600), 0, -5200)
				city_hits += 1
			var dur := _flight_time(kind, String(atk["profile"]), from, to)
			var sh := _shoot(kind, "df" if kind == "ballistic" else ("shell" if kind == "shell" else "yj"), String(atk["profile"]), from, to, dur)
			if blocked and not city:
				sh.cut = randf_range(0.7, 0.85)
				_counter(rx, t, sh, dur)
			elif city and not rx.is_empty() and rx.get("fx", "") in ["sam"] and randf() < 0.5:
				sh.cut = 0.55
			var hit := randf() < float(atk["acc"]) * acc_mul
			pending[0] += 1
			sh.arrived.connect(func(p: Vector3, intercepted: bool) -> void:
				pending[0] -= 1
				if intercepted:
					vfx.explode(p, 0.9)
					_pop(p + Vector3(0, 16, 0), "攔截", Color(0.5, 0.9, 1.0))
					return
				if city:
					tpe = minf(100.0, tpe + randf_range(2.0, 4.0))
					ui.log_line("台北遭到命中，受損 %d%%" % int(tpe))
					return
				if not hit or (battle["team"].has("evade") and randf() < 0.3):
					vfx.explode(p + Vector3(randf_range(-30, 30), -p.y + 0.5, randf_range(-30, 30)), 0.6)
					_pop(p + Vector3(0, 16, 0), "閃避", Color(0.8, 0.9, 1.0))
					return
				var d := _roll(atk["dmg"]) * dmg_mul * (1.0 - reduce)
				if t["status"].has("guard"):
					d *= 0.6
				d = roundf(d)
				t["hp"] = maxf(0.0, float(t["hp"]) - d)
				vfx.explode(p, 1.2)
				cam.shake(0.4)
				Settings.vibrate(80)
				_pop(p + Vector3(0, 16, 0), "-%d" % d, Color(1.0, 0.45, 0.35))
				if float(t["hp"]) <= 0.0 and t["alive"]:
					_ally_down(t)
				ui.update_allies(_ally_view(-1)))
			if kind == "shell":
				await wait(0.15)
			else:
				await wait(0.35)
	if Settings.get_v("battle_cam") and targets.size() == 1:
		var tp: Vector3 = ally_point(targets[0])
		cam.shot(tp + (from - tp).normalized() * -120.0 + Vector3(0, 40, 60), tp, 2.4)
	while pending[0] > 0:
		await get_tree().process_frame
	if city_hits > 0:
		_say(OOB.RADAR, "有 %d 枚飛向台北，台北受損 %d%%。" % [city_hits, int(tpe)], 3.5)
	_mission()
	await wait(0.9)

func _ask_reaction(atk: Dictionary, names: Array) -> int:
	if Settings.get_v("auto_battle"):
		await wait(0.5)
		for i in reactions.size():
			if int(reactions[i]["left"]) > 0:
				return i
		return -1
	var opts: Array = []
	for r: Dictionary in reactions:
		opts.append({"name": r["name"], "desc": r["desc"], "left": r["left"]})
	ui.ask_reaction("敵方%s來襲" % atk["name"], "目標：" + "、".join(names), opts)
	var k: int = await ui.reaction_chosen
	return k

## Visible defence: interceptors, CIWS streams, flares, chaff or moving out of the way.
func _counter(rx: Dictionary, t: Dictionary, incoming: Node3D, dur: float) -> void:
	var fx: String = rx.get("fx", "")
	var at := ally_point(t)
	match fx:
		"sam":
			await wait(dur * 0.3)
			if is_instance_valid(incoming):
				var meet: Vector3 = incoming.call("point", incoming.get("cut"))
				_shoot("interceptor", "tk", "vls", muzzle(t), meet, dur * 0.45)
		"ciws":
			await wait(dur * 0.45)
			if is_instance_valid(incoming):
				var meet2: Vector3 = incoming.call("point", incoming.get("cut"))
				_tracers(at + Vector3(0, 10, 0), meet2, dur * 0.35)
				sound.play3d("ciws_burst", at, 4.0, 120.0)
		"flare":
			_flares(at)
		"chaff":
			_smoke(at + Vector3(0, 12, 0), 1.0)
		"smoke":
			_smoke(at, 1.8)
		"move":
			var n: Node3D = t["node"]
			var tw := create_tween()
			var off := Vector3(0, 0, randf_range(-60, 60))
			t["anchor"] = (t["anchor"] as Vector3) + off * 0.3
			if t["model"] in ["hf", "tk3", "rt2000", "kangding", "tuojiang"]:
				tw.tween_property(n, "global_position", n.global_position + off * 0.3, 2.0)

func _ally_down(a: Dictionary) -> void:
	a["alive"] = false
	var n: Node3D = a["node"]
	vfx.explode(n.global_position + Vector3(0, 4, 0), 2.2)
	_burn(n, Vector3(0, 4, 0))
	ui.log_line("%s 失去戰力" % a["name"])
	_say(a["name"], "我們被擊中了，失去戰力！", 3.0)
	var tw := create_tween()
	match a["model"]:
		"kangding", "tuojiang":
			tw.tween_property(n, "rotation:z", 0.12, 6.0)
		"f16v", "idf", "m2000", "s70":
			tw.tween_property(n, "global_position", Vector3(n.global_position.x, -2, n.global_position.z), 4.0)

func _finish() -> void:
	var c: Dictionary = battle["contact"]
	var def: Dictionary = c["def"]
	ui.hide_battle()
	if float(c["hp"]) <= 0.0:
		kills += 1
		c["alive"] = false
		ui.banner("%s 已擊毀" % def["name"].replace("共軍 ", "").replace("火箭軍 ", ""), "第 %d 回合結束戰鬥" % battle["round"], true, 3.0)
		_say(OOB.CMD, "目標擊毀，打得好。各單位回報損傷。", 3.5)
		await _destroy_contact(c)
	else:
		reinforce += 1
		khh = minf(100.0, khh + 8.0)
		ui.banner("我方部隊失去戰力", "增援部隊抵達港區，敵艦暫時後撤", false, 3.5)
		_say(OOB.CMD, "撐住，增援已經到了。所有單位重新編組。", 4.0)
		for a: Dictionary in allies:
			_revive(a, 0.6)
		c["t"] = 0.45
		for r: Dictionary in reactions:
			r["left"] = maxi(int(r["left"]), 1)
	battle = {}
	cam.overview()
	_mission()
	ended_battle.emit()
	if alive_contacts().is_empty():
		_wave_cleared()

func _destroy_contact(c: Dictionary) -> void:
	var n: Node3D = c["node"]
	(c["marker"] as Node3D).queue_free()
	(c["dot"] as Node3D).queue_free()
	var dom: String = c["def"]["domain"]
	if dom == "sea":
		for i in 3:
			vfx.explode(enemy_point(c, true), 2.0)
			await wait(0.35)
		_burn(n, Vector3(0, 8, 0))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(n, "rotation:z", 0.35, 14.0)
		tw.tween_property(n, "global_position:y", -40.0, 16.0)
		tw.chain().tween_callback(n.queue_free)
	else:
		var ms: Array = n.get_meta("members", [])
		for m: Node3D in ms:
			vfx.explode(m.global_position, 1.2)
			var tw2 := create_tween()
			tw2.tween_property(m, "position", m.position + Vector3(randf_range(-30, 30), -400, randf_range(-30, 30)), 5.0)
		await wait(0.6)
		get_tree().create_timer(5.5, false).timeout.connect(n.queue_free)

func _revive(a: Dictionary, frac: float) -> void:
	if not a["alive"]:
		var n: Node3D = a["node"]
		n.rotation.z = 0.0
		if n.has_meta("fire"):
			(n.get_meta("fire") as Node).queue_free()
			n.remove_meta("fire")
		a["alive"] = true
	a["hp"] = maxf(float(a["hp"]), float(a["max"]) * frac)

func _wave_cleared() -> void:
	wave_of_day += 1
	if wave_of_day >= OOB.WAVES_PER_DAY:
		sound.play_siren("siren_all_clear")
		get_tree().create_timer(3.2, false).timeout.connect(start_night)
		return
	for a: Dictionary in allies:
		_revive(a, 0.75)
	ui.banner("%s已擊退" % OOB.wave_name(wave), "開戰第%s天．補給完成，失去戰力的單位已修復" % OOB.zh(day), true, 3.5)
	_say(OOB.CMD, "本波共軍已擊退。補給完成，準備迎接下一波。", 4.0)
	_next_wave_t = 12.0

# ------------------------------------------------------------ night

func resume() -> void:
	_mission()
	if _night_due:
		_night_due = false
		start_night()

func start_night() -> void:
	if resting:
		return
	if process_mode == Node.PROCESS_MODE_DISABLED:
		_night_due = true
		return
	resting = true
	weather.auto_day = 0.0
	weather.set_rain([0.9, 1.5, 1.2][randi() % 3])
	var n := (day - 1) % OOB.STORY.size()
	var lines: Array = []
	var story: Array = OOB.STORY[n]
	for row: Array in story:
		var who: String = row[0]
		var txt = row[1]
		if who == "":
			lines.append([OOB.FRONT[branch], String(txt[branch])])
		else:
			lines.append([who, String(txt)])
	var stats := "今日擊退 %d 波．累計擊毀 %d．高雄受損 %d%%．台北受損 %d%%．增援 %d 次" % [OOB.WAVES_PER_DAY, kills, int(khh), int(tpe), reinforce]
	cam.shot(Vector3(-1060, 30, -220), Vector3(-1300, 10, 0), 9999.0)
	ui.show_night("開戰第%s天．夜間休整" % OOB.zh(day), stats, lines, "進入開戰第%s天" % OOB.zh(day + 1))
	sound.play2d("ui_click", -12.0, "SFX", 0.6)

func end_night() -> void:
	if not resting:
		return
	resting = false
	day += 1
	wave_of_day = 0
	tpe = maxf(0.0, tpe - 6.0)
	khh = maxf(0.0, khh - 4.0)
	for a: Dictionary in allies:
		_revive(a, 1.0)
		a["hp"] = a["max"]
	for r: Dictionary in reactions:
		r["left"] = int(r["charges"])
	weather.auto_day = 1.0
	weather.set_rain(0.7)
	cam.overview()
	ui.banner("開戰第%s天" % OOB.zh(day), "天亮了。雷達顯示對岸還有船團集結。", true, 4.0)
	ui.news(OOB.day_news(day, kills, tpe, khh))
	_next_wave_t = 8.0
	_mission()

# ------------------------------------------------------------ views for the UI

func _ally_view(active: int) -> Array:
	var out: Array = []
	for i in allies.size():
		var a: Dictionary = allies[i]
		var st: Array = []
		if a["status"].has("guard"):
			st.append("防禦")
		out.append({"name": a["name"], "hp": a["hp"], "max": a["max"], "alive": a["alive"], "active": i == active, "status": st})
	return out

func _enemy_view() -> Dictionary:
	if battle.is_empty():
		return {}
	var c: Dictionary = battle["contact"]
	var st: Array = []
	var names := {"jam": "受干擾", "mark": "已標定", "vuln": "被包夾", "suppress": "被壓制"}
	for k in battle["estatus"].keys():
		if names.has(k):
			st.append(names[k])
	var it: Dictionary = battle["intent"]
	return {"name": c["def"]["name"], "en": c["def"]["en"], "hp": maxf(0.0, float(c["hp"])), "max": c["max"], "status": st,
		"intent": ("下一步：" + String(it["name"])) if not it.is_empty() else ""}

# ------------------------------------------------------------ effects

func _say(who: String, text: String, sec: float) -> void:
	ui.say(who, text, sec)
	sound.play2d("ui_click", -16.0, "SFX", 0.5)

func _pop(p: Vector3, text: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = _label_font
	l.font_size = 64
	l.outline_size = 14
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.render_priority = 20
	add_child(l)
	l.global_position = p
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", p + Vector3(0, 40, 0), 1.6)
	tw.tween_property(l, "modulate:a", 0.0, 1.6).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)

func _ring(p: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 4
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col.r * 2.0, col.g * 2.0, col.b * 2.0, 0.8)
	mi.material_override = m
	add_child(mi)
	mi.global_position = p
	mi.scale = Vector3.ONE * 10.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 160.0, 1.2)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.2)
	tw.chain().tween_callback(mi.queue_free)

func _smoke(p: Vector3, s: float) -> void:
	vfx._particles(p, int(80 * s), 10.0, vfx._smoke_mat, 2.0, 10.0 * s, 70.0, Vector3(0.5, 0.8, 0.2), 14.0 * s, 30.0 * s, true, true, 0.8)

func _flares(p: Vector3) -> void:
	var f := vfx._particles(p, 40, 3.0, vfx._fire_mat, 10.0, 30.0, 70.0, Vector3(0, -12, 0), 1.5, 3.0, false, true, 0.6)
	f.process_material.set("direction", Vector3(0, -0.3, 0))

func _burn(n: Node3D, local: Vector3) -> void:
	var f := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, 2, 0)
	pm.scale_min = 4.0
	pm.scale_max = 9.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 4.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	f.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	f.draw_pass_1 = q
	f.material_override = vfx._fire_mat
	f.amount = 60
	f.lifetime = 1.4
	f.local_coords = false
	f.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 120, 120))
	n.add_child(f)
	f.position = local
	var sm := GPUParticles3D.new()
	var spm := pm.duplicate() as ParticleProcessMaterial
	spm.initial_velocity_min = 4.0
	spm.initial_velocity_max = 10.0
	spm.scale_min = 12.0
	spm.scale_max = 26.0
	spm.gravity = Vector3(2, 3, 0.5)
	sm.process_material = spm
	sm.draw_pass_1 = q
	sm.material_override = vfx._smoke_mat
	sm.amount = 70
	sm.lifetime = 9.0
	sm.local_coords = false
	sm.visibility_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 400, 400))
	n.add_child(sm)
	sm.position = local + Vector3(0, 6, 0)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.2)
	l.light_energy = 8.0
	l.omni_range = 60.0
	n.add_child(l)
	l.position = local + Vector3(0, 6, 0)
	n.set_meta("fire", f)

func _tracers(a: Vector3, b: Vector3, sec: float) -> void:
	var n := int(sec * 14.0)
	for i in n:
		var t := i / 14.0
		get_tree().create_timer(t, false).timeout.connect(func() -> void:
			var jitter := Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
			_shoot("shell", "tracer", "flat", a, b + jitter, 0.5))

func _city_point() -> Vector3:
	return Vector3(randf_range(-1080, -620), 0.5, randf_range(-400, 400))

func _city_hit(p: Vector3, amount: float) -> void:
	vfx.explode(p, 2.0)
	khh = minf(100.0, khh + amount * (1.0 - evac / 200.0))
	_mission()
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = p
	_burn(holder, Vector3.ZERO)
	get_tree().create_timer(40.0, false).timeout.connect(holder.queue_free)

# ------------------------------------------------------------ projectiles

func _shoot(kind: String, look: String, profile: String, a: Vector3, b: Vector3, dur: float) -> Shot:
	var s := Shot.new()
	s.kind = kind
	s.profile = profile
	s.a = a
	s.b = b
	s.dur = dur / float(Settings.get_v("battle_speed"))
	s.vfx = vfx
	add_child(s)
	s.setup(look)
	if kind != "shell":
		sound.play3d("missile_launch", a, 0.0 if kind != "rocket" else -6.0, 140.0, randf_range(0.85, 1.15))
		vfx._particles(a, 24, 3.0, vfx._smoke_mat, 2.0, 8.0, 60.0, Vector3(0, 1, 0), 4.0, 10.0, true, true)
	return s

class Shot extends Node3D:
	signal arrived(pos: Vector3, intercepted: bool)
	var kind := "missile"
	var profile := "arc"
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var dur := 2.0
	var cut := 2.0
	var t := 0.0
	var vfx: VFX
	var trail: GPUParticles3D
	var _done := false

	func setup(look: String) -> void:
		global_position = a
		if kind == "shell" or look == "tracer":
			var q := QuadMesh.new()
			q.size = Vector2(2.2, 2.2)
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.material_override = U.glow_material(Color(1.0, 0.7, 0.3), 5.0)
			add_child(mi)
			return
		add_child(Models.munition(look))
		var g := Models.glow(self, Vector3(-4, 0, 0), 7.0, Color(1.0, 0.62, 0.3) if kind != "torpedo" else Color(0.7, 0.9, 1.0), 5.0)
		g.position = Vector3(-6, 0, 0)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.3)
		l.light_energy = 3.0
		l.omni_range = 30.0
		l.position = Vector3(-6, 0, 0)
		add_child(l)
		if kind == "torpedo":
			return
		trail = GPUParticles3D.new()
		var pm := ParticleProcessMaterial.new()
		pm.initial_velocity_min = 0.3
		pm.initial_velocity_max = 1.2
		pm.spread = 180.0
		pm.gravity = Vector3(0.4, 0.6, 0.1)
		pm.scale_min = 2.5
		pm.scale_max = 5.0
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 0.8))
		gr.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture1D.new()
		gt.gradient = gr
		pm.color_ramp = gt
		var c := Curve.new()
		c.add_point(Vector2(0, 0.4))
		c.add_point(Vector2(1, 3.0))
		var ct := CurveTexture.new()
		ct.curve = c
		pm.scale_curve = ct
		trail.process_material = pm
		var q2 := QuadMesh.new()
		q2.size = Vector2(1, 1)
		trail.draw_pass_1 = q2
		var sm := vfx._smoke_mat.duplicate() as StandardMaterial3D
		sm.albedo_color = Color(0.72, 0.72, 0.74, 0.5)
		trail.material_override = sm
		trail.amount = 360
		trail.lifetime = 4.0
		trail.local_coords = false
		trail.visibility_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 4000, 8000))
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(trail)
		trail.global_position = a
		trail.emitting = true

	func point(u: float) -> Vector3:
		var d := Vector2(b.x - a.x, b.z - a.z).length()
		var flat := a.lerp(b, u)
		match profile:
			"skim", "sprint":
				var cruise := 9.0
				var y: float
				if u < 0.12:
					y = lerpf(a.y, 30.0, u / 0.12)
				elif u < 0.88:
					y = lerpf(30.0, cruise, (u - 0.12) / 0.76)
				else:
					y = lerpf(cruise, b.y, (u - 0.88) / 0.12)
				return Vector3(flat.x, y, flat.z)
			"vls":
				var top := Vector3(a.x, a.y + 160.0, a.z)
				if u < 0.2:
					return a.lerp(top, pow(u / 0.2, 1.3))
				var v := (u - 0.2) / 0.8
				return top.lerp(b, v) + Vector3(0, sin(v * PI) * d * 0.08, 0)
			"ballistic":
				return flat + Vector3(0, sin(u * PI) * d * 0.4, 0)
			"water":
				if u < 0.15:
					var drop := a.lerp(Vector3(a.x + (b.x - a.x) * 0.1, -1.5, a.z + (b.z - a.z) * 0.1), u / 0.15)
					return drop
				var w := a.lerp(b, u)
				return Vector3(w.x, -1.5 if u < 0.97 else lerpf(-1.5, b.y, (u - 0.97) / 0.03), w.z)
			"dive":
				return flat + Vector3(0, sin(u * PI) * d * 0.05, 0)
			"flat":
				return flat + Vector3(0, sin(u * PI) * d * 0.02, 0)
		return flat + Vector3(0, sin(u * PI) * d * 0.14, 0)

	func _process(dt: float) -> void:
		if _done:
			return
		t += dt / dur
		var u := t
		if profile == "sprint":
			u = t * t * 0.45 + t * 0.55
		var stop := minf(cut, 1.0)
		if u >= stop:
			u = stop
		var p := point(u)
		var ahead := point(minf(u + 0.01, 1.0))
		global_position = p
		if ahead.distance_to(p) > 0.01:
			var dir := (ahead - p).normalized()
			var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
			global_transform.basis = Basis.looking_at(dir, up) * Basis(Vector3.UP, PI * 0.5)
		if trail:
			trail.global_position = p
		if u >= stop:
			_done = true
			if trail:
				trail.emitting = false
				get_tree().create_timer(4.5, false).timeout.connect(trail.queue_free)
			arrived.emit(p, cut < 1.0)
			queue_free()
