class_name HUD
extends CanvasLayer
## On-screen controls and information. All touches go through _input so several fingers work at once.

signal mode_toggled
signal settings_opened
signal enemy_picked(index: int)
signal strategy_chosen(index: int)
signal act_pressed

var player: Player
var stick: Joystick
var minimap: Minimap
var btn_run: HudButton
var btn_crouch: HudButton
var btn_mode: HudButton
var btn_settings: HudButton
var place_label: Label
var fps_label: Label
var sub_label: Label
var hint_label: Label
var menu: SettingsMenu
var alert: PanelContainer
var alert_title: Label
var alert_body: Label
var war_panel: PanelContainer
var war_title: Label
var war_info: Label
var war_buttons: Array[HudButton] = []
var root: Control
var _look_touch := -1
var _sub_t := 0.0
var _alert_t := 0.0
var world_markers: Array = []  # Vector3 positions for screen picking
var editing := false
var _drag_btn: HudButton
var _drag_touch := -1
var _drag_off := Vector2.ZERO
var edit_bar: HBoxContainer
var btn_save: HudButton
var btn_cancel: HudButton
var btn_view: HudButton
var btn_act: HudButton
var _layout_backup := {}
var walk_enabled := true
var map_view: MapView
var btn_map: HudButton

func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	add_child(root)
	stick = Joystick.new()
	stick.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(stick)

	# top left: where and when
	var tl := VBoxContainer.new()
	tl.position = Vector2(48, 34)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tl)
	place_label = UIStyle.label("高雄　前鎮", 34)
	tl.add_child(place_label)
	hint_label = UIStyle.label("", 24, UIStyle.DIM)
	tl.add_child(hint_label)

	btn_mode = _btn("平時", Vector2(48, 150), Vector2(180, 72))
	btn_mode.tapped.connect(func() -> void: mode_toggled.emit())

	# top right: map and settings
	var holder := Panel.new()
	holder.add_theme_stylebox_override("panel", UIStyle.box(Color(0, 0, 0, 1), 150))
	holder.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	holder.size = Vector2(300, 300)
	holder.anchor_left = 1.0
	holder.anchor_right = 1.0
	holder.offset_left = -348
	holder.offset_right = -48
	holder.offset_top = 34
	holder.offset_bottom = 334
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	minimap = Minimap.new()
	holder.add_child(minimap)
	btn_settings = _btn("設定", Vector2(0, 0), Vector2(140, 66))
	btn_settings.anchor_left = 1.0
	btn_settings.anchor_right = 1.0
	btn_settings.offset_left = -188
	btn_settings.offset_right = -48
	btn_settings.offset_top = 352
	btn_settings.offset_bottom = 418
	btn_settings.tapped.connect(func() -> void: open_settings())
	btn_map = _btn("地圖", Vector2(0, 0), Vector2(140, 66))
	btn_map.anchor_left = 1.0
	btn_map.anchor_right = 1.0
	btn_map.offset_left = -348
	btn_map.offset_right = -208
	btn_map.offset_top = 352
	btn_map.offset_bottom = 418
	btn_map.tapped.connect(func() -> void: open_map())
	btn_map.name = "map"
	fps_label = UIStyle.label("", 24, UIStyle.DIM)
	fps_label.anchor_left = 1.0
	fps_label.anchor_right = 1.0
	fps_label.offset_left = -560
	fps_label.offset_right = -370
	fps_label.offset_top = 36
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(fps_label)

	# bottom right: actions
	btn_run = _btn("跑", Vector2.ZERO, Vector2(150, 150))
	_anchor_br(btn_run, Vector2(-230, -250))
	btn_run.tapped.connect(func() -> void:
		player.sprint = not player.sprint
		btn_run.active = player.sprint)
	btn_crouch = _btn("蹲", Vector2.ZERO, Vector2(120, 120))
	_anchor_br(btn_crouch, Vector2(-410, -170))
	btn_crouch.tapped.connect(func() -> void:
		player.crouching = not player.crouching
		btn_crouch.active = player.crouching)
	btn_view = _btn("視角", Vector2.ZERO, Vector2(120, 120))
	_anchor_br(btn_view, Vector2(-200, -470))
	btn_view.tapped.connect(func() -> void:
		Settings.set_v("view_mode", (int(Settings.get_v("view_mode")) + 1) % 3))
	btn_act = _btn("坐下", Vector2.ZERO, Vector2(150, 96))
	_anchor_br(btn_act, Vector2(-420, -400))
	btn_act.visible = false
	btn_act.tapped.connect(func() -> void: act_pressed.emit())
	btn_act.name = "act"
	btn_run.name = "run"
	btn_crouch.name = "crouch"
	btn_view.name = "view"
	btn_mode.name = "mode"
	btn_settings.name = "settings"

	sub_label = UIStyle.label("", 34)
	sub_label.anchor_left = 0.2
	sub_label.anchor_right = 0.8
	sub_label.anchor_top = 1.0
	sub_label.anchor_bottom = 1.0
	sub_label.offset_top = -190
	sub_label.offset_bottom = -110
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	sub_label.add_theme_constant_override("outline_size", 8)
	root.add_child(sub_label)

	_make_alert()
	_make_war_panel()
	menu = SettingsMenu.new()
	menu.visible = false
	root.add_child(menu)
	menu.closed.connect(func() -> void: get_tree().paused = false)
	menu.layout_requested.connect(start_layout_edit)
	_make_edit_bar()
	map_view = MapView.new()
	root.add_child(map_view)
	map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Settings.changed.connect(func(k: String) -> void:
		if k == "*" or k.begins_with("hud_"):
			apply_layout())
	apply_layout.call_deferred()
	if Settings.is_desktop():
		btn_run.text = "跑"
		stick.visible = false
		btn_crouch.visible = false
		btn_run.visible = false

func _layout_buttons() -> Array:
	return [btn_run, btn_crouch, btn_view, btn_act, btn_mode, btn_settings, btn_map]

func open_map() -> void:
	map_view.player = player
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	stick.end()
	_look_touch = -1
	map_view.open()

var _vis_backup := {}

func set_walk_ui(on: bool) -> void:
	if walk_enabled == on:
		return
	walk_enabled = on
	if not on:
		stick.end()
		_look_touch = -1
		map_view.visible = false
		_vis_backup.clear()
		for c in root.get_children():
			if c == menu:
				continue
			_vis_backup[c] = (c as CanvasItem).visible
			(c as CanvasItem).visible = false
	else:
		for c in _vis_backup.keys():
			if is_instance_valid(c) and c != map_view:
				(c as CanvasItem).visible = _vis_backup[c]
		_vis_backup.clear()

func apply_layout() -> void:
	var lay = Settings.get_v("hud_layout")
	var sc := float(Settings.get_v("hud_scale"))
	var op := float(Settings.get_v("hud_opacity"))
	for b in _layout_buttons():
		var hb := b as HudButton
		hb.pivot_offset = Vector2.ZERO
		hb.scale = Vector2.ONE * sc
		hb.modulate.a = op
		if lay is Dictionary and (lay as Dictionary).has(String(hb.name)):
			var p: Vector2 = lay[String(hb.name)]
			var sz := hb.size
			hb.set_anchors_preset(Control.PRESET_TOP_LEFT)
			hb.position = p
			hb.size = sz
	stick.modulate.a = op
	minimap.get_parent().modulate.a = clampf(op + 0.1, 0.0, 1.0)

func _make_edit_bar() -> void:
	edit_bar = HBoxContainer.new()
	edit_bar.anchor_left = 0.5
	edit_bar.anchor_right = 0.5
	edit_bar.offset_left = -420
	edit_bar.offset_right = 420
	edit_bar.offset_top = 440
	edit_bar.offset_bottom = 520
	edit_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UIStyle.label("拖動按鈕，放到順手的位置", 30)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	edit_bar.add_child(l)
	btn_cancel = HudButton.new()
	btn_cancel.text = "取消"
	btn_cancel.custom_minimum_size = Vector2(150, 74)
	edit_bar.add_child(btn_cancel)
	btn_save = HudButton.new()
	btn_save.text = "儲存"
	btn_save.custom_minimum_size = Vector2(150, 74)
	btn_save.active = true
	edit_bar.add_child(btn_save)
	edit_bar.visible = false
	root.add_child(edit_bar)
	btn_save.tapped.connect(func() -> void:
		var lay := {}
		for b in _layout_buttons():
			lay[String((b as HudButton).name)] = (b as HudButton).global_position
		Settings.set_v("hud_layout", lay)
		_end_edit())
	btn_cancel.tapped.connect(func() -> void:
		Settings.set_v("hud_layout", _layout_backup)
		_end_edit())

func start_layout_edit() -> void:
	editing = true
	var lay = Settings.get_v("hud_layout")
	_layout_backup = (lay as Dictionary).duplicate() if lay is Dictionary else {}
	edit_bar.visible = true
	for b in _layout_buttons():
		(b as HudButton).active = true

func _end_edit() -> void:
	editing = false
	edit_bar.visible = false
	get_tree().paused = false
	for b in _layout_buttons():
		(b as HudButton).active = false
	btn_run.active = player.sprint
	btn_crouch.active = player.crouching

func _btn(t: String, pos: Vector2, sz: Vector2) -> HudButton:
	var b := HudButton.new()
	b.text = t
	b.position = pos
	b.size = sz
	root.add_child(b)
	return b

func _anchor_br(c: Control, off: Vector2) -> void:
	var sz := c.size
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y

func _make_alert() -> void:
	alert = PanelContainer.new()
	alert.add_theme_stylebox_override("panel", UIStyle.box(Color(0.12, 0.12, 0.13, 0.96), 22, 0))
	alert.anchor_left = 0.5
	alert.anchor_right = 0.5
	alert.offset_left = -470
	alert.offset_right = 470
	alert.offset_top = 40
	alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	alert.add_child(v)
	var head := HBoxContainer.new()
	var dot := ColorRect.new()
	dot.color = UIStyle.ACCENT
	dot.custom_minimum_size = Vector2(14, 14)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(dot)
	alert_title = UIStyle.label("國家級警報", 32)
	head.add_child(alert_title)
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(grow)
	head.add_child(UIStyle.label("現在", 24, UIStyle.DIM))
	v.add_child(head)
	alert_body = UIStyle.label("", 30)
	alert_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	alert_body.custom_minimum_size = Vector2(880, 0)
	v.add_child(alert_body)
	alert.visible = false
	root.add_child(alert)

func _make_war_panel() -> void:
	war_panel = PanelContainer.new()
	war_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 12, 2, Color(UIStyle.ACCENT.r, UIStyle.ACCENT.g, UIStyle.ACCENT.b, 0.6)))
	war_panel.anchor_left = 0.5
	war_panel.anchor_right = 0.5
	war_panel.anchor_top = 1.0
	war_panel.anchor_bottom = 1.0
	war_panel.offset_left = -430
	war_panel.offset_right = 430
	war_panel.offset_top = -520
	war_panel.offset_bottom = -250
	war_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	war_panel.add_child(v)
	war_title = UIStyle.label("", 34)
	v.add_child(war_title)
	war_info = UIStyle.label("", 26, UIStyle.DIM)
	war_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(war_info)
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(0, 96)
	v.add_child(hb)
	war_panel.visible = false
	root.add_child(war_panel)
	for i in 4:
		var b := HudButton.new()
		b.custom_minimum_size = Vector2(190, 86)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(b)
		var idx := i
		b.tapped.connect(func() -> void: strategy_chosen.emit(idx))
		war_buttons.append(b)

func open_settings() -> void:
	menu.visible = true
	menu._show(0)
	stick.end()
	_look_touch = -1
	player.move_input = Vector2.ZERO
	settings_opened.emit()

func show_war_panel(title: String, info: String, options: Array) -> void:
	war_title.text = title
	war_info.text = info
	for i in war_buttons.size():
		war_buttons[i].visible = i < options.size()
		if i < options.size():
			war_buttons[i].text = options[i]
	war_panel.visible = true

func hide_war_panel() -> void:
	war_panel.visible = false

## The context button: "坐下" near a free seat, "起身" when seated, hidden otherwise.
func set_action(t: String) -> void:
	if t == "":
		btn_act.visible = false
		return
	btn_act.text = t if not Settings.is_desktop() else "%s（%s）" % [t, Settings.key_name("use")]
	btn_act.visible = true

func subtitle(t: String, sec := 4.0) -> void:
	if not Settings.get_v("subtitles"):
		return
	sub_label.text = t
	_sub_t = sec

func show_alert(title: String, body: String, sec := 12.0) -> void:
	alert_title.text = title
	alert_body.text = body
	alert.visible = true
	alert.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(alert, "modulate:a", 1.0, 0.25)
	_alert_t = sec

func _process(dt: float) -> void:
	if player:
		if Settings.is_desktop() and not menu.visible and not editing:
			var mv := Input.get_vector("move_l", "move_r", "move_f", "move_b")
			player.move_input = mv if mv.length() > 0.01 else stick.value
			player.sprint = Input.is_action_pressed("run") or btn_run.active
		else:
			player.move_input = stick.value
	if _sub_t > 0.0:
		_sub_t -= dt
		if _sub_t <= 0.0:
			sub_label.text = ""
	if _alert_t > 0.0:
		_alert_t -= dt
		if _alert_t <= 0.0:
			alert.visible = false
	fps_label.visible = bool(Settings.get_v("show_fps"))
	if fps_label.visible:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func _buttons() -> Array:
	var arr: Array = [btn_run, btn_crouch, btn_view, btn_mode, btn_settings, btn_map]
	if btn_act.visible:
		arr.append(btn_act)
	if war_panel.visible:
		arr.append_array(war_buttons)
	return arr

func _input(e: InputEvent) -> void:
	if menu.visible or not walk_enabled or map_view.visible:
		return
	if editing:
		_edit_input(e)
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			for b in _buttons():
				if (b as HudButton).hit(t.position):
					(b as HudButton).press()
					get_viewport().set_input_as_handled()
					return
			var mp := minimap.pick(t.position)
			if mp >= 0:
				enemy_picked.emit(mp)
				return
			if minimap.get_parent().get_global_rect().has_point(t.position):
				open_map()
				get_viewport().set_input_as_handled()
				return
			var wp := _pick_world(t.position)
			if wp >= 0:
				enemy_picked.emit(wp)
				return
			var vw := root.size.x
			if t.position.x < vw * (1.0 - float(Settings.get_v("look_area"))) and stick.touch < 0:
				stick.begin(t.index, t.position)
			elif _look_touch < 0:
				_look_touch = t.index
		else:
			if t.index == stick.touch:
				stick.end()
			if t.index == _look_touch:
				_look_touch = -1
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index == stick.touch:
			stick.drag(d.position)
		elif d.index == _look_touch and player:
			player.look_delta += d.relative
	elif e is InputEventKey and player:
		var k := e as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				open_settings()
			elif e.is_action_pressed("crouch"):
				btn_crouch.press()
			elif e.is_action_pressed("view"):
				btn_view.press()
			elif e.is_action_pressed("mode"):
				btn_mode.press()
			elif e.is_action_pressed("map"):
				open_map()
				get_viewport().set_input_as_handled()
			elif e.is_action_pressed("use") and btn_act.visible:
				btn_act.press()
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and player:
		player.look_delta += (e as InputEventMouseMotion).relative * float(Settings.get_v("mouse_sens")) * 0.6
	elif e is InputEventMouseButton and Settings.is_desktop():
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				for b in _buttons():
					if (b as HudButton).hit(mb.position):
						(b as HudButton).press()
						return
				var mp2 := minimap.pick(mb.position)
				if mp2 >= 0:
					enemy_picked.emit(mp2)
					return
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				var wp2 := _pick_world(root.size * 0.5)
				if wp2 >= 0:
					enemy_picked.emit(wp2)
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _edit_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			for b in [btn_save, btn_cancel]:
				if (b as HudButton).hit(t.position):
					(b as HudButton).press()
					return
			for b in _layout_buttons():
				var hb := b as HudButton
				if hb.hit(t.position):
					_drag_btn = hb
					_drag_touch = t.index
					_drag_off = hb.global_position - t.position
					var sz := hb.size
					hb.set_anchors_preset(Control.PRESET_TOP_LEFT)
					hb.size = sz
					return
		elif t.index == _drag_touch:
			_drag_btn = null
			_drag_touch = -1
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index == _drag_touch and _drag_btn:
			var p := d.position + _drag_off
			var vs := root.size
			p.x = clampf(p.x, 0.0, vs.x - _drag_btn.size.x * _drag_btn.scale.x)
			p.y = clampf(p.y, 0.0, vs.y - _drag_btn.size.y * _drag_btn.scale.y)
			_drag_btn.global_position = p

func _pick_world(p: Vector2) -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -1
	var best := -1
	var bd := 70.0
	for i in world_markers.size():
		var w: Vector3 = world_markers[i]
		if cam.is_position_behind(w + Vector3(0, 6, 0)):
			continue
		var s := cam.unproject_position(w + Vector3(0, 6, 0))
		var dd := s.distance_to(p)
		if dd < bd:
			bd = dd
			best = i
	return best
