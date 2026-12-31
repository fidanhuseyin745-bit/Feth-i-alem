extends CanvasLayer

## ÖTÜKEN: Kök Börü — Mobil HUD ve Multi-Touch Kontroller
## Godot 4.3+ / Statik tipli GDScript / Gerçek çoklu dokunma.
## Tüm UI düğümleri kodla, ekran boyutuna uyumlu (responsive) olarak oluşturulur.

const WorldMapScript = preload("res://scripts/ui/world_map.gd")
const ConquestUIScript = preload("res://scripts/ui/conquest_ui.gd")
const MenuScript = preload("res://scripts/ui/menu_ui.gd")
const RoundButton = preload("res://scripts/ui/round_button.gd")
const Marker = preload("res://scripts/ui/marker.gd")
const Heroes = preload("res://scripts/player/heroes.gd")

@export var player_path: NodePath
@export var game_data_node_path: NodePath = NodePath("/root/GameData")

var _player: Node
var _game_data: Node

var _root: Control
var _health_bar: ProgressBar
var _stamina_bar: ProgressBar
var _health_label: Label
var _level_label: Label
var _fps_label: Label
var _status_label: Label
var _region_label: Label
var _world_map: Control
var _fps_timer: float = 0.0
var _status_time: float = 4.0
var _region_timer: float = 0.0
var _region_check_timer: float = 0.0
var _current_region: String = ""
var _world_bootstrap: Node

var _joystick_base: Panel
var _joystick_knob: Panel
var _joystick_touch_id: int = -1
var _joystick_origin: Vector2 = Vector2.ZERO
var _joystick_radius: float = 68.0
var _camera_touch_id: int = -1

var _menu: Control
var _conquest_ui: Control
var _buttons: Array[RoundButton] = []
var _touches: Dictionary = {}
var _ignored_button_touches: Dictionary = {}
var _btn_attack: RoundButton
var _btn_skill: RoundButton
var _btn_burst: RoundButton
var _btn_jump: RoundButton
var _btn_dash: RoundButton
var _btn_mount: RoundButton
var _btn_eat: RoundButton
var _btn_menu: RoundButton
var _btn_use: RoundButton
var _hero_buttons: Array[RoundButton] = []
var _near: Node3D
var _near_timer: float = 0.0


func _ready() -> void:
	layer = 10
	_resolve_references()
	_build_ui()
	_connect_player_signals()
	_refresh_initial_bars()
	_attach_conquest_ui.call_deferred()


func _attach_conquest_ui() -> void:
	var manager: Node = get_tree().get_first_node_in_group("conquest")
	if manager == null:
		return
	_conquest_ui = ConquestUIScript.new()
	_root.add_child(_conquest_ui)
	# Tam ekran harita her şeyin üstünde kalsın
	if _world_map != null:
		_root.move_child(_conquest_ui, _world_map.get_index())
	_conquest_ui.call("setup", self, manager, _game_data)
	manager.call("_refresh_objective")
	_menu = MenuScript.new()
	_root.add_child(_menu)
	_menu.call("setup", self)
	# Testlerde açılış ekranı atlanır
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--no-title"):
		_menu.call("open", "baslik")


func show_message(text: String) -> void:
	_status_label.text = text
	_status_time = 4.0


func open_market(village: String) -> void:
	_menu.call("open_market", village)


func open_talk(speaker: String, lines: Array) -> void:
	_menu.call("open_talk", speaker, lines)


# Büyük güç açılırken kahraman adı ekrandan kayar
func _on_burst(hero: String, skill: String) -> void:
	var banner := Label.new()
	banner.text = "%s\n%s" % [hero, skill.to_upper()]
	banner.add_theme_font_size_override("font_size", 40)
	banner.add_theme_color_override("font_color", Color(1.0, 0.93, 0.7))
	banner.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02))
	banner.add_theme_constant_override("outline_size", 10)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.position = Vector2(-420.0, 190.0)
	_root.add_child(banner)
	var tween: Tween = banner.create_tween()
	tween.tween_property(banner, "position:x", 70.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_interval(0.7)
	tween.tween_property(banner, "modulate:a", 0.0, 0.25)
	tween.tween_callback(banner.queue_free)


func open_planting(plot: Node) -> void:
	_menu.call("open_planting", plot)


func release_controls() -> void:
	_joystick_touch_id = -1
	_camera_touch_id = -1
	for index: int in _touches.keys():
		(_touches[index] as RoundButton).release()
	_touches.clear()
	_ignored_button_touches.clear()
	_reset_joystick()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_controls()


func _resolve_references() -> void:
	if not player_path.is_empty() and has_node(player_path):
		_player = get_node(player_path)
	else:
		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		if not players.is_empty():
			_player = players[0]

	if has_node(game_data_node_path):
		_game_data = get_node(game_data_node_path)
	elif get_tree().root.has_node("GameData"):
		_game_data = get_tree().root.get_node("GameData")

	var worlds: Array[Node] = get_tree().get_nodes_in_group("world_bootstrap")
	if not worlds.is_empty():
		_world_bootstrap = worlds[0]


func _make_style(bg: Color, border: Color = Color(0.85, 0.72, 0.42, 0.55), corner_radius: int = 12, border_width: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(corner_radius)
	return style


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HUDRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_root.add_child(Marker.new())
	_build_bars()
	_build_fps_and_status()
	_build_virtual_joystick()
	_build_action_buttons()
	if _world_bootstrap != null and _player is Node3D:
		_world_map = WorldMapScript.new()
		_world_map.name = "WorldMap"
		_world_map.set_anchors_preset(Control.PRESET_FULL_RECT)
		_world_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_world_map)
		_world_map.call("setup", _world_bootstrap, _player as Node3D)


func _build_bars() -> void:
	# Can ve dayanıklılık alt ortada
	_health_bar = _create_progress_bar(130.0, 130.0, Color(0.36, 0.78, 0.34))
	_health_bar.custom_minimum_size = Vector2(340, 14)
	_anchor(_health_bar, Vector2(0.5, 1.0), Rect2(-170, -44, 340, 14))
	_health_label = _create_bar_label("")
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health_label.add_theme_constant_override("outline_size", 5)
	_health_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_anchor(_health_label, Vector2(0.5, 1.0), Rect2(-170, -68, 340, 20))
	_stamina_bar = _create_progress_bar(100.0, 100.0, Color(0.95, 0.76, 0.25))
	_stamina_bar.custom_minimum_size = Vector2(220, 7)
	_anchor(_stamina_bar, Vector2(0.5, 1.0), Rect2(-110, -24, 220, 7))
	_level_label = _create_bar_label("Sv. 1")
	_level_label.add_theme_font_size_override("font_size", 16)
	_level_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	_anchor(_level_label, Vector2(0.5, 1.0), Rect2(-226, -50, 52, 24))


func _anchor(node: Control, anchor: Vector2, rect: Rect2) -> void:
	node.anchor_left = anchor.x
	node.anchor_right = anchor.x
	node.anchor_top = anchor.y
	node.anchor_bottom = anchor.y
	node.offset_left = rect.position.x
	node.offset_top = rect.position.y
	node.offset_right = rect.end.x
	node.offset_bottom = rect.end.y
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)


func _create_bar_label(text_value: String) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	return lbl


func _create_progress_bar(value_now: float, max_val: float, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_val
	bar.value = value_now
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(246, 12)
	bar.add_theme_stylebox_override("background", _make_style(Color(0.15, 0.14, 0.13, 0.9), Color(0.3, 0.28, 0.24, 0.5), 4, 1))
	bar.add_theme_stylebox_override("fill", _make_style(fill_color, fill_color, 4, 0))
	return bar


func _build_fps_and_status() -> void:
	_fps_label = Label.new()
	_fps_label.name = "FPSLabel"
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.offset_left = -210.0
	_fps_label.offset_top = 16.0
	_fps_label.offset_right = -96.0
	_fps_label.offset_bottom = 42.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.text = "FPS: 60"
	_fps_label.add_theme_font_size_override("font_size", 16)
	_fps_label.add_theme_color_override("font_color", Color(0.96, 0.88, 0.55))
	_root.add_child(_fps_label)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.anchor_left = 0.5
	_status_label.anchor_right = 0.5
	_status_label.offset_left = -300.0
	_status_label.offset_top = 16.0
	_status_label.offset_right = 300.0
	_status_label.offset_bottom = 46.0
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.text = "ÖTÜKEN: Kök Börü"
	_status_label.add_theme_font_size_override("font_size", 18)
	_status_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82))
	_root.add_child(_status_label)

	_region_label = Label.new()
	_region_label.name = "RegionBanner"
	_region_label.anchor_left = 0.5
	_region_label.anchor_right = 0.5
	_region_label.offset_left = -200.0
	_region_label.offset_top = 52.0
	_region_label.offset_right = 200.0
	_region_label.offset_bottom = 86.0
	_region_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_region_label.visible = false
	_region_label.add_theme_font_size_override("font_size", 22)
	_region_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.60))
	_root.add_child(_region_label)


func _build_virtual_joystick() -> void:
	_joystick_base = Panel.new()
	_joystick_base.name = "JoystickBase"
	_joystick_base.anchor_top = 1.0
	_joystick_base.anchor_bottom = 1.0
	_joystick_base.offset_left = 36.0
	_joystick_base.offset_top = -178.0
	_joystick_base.offset_right = 176.0
	_joystick_base.offset_bottom = -38.0
	_joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joystick_base.add_theme_stylebox_override("panel", _make_style(Color(0.10, 0.10, 0.10, 0.38), Color(0.86, 0.74, 0.44, 0.55), 70, 2))
	_root.add_child(_joystick_base)

	_joystick_knob = Panel.new()
	_joystick_knob.name = "JoystickKnob"
	_joystick_knob.size = Vector2(56, 56)
	_joystick_knob.position = Vector2(42, 42)
	_joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joystick_knob.add_theme_stylebox_override("panel", _make_style(Color(0.86, 0.72, 0.42, 0.75), Color(1.0, 0.92, 0.70, 0.9), 28, 2))
	_joystick_base.add_child(_joystick_knob)


func _add_button(icon: String, tone: Color, anchor: Vector2, offset: Vector2, r: float, wide: float = 0.0) -> RoundButton:
	var btn := RoundButton.new()
	btn.icon = icon
	btn.tone = tone
	btn.wide = wide
	btn.place(anchor, offset, r)
	_root.add_child(btn)
	_buttons.append(btn)
	return btn


func _build_action_buttons() -> void:
	var br := Vector2(1.0, 1.0)
	var tr := Vector2(1.0, 0.0)
	var cream := Color(0.95, 0.88, 0.68)
	_btn_attack = _add_button("sword", cream, br, Vector2(-106, -108), 64.0)
	_btn_skill = _add_button("bolt", cream, br, Vector2(-244, -76), 46.0)
	_btn_burst = _add_button("star", cream, br, Vector2(-232, -194), 52.0)
	_btn_jump = _add_button("jump", cream, br, Vector2(-86, -250), 40.0)
	_btn_dash = _add_button("dash", cream, br, Vector2(-360, -76), 40.0)
	_btn_mount = _add_button("horse", Color(0.82, 0.62, 0.42), br, Vector2(-356, -176), 32.0)
	_btn_eat = _add_button("food", Color(0.85, 0.55, 0.28), br, Vector2(-450, -90), 32.0)
	_btn_menu = _add_button("menu", cream, tr, Vector2(-48, 46), 28.0)
	_btn_use = _add_button("", cream, br, Vector2(-250, -300), 26.0, 170.0)
	_btn_use.visible = false
	for i: int in range(Heroes.LIST.size()):
		var h: Dictionary = Heroes.LIST[i]
		var b: RoundButton = _add_button("hero", Heroes.COLORS[h["element"]], tr, Vector2(-48, 270 + i * 68), 29.0)
		b.set_meta("letter", str(h["name"]).left(1))
		b.caption = h["name"]
		b.pressed.connect(func() -> void: _player.call("switch_hero", i))
		_hero_buttons.append(b)

	_btn_attack.pressed.connect(func() -> void: _player.call("attack"))
	_btn_skill.pressed.connect(func() -> void: _player.call("use_skill"))
	_btn_burst.pressed.connect(func() -> void: _player.call("use_burst"))
	_btn_jump.pressed.connect(func() -> void:
		_player.call("jump")
		_player.set("glide_held", true))
	_btn_jump.released.connect(func() -> void: _player.set("glide_held", false))
	_btn_dash.pressed.connect(func() -> void:
		_player.call("dash")
		_player.set("dash_held", true))
	_btn_dash.released.connect(func() -> void: _player.set("dash_held", false))
	_btn_mount.pressed.connect(func() -> void: _player.call("toggle_mount"))
	_btn_eat.pressed.connect(func() -> void: _player.call("eat"))
	_btn_menu.pressed.connect(func() -> void: _menu.call("open", "gorev"))
	_btn_use.pressed.connect(_use_near)


func _use_near() -> void:
	if _near != null and is_instance_valid(_near):
		# Parmak kalkınca pencere açık kalsın diye dokunuşu bırak
		_near.call("interact", self)


func _create_action_button(label_text: String, bg_color: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(92, 68)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))
	btn.add_theme_stylebox_override("normal", _make_style(bg_color, Color(0.90, 0.78, 0.48, 0.75), 14, 2))
	btn.add_theme_stylebox_override("pressed", _make_style(bg_color.lightened(0.22), Color(1.0, 0.92, 0.65, 1.0), 14, 2))
	btn.add_theme_stylebox_override("hover", _make_style(bg_color.lightened(0.10), Color(0.95, 0.85, 0.55, 0.85), 14, 2))
	return btn


func _connect_player_signals() -> void:
	if _game_data != null:
		_game_data.connect("gold_earned", _on_gold_earned)
	if _player == null:
		return
	_player.connect("stats_changed", _on_player_stats_changed)
	_player.connect("mount_state_changed", _on_mount_state_changed)
	_player.connect("notice", show_message)
	_player.connect("burst_started", _on_burst)
	Progress.toast.connect(show_message)


func _on_gold_earned(amount: int, total: int) -> void:
	# Ekrandaki önemli bir yazının (görev, seviye, uyarı) üstüne yazma
	if _status_time > 0.0 and not _status_label.text.begins_with("+"):
		return
	show_message("+%d altın  (Toplam: %d)" % [amount, total])


func _refresh_initial_bars() -> void:
	if _player != null:
		_on_player_stats_changed(float(_player.get("health")), float(_player.get("max_health")), float(_player.get("stamina")), float(_player.get("max_stamina")), int(_player.get("kut")))


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= 0.4:
		_fps_timer = 0.0
		_fps_label.text = "FPS: %d/%d" % [Engine.get_frames_per_second(), PerfGuard.target_fps]
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_status_label.text = ""
	if _region_timer > 0.0:
		_region_timer = maxf(0.0, _region_timer - delta)
		if _region_timer == 0.0 and _region_label != null:
			_region_label.visible = false
	_update_buttons()
	_near_timer += delta
	if _near_timer >= 0.2:
		_near_timer = 0.0
		_update_near()

	_region_check_timer += delta
	if _region_check_timer >= 0.5:
		_region_check_timer = 0.0
		if _world_bootstrap != null and _player is Node3D and _world_bootstrap.has_method("get_region_name"):
			var rname: String = str(_world_bootstrap.call("get_region_name", (_player as Node3D).global_position))
			if rname != _current_region:
				_current_region = rname
				_region_label.text = rname
				_region_label.visible = true
				_region_timer = 2.0


func _update_buttons() -> void:
	if _player == null or _hero_buttons.is_empty():
		return
	var active: int = int(_player.get("active"))
	var party: Array = _player.get("party")
	var h: Dictionary = Heroes.LIST[active]
	var tone: Color = Heroes.COLORS[h["element"]]
	var element_icon: String = {"gok": "bolt", "od": "fire", "yel": "wind"}[h["element"]]
	var attack_icon: String = "sword" if not h["ranged"] else ("fire" if h["element"] == "od" else "bow")
	for pair: Array in [[_btn_attack, attack_icon], [_btn_skill, element_icon]]:
		var b: RoundButton = pair[0]
		if b.icon != pair[1] or b.tone != (tone if b == _btn_skill else b.tone):
			b.icon = pair[1]
			if b == _btn_skill:
				b.tone = tone
				_btn_burst.tone = tone
				_btn_burst.queue_redraw()
			b.queue_redraw()
	var left: float = float(party[active]["skill"])
	_btn_skill.cooldown = snappedf(left / float(h["skill_cd"]), 0.02)
	_btn_skill.caption = "%d" % ceili(left) if left > 0.0 else ""
	_btn_burst.charge = snappedf(float(party[active]["energy"]) / 100.0, 0.02)
	for i: int in range(_hero_buttons.size()):
		var b: RoundButton = _hero_buttons[i]
		var top: float = float(Heroes.LIST[i]["hp"]) * Progress.power()
		b.charge = snappedf(float(party[i]["hp"]) / top, 0.02)
		b.cooldown = 1.0 if float(party[i]["hp"]) <= 0.0 else 0.0
		b.modulate.a = 1.0 if i == active else 0.72
		b.scale = Vector2.ONE
	_btn_eat.caption = str(int(Progress.goods["bugday"]) + int(Progress.goods["kavun"]))
	_level_label.text = "Sv. %d" % Progress.level


func _update_near() -> void:
	_near = null
	if _player == null or bool(_player.get("is_dead")):
		_btn_use.visible = false
		return
	var at: Vector3 = (_player as Node3D).global_position
	var best: float = 999.0
	for node: Node in get_tree().get_nodes_in_group("interactables"):
		var item := node as Node3D
		var d: float = Vector2(item.global_position.x - at.x, item.global_position.z - at.z).length()
		if d <= float(item.get("reach")) and d < best:
			best = d
			_near = item
	_btn_use.visible = _near != null
	if _near != null:
		_btn_use.caption = str(_near.call("prompt"))


func _modal_open() -> bool:
	if _menu != null and bool(_menu.call("is_open")):
		return true
	if _conquest_ui != null and bool(_conquest_ui.call("is_open")):
		return true
	return _world_map != null and bool(_world_map.call("is_open"))


func _input(event: InputEvent) -> void:
	var index: int = -1
	var down: bool = false
	var at := Vector2.ZERO
	if event is InputEventScreenTouch:
		index = (event as InputEventScreenTouch).index
		down = (event as InputEventScreenTouch).pressed
		at = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		index = 100
		down = (event as InputEventMouseButton).pressed
		at = (event as InputEventMouseButton).position
	else:
		return
	if down:
		if _modal_open():
			return
		for btn: RoundButton in _buttons:
			if btn.contains(at):
				get_viewport().set_input_as_handled()
				if _touches.values().has(btn):
					_ignored_button_touches[index] = true
					return
				_touches[index] = btn
				btn.press()
				return
	elif _ignored_button_touches.has(index):
		_ignored_button_touches.erase(index)
		get_viewport().set_input_as_handled()
	elif _touches.has(index):
		(_touches[index] as RoundButton).release()
		_touches.erase(index)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _modal_open():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var view_size: Vector2 = get_viewport().get_visible_rect().size
		if touch.pressed:
			if touch.position.x < view_size.x * 0.45 and _joystick_touch_id == -1:
				_joystick_touch_id = touch.index
				_joystick_origin = _joystick_base.global_position + _joystick_base.size * 0.5
				_update_joystick(touch.position)
			elif touch.position.x >= view_size.x * 0.45 and _camera_touch_id == -1:
				_camera_touch_id = touch.index
		else:
			if touch.index == _joystick_touch_id:
				_joystick_touch_id = -1
				_reset_joystick()
			if touch.index == _camera_touch_id:
				_camera_touch_id = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _joystick_touch_id:
			_update_joystick(drag.position)
		elif drag.index == _camera_touch_id:
			_player.set("_camera_yaw", float(_player.get("_camera_yaw")) - drag.relative.x * 0.0065)
			var pitch: float = clampf(float(_player.get("_camera_pitch")) - drag.relative.y * 0.0065, -0.78, 0.25)
			_player.set("_camera_pitch", pitch)


func _update_joystick(touch_pos: Vector2) -> void:
	var offset: Vector2 = touch_pos - _joystick_origin
	var clamped: Vector2 = offset.limit_length(_joystick_radius)
	_joystick_knob.position = (_joystick_base.size - _joystick_knob.size) * 0.5 + clamped
	var normalized_vec: Vector2 = clamped / _joystick_radius
	if _player != null:
		_player.set("_move_touch_vector", normalized_vec)


func _reset_joystick() -> void:
	_joystick_knob.position = (_joystick_base.size - _joystick_knob.size) * 0.5
	if _player != null:
		_player.set("_move_touch_vector", Vector2.ZERO)


func _on_player_stats_changed(health: float, max_health: float, stamina: float, max_stamina: float, _kut: int) -> void:
	_health_bar.max_value = max_health
	_health_bar.value = health
	_health_label.text = "%s  %d / %d" % [Heroes.LIST[int(_player.get("active"))]["name"], ceili(health), int(max_health)]
	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina


func _on_mount_state_changed(is_mounted: bool) -> void:
	show_message("Tulpar'a binildi!" if is_mounted else "Yaya hareket ediliyor.")
