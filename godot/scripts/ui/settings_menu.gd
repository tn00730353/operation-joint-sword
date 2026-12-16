class_name SettingsMenu
extends Control
## Full-screen settings: tabs on the left, options on the right, picture presets on top of the 畫面 tab.

signal closed
signal layout_requested

var tabs := ["畫面", "幀率", "操作", "聲音", "其他"]
var _waiting_action := ""
var _waiting_button: Button
var _tab_buttons: Array[Button] = []
var _content: VBoxContainer
var _cur := 0
var _preset_buttons: Array[Button] = []
var _rows := {}

func _ready() -> void:
	if Settings.is_desktop():
		tabs.insert(3, "鍵盤")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 90
	frame.offset_right = -90
	frame.offset_top = 50
	frame.offset_bottom = -50
	frame.add_theme_stylebox_override("panel", UIStyle.box(Color(0.045, 0.05, 0.06, 0.97), 14, 1, Color(1, 1, 1, 0.08)))
	add_child(frame)
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 28
	root.offset_right = -28
	root.offset_top = 24
	root.offset_bottom = -24
	root.add_theme_constant_override("separation", 30)
	frame.add_child(root)
	# left: title + tabs
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.add_theme_constant_override("separation", 10)
	root.add_child(left)
	var title := UIStyle.label("設定", 46)
	left.add_child(title)
	var bar := ColorRect.new()
	bar.color = UIStyle.ACCENT
	bar.custom_minimum_size = Vector2(56, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(bar)
	left.add_child(_spacer(18))
	for i in tabs.size():
		var b := Button.new()
		b.text = tabs[i]
		b.custom_minimum_size = Vector2(230, 78)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 34)
		b.toggle_mode = true
		var idx := i
		b.pressed.connect(func() -> void: _show(idx))
		left.add_child(b)
		_tab_buttons.append(b)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(grow)
	var reset := Button.new()
	reset.text = "恢復預設"
	reset.custom_minimum_size = Vector2(230, 70)
	reset.pressed.connect(func() -> void:
		Settings.reset_all()
		_show(_cur))
	left.add_child(reset)
	var back := Button.new()
	back.text = "返回遊戲"
	back.custom_minimum_size = Vector2(230, 78)
	back.add_theme_stylebox_override("normal", UIStyle.box(Color(UIStyle.ACCENT.r, UIStyle.ACCENT.g, UIStyle.ACCENT.b, 0.85), 6))
	back.pressed.connect(func() -> void:
		visible = false
		closed.emit())
	left.add_child(back)
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.08)
	sep.custom_minimum_size = Vector2(2, 0)
	root.add_child(sep)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 4)
	scroll.add_child(_content)
	Settings.changed.connect(_on_changed)
	_show(0)

func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

func _on_changed(key: String) -> void:
	if not visible:
		return
	if key == "*" :
		_show(_cur)
	elif key == "preset":
		_mark_preset()

func _show(i: int) -> void:
	_cur = i
	for j in _tab_buttons.size():
		_tab_buttons[j].button_pressed = j == i
	for c in _content.get_children():
		c.queue_free()
	_rows.clear()
	_preset_buttons.clear()
	var tab_name: String = tabs[i]
	match tab_name:
		"畫面":
			_section("畫質")
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			for p in Settings.PRESET_NAMES.size():
				var b := Button.new()
				b.text = Settings.PRESET_NAMES[p]
				b.toggle_mode = true
				b.custom_minimum_size = Vector2(150, 70)
				var pi := p
				b.pressed.connect(func() -> void:
					if pi < 4:
						Settings.set_preset(pi)
					_mark_preset())
				hb.add_child(b)
				_preset_buttons.append(b)
			_content.add_child(hb)
			_mark_preset()
			_section("亮度與時段")
			_slider("brightness", "畫面亮度", 0.5, 2.5, 0.05, "x")
			_choice("time_of_day", "時段", [0, 1, 2, 3], ["跟著戰況", "白天", "黃昏", "夜晚"])
			_section("細項")
			_slider("render_scale", "解析度", 0.5, 1.0, 0.05, "pct")
			_toggle("shadows", "陰影")
			_slider("shadow_distance", "陰影距離", 40, 300, 10, "m")
			_slider("view_distance", "可視距離", 400, 1800, 100, "m")
			_slider("rain_density", "雨量", 0.0, 2.0, 0.1, "x")
			_toggle("glow", "燈光光暈")
			_slider("fog", "霧氣濃度", 0.0, 2.0, 0.1, "x")
			_slider("lamp_lights", "路燈即時光源", 0, 16, 1, "int")
			_slider("traffic", "車流量", 0.0, 2.0, 0.1, "x")
			_slider("crowd", "路上行人", 0.0, 2.0, 0.1, "x")
		"幀率":
			_section("幀率")
			_choice("fps_cap", "幀率上限", Settings.FPS_CHOICES, ["30", "60", "90", "120", "144", "165", "不限"])
			_toggle("vsync", "垂直同步")
			_toggle("show_fps", "顯示幀率")
			_note("要跑 120 或 165，手機的螢幕更新率也要設在最高。開垂直同步畫面比較不會撕裂，關掉延遲比較低。")
		"操作":
			_section("視角")
			_choice("view_mode", "鏡頭位置", [0, 1, 2], ["第三人稱", "肩後近拍", "第一人稱"])
			_slider("fov", "視野", 55, 100, 1, "deg")
			_slider("camera_distance", "鏡頭距離", 2.0, 8.0, 0.1, "m")
			_slider("camera_shake", "爆炸震動", 0.0, 2.0, 0.1, "x")
			_section("滑動轉視角")
			_slider("look_sensitivity", "整體靈敏度", 0.2, 3.0, 0.05, "x")
			_slider("look_sens_x", "左右靈敏度", 0.2, 3.0, 0.05, "x")
			_slider("look_sens_y", "上下靈敏度", 0.2, 3.0, 0.05, "x")
			_slider("look_smooth", "平滑", 0.0, 0.9, 0.05, "pct")
			_slider("look_accel", "加速度", 0.0, 2.0, 0.05, "x")
			_slider("look_deadzone", "死區", 0.0, 10.0, 0.5, "px")
			_slider("look_area", "滑動區域", 0.4, 0.8, 0.02, "pct")
			_toggle("invert_x", "左右反轉")
			_toggle("invert_y", "上下反轉")
			_section("按鍵")
			_slider("hud_opacity", "按鍵透明度", 0.2, 1.0, 0.05, "pct")
			_slider("hud_scale", "按鍵大小", 0.7, 1.5, 0.05, "pct")
			_action("自訂按鍵配置", "拖動按鈕到想要的位置", func() -> void:
				visible = false
				layout_requested.emit())
			_action("按鍵位置還原", "回到原本的排法", func() -> void:
				Settings.set_v("hud_layout", {}))
		"鍵盤":
			_section("滑鼠")
			_slider("mouse_sens", "滑鼠靈敏度", 0.2, 3.0, 0.05, "x")
			_section("按鍵（點一下再按新的鍵）")
			for a in Settings.ACTIONS.keys():
				_keyrow(a)
			_note("Esc 打開設定。點畫面會鎖定滑鼠來轉視角，按 Esc 放開。")
		"聲音":
			_section("音量")
			_slider("vol_master", "總音量", 0.0, 1.0, 0.01, "pct")
			_slider("vol_sfx", "音效", 0.0, 1.0, 0.01, "pct")
			_slider("vol_voice", "人聲", 0.0, 1.0, 0.01, "pct")
			_slider("vol_ambience", "環境音", 0.0, 1.0, 0.01, "pct")
			_slider("vol_music", "配樂", 0.0, 1.0, 0.01, "pct")
			_toggle("siren", "防空警報聲（開戰時響一次）")
			_toggle("voice_on", "語音播報（每一步唸出來）")
		"其他":
			_section("作戰")
			_toggle("battle_cam", "電影式戰鬥鏡頭")
			_toggle("auto_battle", "自動下指令")
			_slider("battle_speed", "戰鬥速度", 0.5, 2.0, 0.1, "x")
			_section("地圖")
			_choice("world", "散步的地方", [0, 1], ["真實台灣", "港都（虛構）"])
			_note("真實台灣用的是開放街圖的道路與建築。開戰時會換到港都戰區。")
			_section("其他")
			_toggle("vibration", "震動回饋")
			_toggle("subtitles", "字幕")
			_note("版本 4.0.0　街道資料來源：OpenStreetMap 貢獻者（ODbL）")
			_note("人物模型與動作：Microsoft Rocketbox（MIT）　台灣口音配音模型：MediaTek Research BreezyVoice（Apache-2.0）")

func _mark_preset() -> void:
	var cur := int(Settings.get_v("preset"))
	for j in _preset_buttons.size():
		_preset_buttons[j].button_pressed = j == cur

func _section(t: String) -> void:
	if _content.get_child_count() > 0:
		_content.add_child(_spacer(20))
	_content.add_child(UIStyle.label(t, 26, UIStyle.DIM))
	var ln := ColorRect.new()
	ln.color = Color(1, 1, 1, 0.08)
	ln.custom_minimum_size = Vector2(0, 2)
	_content.add_child(ln)

func _note(t: String) -> void:
	var l := UIStyle.label(t, 24, UIStyle.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	_content.add_child(_spacer(10))
	_content.add_child(l)

func _row(txt: String) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(0, 84)
	var l := UIStyle.label(txt, 30)
	l.custom_minimum_size = Vector2(280, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	_content.add_child(hb)
	return hb

func _fmt(v: float, unit: String) -> String:
	match unit:
		"pct":
			return "%d%%" % roundi(v * 100.0)
		"m":
			return "%d 公尺" % roundi(v)
		"deg":
			return "%d°" % roundi(v)
		"int":
			return "%d" % roundi(v)
		"px":
			return "%.1f 像素" % v
	return "%.1f" % v

func _slider(key: String, txt: String, lo: float, hi: float, step: float, unit: String) -> void:
	var hb := _row(txt)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Settings.get_v(key))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(380, 50)
	hb.add_child(s)
	var val := UIStyle.label(_fmt(s.value, unit), 28, UIStyle.DIM)
	val.custom_minimum_size = Vector2(150, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(val)
	s.value_changed.connect(func(v: float) -> void:
		val.text = _fmt(v, unit)
		if unit == "int":
			Settings.set_v_custom(key, int(v))
		else:
			Settings.set_v_custom(key, v))

func _action(txt: String, sub: String, fn: Callable) -> void:
	var hb := _row(txt)
	var l := UIStyle.label(sub, 24, UIStyle.DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	var b := Button.new()
	b.text = "前往"
	b.custom_minimum_size = Vector2(150, 64)
	b.pressed.connect(fn)
	hb.add_child(b)

func _keyrow(action: String) -> void:
	var hb := _row(String(Settings.ACTIONS[action][0]))
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(grow)
	var b := Button.new()
	b.text = Settings.key_name(action)
	b.custom_minimum_size = Vector2(220, 64)
	b.pressed.connect(func() -> void:
		_waiting_action = action
		_waiting_button = b
		b.text = "請按鍵…")
	hb.add_child(b)

func _input(e: InputEvent) -> void:
	if _waiting_action != "" and e is InputEventKey and e.pressed:
		var k := e as InputEventKey
		if k.physical_keycode != KEY_ESCAPE:
			Settings.rebind(_waiting_action, k.physical_keycode)
		_waiting_button.text = Settings.key_name(_waiting_action)
		_waiting_action = ""
		get_viewport().set_input_as_handled()

func _toggle(key: String, txt: String) -> void:
	var hb := _row(txt)
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(grow)
	var on := Button.new()
	var off := Button.new()
	on.text = "開"
	off.text = "關"
	for b in [on, off]:
		(b as Button).toggle_mode = true
		(b as Button).custom_minimum_size = Vector2(110, 64)
		hb.add_child(b)
	var cur := bool(Settings.get_v(key))
	on.button_pressed = cur
	off.button_pressed = not cur
	on.pressed.connect(func() -> void:
		on.button_pressed = true
		off.button_pressed = false
		Settings.set_v_custom(key, true))
	off.pressed.connect(func() -> void:
		on.button_pressed = false
		off.button_pressed = true
		Settings.set_v_custom(key, false))

func _choice(key: String, txt: String, vals: Array, names: Array) -> void:
	var hb := _row(txt)
	var btns: Array[Button] = []
	var cur = Settings.get_v(key)
	for i in vals.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(92, 64)
		b.button_pressed = vals[i] == cur
		hb.add_child(b)
		btns.append(b)
		var v = vals[i]
		b.pressed.connect(func() -> void:
			for o in btns:
				o.button_pressed = o == b
			Settings.set_v(key, v))
