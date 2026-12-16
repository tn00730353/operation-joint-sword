class_name WarUI
extends CanvasLayer
## Everything on screen during the war: title, branch cards, mission bar, contacts,
## strategy, battle commands, reactions, subtitles, news lower-third and the night.

signal start_pressed
signal peace_pressed
signal settings_pressed
signal branch_picked(key: String)
signal contact_tapped(id: int)
signal strat_picked(id: int, i: int)
signal command_chosen(i: int)
signal reaction_chosen(i: int)
signal night_done
signal back_to_peace

var campaign: Campaign
var root := Control.new()
var title_box: Control
var branch_box: Control
var play_box: Control
var bar_labels := {}
var contact_list: VBoxContainer
var strat_panel: PanelContainer
var strat_id := -1
var battle_box: Control
var ally_rows: VBoxContainer
var enemy_name: Label
var enemy_en: Label
var enemy_bar: ProgressBar
var enemy_hp: Label
var enemy_status: Label
var enemy_intent: Label
var turn_lbl: Label
var cmd_box: PanelContainer
var cmd_title: Label
var cmd_row: HBoxContainer
var react_panel: PanelContainer
var log_lbl: Label
var log_lines: Array = []
var banner_box: Control
var banner_title: Label
var banner_sub: Label
var banner_tw: Tween
var sub_box: PanelContainer
var sub_who: Label
var sub_txt: Label
var sub_t := 0.0
var news_box: Control
var news_bug: PanelContainer
var news_bug_lbl: Label
var news_kicker: Label
var news_head: Label
var ticker: Label
var news_queue: Array = []
var news_t := 0.0
var night_box: Control
var night_title: Label
var night_stats: Label
var night_lines: VBoxContainer
var night_btn: Button
var _night_pending: Array = []
var _night_t := 0.0
var _press_pos := Vector2.ZERO
var _press_time := 0.0

func _ready() -> void:
	layer = 12
	root.theme = UIStyle.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_title()
	_build_branch()
	_build_play()
	_build_battle()
	_build_banner()
	_build_sub()
	_build_news()
	_build_night()
	show_title()

# ------------------------------------------------------------ helpers

func _lbl(text: String, size: int, col := UIStyle.INK) -> Label:
	var l := UIStyle.label(text, size, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _btn(text: String, size := 32, min_w := 0.0, min_h := 86.0) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.pressed.connect(func() -> void: Sfx.click())
	return b

func _panel(c := UIStyle.PANEL, radius := 10, border := 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIStyle.box(c, radius, border))
	return p

func _place(c: Control, preset: int, pos: Vector2, size: Vector2) -> void:
	root.add_child(c)
	c.set_anchors_preset(preset)
	c.position = pos
	c.size = size

func _bar(col: Color, h := 16.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _full(c: Control) -> void:
	root.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

# ------------------------------------------------------------ title and branch

func _build_title() -> void:
	title_box = Control.new()
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(title_box)
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.0))
	g.set_color(1, Color(0, 0, 0, 0.82))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(1, 0.5)
	gt.fill_to = Vector2(0, 0.5)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	title_box.add_child(v)
	v.position = Vector2(120, 210)
	v.size = Vector2(900, 700)
	var tag := _lbl("台灣海峽．雨夜", 34, UIStyle.ACCENT)
	v.add_child(tag)
	var t := _lbl("OPERATION:\nJOINT SWORD", 108)
	t.add_theme_constant_override("line_spacing", -18)
	v.add_child(t)
	v.add_child(_lbl("共軍聯合利劍演習轉為實戰。你在作戰中心指揮國軍守住高雄港，\n天亮就有下一波，戰爭不會結束。", 30, UIStyle.DIM))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 24)
	v.add_child(sp)
	var b1 := _btn("開始作戰", 38, 520, 104)
	b1.add_theme_stylebox_override("normal", UIStyle.box(Color(UIStyle.ACCENT.r, UIStyle.ACCENT.g, UIStyle.ACCENT.b, 0.85), 6))
	b1.pressed.connect(func() -> void: start_pressed.emit())
	v.add_child(b1)
	var b2 := _btn("和平模式：在城市裡走走", 32, 520)
	b2.pressed.connect(func() -> void: peace_pressed.emit())
	v.add_child(b2)
	var b3 := _btn("設定", 32, 520)
	b3.pressed.connect(func() -> void: settings_pressed.emit())
	v.add_child(b3)
	var note := _lbl("本作人物、部隊番號與新聞頻道皆為虛構", 24, UIStyle.DIM)
	title_box.add_child(note)
	note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	note.position = Vector2(120, 1000)

func _build_branch() -> void:
	branch_box = Control.new()
	branch_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(branch_box)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	branch_box.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var head := _lbl("選擇你指揮的軍種", 52)
	branch_box.add_child(head)
	head.position = Vector2(120, 80)
	branch_box.add_child(_lbl("每個軍種的武器、應對方式都不一樣", 28, UIStyle.DIM))
	branch_box.get_child(branch_box.get_child_count() - 1).position = Vector2(122, 150)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 30)
	branch_box.add_child(h)
	h.position = Vector2(120, 230)
	h.size = Vector2(1680, 760)
	for key: String in ["army", "navy", "air"]:
		var B: Dictionary = OOB.BRANCHES[key]
		var card := _panel(UIStyle.PANEL, 12, 2)
		card.custom_minimum_size = Vector2(540, 740)
		h.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		card.add_child(v)
		v.add_child(_lbl(B["name"], 46))
		v.add_child(_lbl(B["en"], 22, UIStyle.ACCENT))
		var d := _lbl(B["desc"], 26, UIStyle.DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(480, 0)
		v.add_child(d)
		v.add_child(_lbl("部隊", 24, UIStyle.DIM))
		for u: Dictionary in B["units"]:
			var row := _lbl("．" + String(u["name"]), 28)
			v.add_child(row)
			var sk: Array = []
			for s: Dictionary in u["skills"]:
				sk.append(s["name"])
			var sl := _lbl("　" + "／".join(sk), 22, UIStyle.DIM)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.custom_minimum_size = Vector2(480, 0)
			v.add_child(sl)
		var fill := Control.new()
		fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(fill)
		var b := _btn("指揮%s" % B["name"], 32, 0, 90)
		b.pressed.connect(func() -> void: branch_picked.emit(key))
		v.add_child(b)
	var back := _btn("返回", 28, 200, 76)
	branch_box.add_child(back)
	back.position = Vector2(1600, 80)
	back.pressed.connect(func() -> void: show_title())

func show_title() -> void:
	title_box.visible = true
	branch_box.visible = false
	play_box.visible = false
	battle_box.visible = false
	night_box.visible = false
	news_box.visible = false

func show_branch() -> void:
	title_box.visible = false
	branch_box.visible = true

func show_play(open_news := true) -> void:
	title_box.visible = false
	branch_box.visible = false
	play_box.visible = true
	night_box.visible = false
	if open_news:
		news(OOB.NEWS_OPEN)

func hide_all() -> void:
	title_box.visible = false
	branch_box.visible = false
	play_box.visible = false
	battle_box.visible = false
	night_box.visible = false
	news_box.visible = false
	sub_box.visible = false
	banner_box.visible = false

# ------------------------------------------------------------ play: bar, contacts, strategy

func _build_play() -> void:
	play_box = Control.new()
	play_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(play_box)
	var bar := _panel(Color(0.03, 0.04, 0.05, 0.78), 0)
	play_box.add_child(bar)
	bar.position = Vector2(0, 0)
	bar.size = Vector2(1920, 74)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 34)
	bar.add_child(h)
	for k: String in ["day", "wave", "enemy", "evac", "khh", "tpe", "kills"]:
		var l := _lbl("", 28)
		h.add_child(l)
		bar_labels[k] = l
	var top := HBoxContainer.new()
	play_box.add_child(top)
	top.position = Vector2(24, 92)
	var b1 := _btn("回到平時", 26, 170, 70)
	b1.pressed.connect(func() -> void: back_to_peace.emit())
	top.add_child(b1)
	var b2 := _btn("設定", 26, 120, 70)
	b2.pressed.connect(func() -> void: settings_pressed.emit())
	top.add_child(b2)
	var b3 := _btn("自動指令：關", 26, 220, 70)
	b3.pressed.connect(func() -> void:
		Settings.set_v("auto_battle", not Settings.get_v("auto_battle"))
		b3.text = "自動指令：" + ("開" if Settings.get_v("auto_battle") else "關"))
	b3.text = "自動指令：" + ("開" if Settings.get_v("auto_battle") else "關")
	top.add_child(b3)
	var side := _panel(Color(0.03, 0.04, 0.05, 0.72), 10)
	play_box.add_child(side)
	side.position = Vector2(1460, 96)
	side.size = Vector2(440, 10)
	var sv := VBoxContainer.new()
	side.add_child(sv)
	sv.add_child(_lbl("雷達接觸", 26, UIStyle.ACCENT))
	sv.add_child(_lbl("點紅點或下方目標下達對策", 22, UIStyle.DIM))
	contact_list = VBoxContainer.new()
	contact_list.add_theme_constant_override("separation", 8)
	sv.add_child(contact_list)
	strat_panel = _panel(Color(0.04, 0.05, 0.06, 0.94), 12, 2)
	root.add_child(strat_panel)
	strat_panel.position = Vector2(460, 150)
	strat_panel.custom_minimum_size = Vector2(1000, 0)
	strat_panel.visible = false

func mission(d: Dictionary) -> void:
	bar_labels["day"].text = "開戰第%s天" % OOB.zh(int(d["day"]))
	bar_labels["wave"].text = "第 %d 波" % int(d["wave"])
	bar_labels["enemy"].text = "敵方 %d" % int(d["enemy"])
	bar_labels["evac"].text = "疏散 %d%%" % int(d["evac"])
	bar_labels["khh"].text = "高雄受損 %d%%" % int(d["khh"])
	bar_labels["tpe"].text = "台北受損 %d%%" % int(d["tpe"])
	bar_labels["tpe"].add_theme_color_override("font_color", UIStyle.ACCENT if d["tpe_hot"] else UIStyle.INK)
	bar_labels["kills"].text = "擊毀 %d" % int(d["kills"])

func set_contacts(list: Array) -> void:
	for c in contact_list.get_children():
		c.queue_free()
	if list.is_empty():
		contact_list.add_child(_lbl("目前沒有接觸", 24, UIStyle.DIM))
		return
	for c: Dictionary in list:
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(400, 76)
		b.add_theme_font_size_override("font_size", 24)
		b.text = "● %s\n　%s．%d 公里．%d 秒%s" % [String(c["name"]).replace("共軍 ", "").replace("火箭軍 ", ""), c["domain"], c["km"], c["eta"], "．追蹤中" if c["tracked"] else ""]
		b.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
		var id: int = c["id"]
		b.pressed.connect(func() -> void:
			Sfx.click()
			contact_tapped.emit(id))
		contact_list.add_child(b)

func show_strat(id: int, name: String, en: String, info: String, opts: Array) -> void:
	strat_id = id
	for c in strat_panel.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	strat_panel.add_child(v)
	v.add_child(_lbl(name, 40))
	v.add_child(_lbl(en, 22, UIStyle.ACCENT))
	v.add_child(_lbl(info, 24, UIStyle.DIM))
	for i in opts.size():
		var o: Dictionary = opts[i]
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(940, 88)
		b.add_theme_font_size_override("font_size", 28)
		b.text = "%s\n%s" % [o["name"], o["desc"]]
		var ii := i
		b.pressed.connect(func() -> void:
			Sfx.click()
			strat_picked.emit(strat_id, ii))
		v.add_child(b)
	var cancel := _btn("先不處理", 26, 0, 70)
	cancel.pressed.connect(hide_strat)
	v.add_child(cancel)
	strat_panel.visible = true

func hide_strat() -> void:
	strat_panel.visible = false

# ------------------------------------------------------------ battle

func _build_battle() -> void:
	battle_box = Control.new()
	battle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full(battle_box)
	var lp := _panel(Color(0.03, 0.05, 0.07, 0.8), 10)
	battle_box.add_child(lp)
	lp.position = Vector2(24, 180)
	lp.custom_minimum_size = Vector2(470, 0)
	var lv := VBoxContainer.new()
	lp.add_child(lv)
	lv.add_child(_lbl("我方", 24, Color(0.5, 0.8, 1.0)))
	ally_rows = VBoxContainer.new()
	ally_rows.add_theme_constant_override("separation", 10)
	lv.add_child(ally_rows)
	var rp := _panel(Color(0.07, 0.03, 0.03, 0.8), 10)
	battle_box.add_child(rp)
	rp.position = Vector2(1400, 180)
	rp.custom_minimum_size = Vector2(496, 0)
	var rv := VBoxContainer.new()
	rp.add_child(rv)
	rv.add_child(_lbl("敵方", 24, UIStyle.ACCENT))
	enemy_name = _lbl("", 32)
	rv.add_child(enemy_name)
	enemy_en = _lbl("", 20, UIStyle.DIM)
	rv.add_child(enemy_en)
	enemy_bar = _bar(Color(0.9, 0.25, 0.2), 18)
	rv.add_child(enemy_bar)
	enemy_hp = _lbl("", 24)
	rv.add_child(enemy_hp)
	enemy_status = _lbl("", 22, Color(0.8, 0.7, 1.0))
	rv.add_child(enemy_status)
	enemy_intent = _lbl("", 24, Color(1, 0.7, 0.4))
	enemy_intent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	enemy_intent.custom_minimum_size = Vector2(450, 0)
	rv.add_child(enemy_intent)
	turn_lbl = _lbl("", 30)
	battle_box.add_child(turn_lbl)
	turn_lbl.position = Vector2(760, 96)
	log_lbl = _lbl("", 22, UIStyle.DIM)
	battle_box.add_child(log_lbl)
	log_lbl.position = Vector2(28, 560)
	log_lbl.custom_minimum_size = Vector2(560, 0)
	cmd_box = _panel(Color(0.03, 0.04, 0.05, 0.9), 12, 2)
	battle_box.add_child(cmd_box)
	cmd_box.position = Vector2(300, 830)
	cmd_box.custom_minimum_size = Vector2(1320, 0)
	var cv := VBoxContainer.new()
	cmd_box.add_child(cv)
	cmd_title = _lbl("", 28)
	cv.add_child(cmd_title)
	cmd_row = HBoxContainer.new()
	cmd_row.add_theme_constant_override("separation", 14)
	cv.add_child(cmd_row)
	cmd_box.visible = false
	react_panel = _panel(Color(0.12, 0.03, 0.03, 0.94), 12, 3)
	battle_box.add_child(react_panel)
	react_panel.position = Vector2(410, 300)
	react_panel.custom_minimum_size = Vector2(1100, 0)
	react_panel.visible = false
	battle_box.visible = false

func show_battle(allies: Array, enemy: Dictionary) -> void:
	hide_strat()
	battle_box.visible = true
	log_lines.clear()
	log_lbl.text = ""
	update_allies(allies)
	update_enemy(enemy)

func hide_battle() -> void:
	battle_box.visible = false
	cmd_box.visible = false
	react_panel.visible = false

func update_allies(list: Array) -> void:
	for c in ally_rows.get_children():
		c.queue_free()
	for a: Dictionary in list:
		var v := VBoxContainer.new()
		var col := UIStyle.INK if a["alive"] else UIStyle.DIM
		var nm := ("▶ " if a["active"] else "") + String(a["name"])
		if not a["alive"]:
			nm += "（失去戰力）"
		var st: Array = a["status"]
		if not st.is_empty():
			nm += "　" + "、".join(st)
		v.add_child(_lbl(nm, 26, Color(1, 0.85, 0.4) if a["active"] else col))
		var b := _bar(Color(0.3, 0.75, 1.0) if a["alive"] else Color(0.4, 0.4, 0.4), 12)
		b.max_value = float(a["max"])
		b.value = float(a["hp"])
		v.add_child(b)
		v.add_child(_lbl("%d / %d" % [int(a["hp"]), int(a["max"])], 20, UIStyle.DIM))
		ally_rows.add_child(v)

func update_enemy(e: Dictionary) -> void:
	if e.is_empty():
		return
	enemy_name.text = String(e["name"])
	enemy_en.text = String(e["en"])
	enemy_bar.max_value = float(e["max"])
	enemy_bar.value = float(e["hp"])
	enemy_hp.text = "%d / %d" % [int(e["hp"]), int(e["max"])]
	var st: Array = e["status"]
	enemy_status.text = "、".join(st)
	enemy_intent.text = String(e["intent"])

func turn_label(t: String) -> void:
	turn_lbl.text = t

func log_line(t: String) -> void:
	log_lines.append(t)
	while log_lines.size() > 6:
		log_lines.pop_front()
	log_lbl.text = "\n".join(log_lines)

func ask_command(who: String, opts: Array) -> void:
	cmd_title.text = "%s　請下達指令" % who
	for c in cmd_row.get_children():
		c.queue_free()
	for i in opts.size():
		var o: Dictionary = opts[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(420, 120)
		b.add_theme_font_size_override("font_size", 27)
		var cd := int(o["cd"])
		b.text = "%s\n%s" % [o["name"], ("冷卻中，還要 %d 回合" % cd) if cd > 0 else String(o["desc"])]
		if o["weak"]:
			b.text += "\n對這個目標效果差"
		b.disabled = cd > 0
		var ii := i
		b.pressed.connect(func() -> void:
			Sfx.click()
			cmd_box.visible = false
			command_chosen.emit(ii))
		cmd_row.add_child(b)
	cmd_box.visible = true

func ask_reaction(title: String, sub: String, opts: Array) -> void:
	for c in react_panel.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	react_panel.add_child(v)
	v.add_child(_lbl(title, 40, Color(1, 0.6, 0.5)))
	v.add_child(_lbl(sub + "．選擇應對方式", 24, UIStyle.DIM))
	for i in opts.size():
		var o: Dictionary = opts[i]
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(1040, 86)
		b.add_theme_font_size_override("font_size", 28)
		b.text = "%s（剩 %d 次）\n%s" % [o["name"], o["left"], o["desc"]]
		b.disabled = int(o["left"]) <= 0
		var ii := i
		b.pressed.connect(func() -> void:
			Sfx.click()
			react_panel.visible = false
			reaction_chosen.emit(ii))
		v.add_child(b)
	var none := _btn("不應對，硬吃這一波", 26, 0, 72)
	none.pressed.connect(func() -> void:
		react_panel.visible = false
		reaction_chosen.emit(-1))
	v.add_child(none)
	react_panel.visible = true

# ------------------------------------------------------------ banner, subtitle

func _build_banner() -> void:
	banner_box = Control.new()
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner_box)
	banner_box.position = Vector2(0, 300)
	banner_box.size = Vector2(1920, 220)
	var band := ColorRect.new()
	band.color = Color(0, 0, 0, 0.55)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.add_child(band)
	band.position = Vector2(0, 0)
	band.size = Vector2(1920, 220)
	banner_title = _lbl("", 76)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_box.add_child(banner_title)
	banner_title.position = Vector2(0, 24)
	banner_title.size = Vector2(1920, 110)
	banner_sub = _lbl("", 30, UIStyle.DIM)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_box.add_child(banner_sub)
	banner_sub.position = Vector2(0, 140)
	banner_sub.size = Vector2(1920, 50)
	banner_box.visible = false

func banner(title: String, sub: String, good: bool, sec: float) -> void:
	banner_title.text = title
	banner_title.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0) if good else Color(1.0, 0.45, 0.38))
	banner_sub.text = sub
	banner_box.visible = true
	banner_box.modulate.a = 0.0
	if banner_tw:
		banner_tw.kill()
	banner_tw = create_tween()
	banner_tw.tween_property(banner_box, "modulate:a", 1.0, 0.3)
	banner_tw.tween_interval(sec)
	banner_tw.tween_property(banner_box, "modulate:a", 0.0, 0.6)
	banner_tw.tween_callback(func() -> void: banner_box.visible = false)

func _build_sub() -> void:
	sub_box = _panel(Color(0, 0, 0, 0.62), 8)
	root.add_child(sub_box)
	sub_box.position = Vector2(460, 690)
	sub_box.custom_minimum_size = Vector2(1000, 0)
	var v := VBoxContainer.new()
	sub_box.add_child(v)
	sub_who = _lbl("", 24, UIStyle.ACCENT)
	v.add_child(sub_who)
	sub_txt = _lbl("", 32)
	sub_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_txt.custom_minimum_size = Vector2(960, 0)
	v.add_child(sub_txt)
	sub_box.visible = false
	sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE

func say(who: String, text: String, sec: float) -> void:
	sub_who.text = who
	sub_txt.text = text
	sub_box.visible = true
	sub_box.reset_size()
	sub_t = sec
	Voice.speak(who, text)

# ------------------------------------------------------------ news lower-third

func _build_news() -> void:
	news_box = Control.new()
	news_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(news_box)
	news_box.position = Vector2(0, 930)
	news_box.size = Vector2(1920, 150)
	var band := ColorRect.new()
	band.color = Color(0.96, 0.96, 0.95, 0.95)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	news_box.add_child(band)
	band.position = Vector2(220, 0)
	band.size = Vector2(1700, 96)
	news_bug = _panel(Color(0.82, 0.12, 0.1), 0)
	news_bug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	news_box.add_child(news_bug)
	news_bug.position = Vector2(0, 0)
	news_bug.custom_minimum_size = Vector2(220, 96)
	news_bug_lbl = _lbl("ISLE24", 34)
	news_bug_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	news_bug_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	news_bug.add_child(news_bug_lbl)
	news_kicker = _lbl("", 24, Color(0.8, 0.1, 0.08))
	news_box.add_child(news_kicker)
	news_kicker.position = Vector2(244, 4)
	news_head = _lbl("", 32, Color(0.08, 0.08, 0.09))
	news_box.add_child(news_head)
	news_head.position = Vector2(244, 40)
	news_head.clip_text = true
	news_head.size = Vector2(1650, 46)
	var tb := ColorRect.new()
	tb.color = Color(0.05, 0.06, 0.08, 0.95)
	tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	news_box.add_child(tb)
	tb.position = Vector2(0, 96)
	tb.size = Vector2(1920, 48)
	tb.clip_contents = true
	ticker = _lbl("", 24, Color(0.92, 0.92, 0.9))
	tb.add_child(ticker)
	ticker.position = Vector2(1920, 8)
	ticker.text = "國家級警報：高雄、台南沿海民眾請就近進入避難處所　．　台鐵、高鐵南部路段暫停　．　國防部：所有防空單位已就戰鬥位置　．　請勿散播未經證實的消息"
	news_box.visible = false

func news(items: Array) -> void:
	news_queue = items.duplicate()
	news_t = 0.0
	_next_news()

func _next_news() -> void:
	if news_queue.is_empty():
		news_box.visible = false
		return
	var it: Array = news_queue.pop_front()
	var ch: String = it[0]
	news_bug_lbl.text = ch
	var col: Color = OOB.CHANNELS.get(ch, UIStyle.ACCENT)
	news_bug.add_theme_stylebox_override("panel", UIStyle.box(col, 0))
	news_bug_lbl.add_theme_color_override("font_color", Color(0.08, 0.08, 0.09) if col.v > 0.8 else Color.WHITE)
	news_kicker.text = String(it[1])
	news_head.text = String(it[2])
	news_box.visible = true
	news_t = 6.0

# ------------------------------------------------------------ night

func _build_night() -> void:
	night_box = Control.new()
	_full(night_box)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.84)
	night_box.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	night_box.add_child(v)
	v.position = Vector2(240, 110)
	v.size = Vector2(1440, 860)
	night_title = _lbl("", 56)
	v.add_child(night_title)
	night_stats = _lbl("", 26, UIStyle.DIM)
	v.add_child(night_stats)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 20)
	v.add_child(sp)
	night_lines = VBoxContainer.new()
	night_lines.add_theme_constant_override("separation", 18)
	v.add_child(night_lines)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fill)
	night_btn = _btn("", 34, 560, 100)
	night_btn.pressed.connect(func() -> void:
		if not _night_pending.is_empty():
			while not _night_pending.is_empty():
				_reveal_line()
			return
		night_box.visible = false
		night_done.emit())
	v.add_child(night_btn)
	night_box.visible = false

func show_night(title: String, stats: String, lines: Array, btn: String) -> void:
	hide_battle()
	hide_strat()
	night_title.text = title
	night_stats.text = stats
	for c in night_lines.get_children():
		c.queue_free()
	_night_pending = lines.duplicate()
	_night_t = 1.2
	night_btn.text = btn
	night_box.visible = true

func _reveal_line() -> void:
	var row: Array = _night_pending.pop_front()
	var v := VBoxContainer.new()
	v.add_child(_lbl(String(row[0]), 24, UIStyle.ACCENT))
	var t := _lbl("「%s」" % row[1], 32)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(1400, 0)
	v.add_child(t)
	night_lines.add_child(v)
	v.modulate.a = 0.0
	create_tween().tween_property(v, "modulate:a", 1.0, 0.6)
	Sfx.radio()
	Voice.speak(String(row[0]), String(row[1]), false)

# ------------------------------------------------------------ frame + tap picking

func _process(dt: float) -> void:
	if sub_t > 0.0:
		sub_t -= dt
		if sub_t <= 0.0:
			sub_box.visible = false
	if news_box.visible:
		ticker.position.x -= dt * 120.0
		if ticker.position.x < -ticker.size.x:
			ticker.position.x = 1920.0
		news_t -= dt
		if news_t <= 0.0:
			_next_news()
	if night_box.visible and not _night_pending.is_empty():
		_night_t -= dt
		if _night_t <= 0.0:
			_night_t = 2.4
			_reveal_line()

func _unhandled_input(e: InputEvent) -> void:
	if not play_box.visible or campaign == null or not campaign.battle.is_empty() or strat_panel.visible:
		return
	var pos := Vector2(-1, -1)
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.index != 0:
			return
		if t.pressed:
			_press_pos = t.position
			_press_time = Time.get_ticks_msec() / 1000.0
			return
		if t.position.distance_to(_press_pos) < 30.0 and Time.get_ticks_msec() / 1000.0 - _press_time < 0.5:
			pos = t.position
	elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
		var m := e as InputEventMouseButton
		if m.pressed:
			_press_pos = m.position
			return
		if m.position.distance_to(_press_pos) < 12.0:
			pos = m.position
	if pos.x < 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# event positions are in viewport (canvas) space already
	var best := -1
	var bd := 110.0
	for c: Dictionary in campaign.alive_contacts():
		var wp: Vector3 = (c["dot"] as Node3D).global_position
		if cam.is_position_behind(wp):
			continue
		var sp := cam.unproject_position(wp)
		var d := sp.distance_to(pos)
		if d < bd:
			bd = d
			best = c["id"]
	if best >= 0:
		get_viewport().set_input_as_handled()
		contact_tapped.emit(best)
