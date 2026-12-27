extends CanvasLayer

## ÖTÜKEN: Kök Börü — Mobil HUD ve Multi-Touch Kontroller
## Godot 4.3+ / Statik tipli GDScript / Harici görsel/ses kullanmaz.
## Tüm UI düğümleri kodla, ekran boyutuna uyumlu (responsive) olarak oluşturulur.

const WorldMapScript = preload("res://scripts/ui/world_map.gd")
const ConquestUIScript = preload("res://scripts/ui/conquest_ui.gd")
const BLESSING_COOLDOWN: float = 30.0

@export var player_path: NodePath
@export var game_data_node_path: NodePath = NodePath("/root/GameData")

var _player: Node
var _game_data: Node

var _root: Control
var _health_bar: ProgressBar
var _stamina_bar: ProgressBar
var _kut_bar: ProgressBar
var _health_label: Label
var _stamina_label: Label
var _kut_label: Label
var _fps_label: Label
var _status_label: Label
var _region_label: Label
var _btn_graphics: Button
var _graphics_preset: int = 1
var _world_map: Control
var _fps_timer: float = 0.0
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

var _btn_sword: Button
var _btn_shield: Button
var _btn_arrow: Button
var _btn_tulpar: Button
var _btn_yada: Button
var _btn_blessing: Button
var _shield_pressed: bool = false
var _blessing_timer: float = 0.0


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
	var ui: Control = ConquestUIScript.new()
	_root.add_child(ui)
	# Tam ekran harita her şeyin üstünde kalsın
	if _world_map != null:
		_root.move_child(ui, _world_map.get_index())
	ui.call("setup", self, manager, _game_data)
	manager.call("_refresh_objective")


func show_message(text: String) -> void:
	_status_label.text = text


func release_controls() -> void:
	_joystick_touch_id = -1
	_camera_touch_id = -1
	_reset_joystick()
	_on_shield_up()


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

	_build_top_bars()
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


func _build_top_bars() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 16)
	panel.size = Vector2(270, 108)
	panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.07, 0.06, 0.72), Color(0.75, 0.62, 0.35, 0.65), 10, 1))
	_root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	# Can barı
	_health_label = _create_bar_label("Can: 120 / 120")
	vbox.add_child(_health_label)
	_health_bar = _create_progress_bar(120.0, 120.0, Color(0.78, 0.18, 0.16))
	vbox.add_child(_health_bar)

	# Dayanıklılık barı
	_stamina_label = _create_bar_label("Dayanıklılık: 100 / 100")
	vbox.add_child(_stamina_label)
	_stamina_bar = _create_progress_bar(100.0, 100.0, Color(0.24, 0.68, 0.36))
	vbox.add_child(_stamina_bar)

	# Kut barı
	_kut_label = _create_bar_label("Kut: 50")
	vbox.add_child(_kut_label)
	_kut_bar = _create_progress_bar(50.0, 100.0, Color(0.22, 0.66, 0.90))
	vbox.add_child(_kut_bar)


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
	_fps_label.offset_left = -120.0
	_fps_label.offset_top = 16.0
	_fps_label.offset_right = -18.0
	_fps_label.offset_bottom = 42.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.text = "FPS: 60"
	_fps_label.add_theme_font_size_override("font_size", 16)
	_fps_label.add_theme_color_override("font_color", Color(0.96, 0.88, 0.55))
	_root.add_child(_fps_label)

	_btn_graphics = Button.new()
	_btn_graphics.name = "GraphicsButton"
	_btn_graphics.anchor_left = 1.0
	_btn_graphics.anchor_right = 1.0
	_btn_graphics.offset_left = -128.0
	_btn_graphics.offset_top = 46.0
	_btn_graphics.offset_right = -18.0
	_btn_graphics.offset_bottom = 78.0
	_btn_graphics.text = "Dengeli"
	_btn_graphics.focus_mode = Control.FOCUS_NONE
	_btn_graphics.add_theme_font_size_override("font_size", 13)
	_btn_graphics.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	_btn_graphics.add_theme_stylebox_override("normal", _make_style(Color(0.12, 0.14, 0.18, 0.82), Color(0.75, 0.65, 0.40, 0.65), 8, 1))
	_btn_graphics.pressed.connect(_on_graphics_pressed)
	_root.add_child(_btn_graphics)

	var btn_sound: Button = _btn_graphics.duplicate(0)
	btn_sound.name = "SoundButton"
	btn_sound.offset_left = -246.0
	btn_sound.offset_right = -136.0
	btn_sound.text = "Ses: Kapalı" if Sfx.muted else "Ses: Açık"
	btn_sound.pressed.connect(func() -> void: btn_sound.text = "Ses: Kapalı" if Sfx.toggle_mute() else "Ses: Açık")
	_root.add_child(btn_sound)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.anchor_left = 0.5
	_status_label.anchor_right = 0.5
	_status_label.offset_left = -180.0
	_status_label.offset_top = 16.0
	_status_label.offset_right = 180.0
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


func _build_action_buttons() -> void:
	var container := GridContainer.new()
	container.name = "ActionButtons"
	container.columns = 3
	container.anchor_left = 1.0
	container.anchor_top = 1.0
	container.anchor_right = 1.0
	container.anchor_bottom = 1.0
	container.offset_left = -318.0
	container.offset_top = -176.0
	container.offset_right = -20.0
	container.offset_bottom = -22.0
	container.add_theme_constant_override("h_separation", 10)
	container.add_theme_constant_override("v_separation", 10)
	_root.add_child(container)

	_btn_sword = _create_action_button("Akkılıç", Color(0.66, 0.22, 0.18, 0.88))
	_btn_sword.pressed.connect(_on_sword_pressed)
	container.add_child(_btn_sword)

	_btn_shield = _create_action_button("Kalkan", Color(0.28, 0.40, 0.56, 0.88))
	_btn_shield.button_down.connect(_on_shield_down)
	_btn_shield.button_up.connect(_on_shield_up)
	container.add_child(_btn_shield)

	_btn_arrow = _create_action_button("Islıklı Ok", Color(0.58, 0.44, 0.18, 0.88))
	_btn_arrow.pressed.connect(_on_arrow_pressed)
	container.add_child(_btn_arrow)

	_btn_tulpar = _create_action_button("Tulpar", Color(0.36, 0.26, 0.18, 0.88))
	_btn_tulpar.pressed.connect(_on_tulpar_pressed)
	container.add_child(_btn_tulpar)

	_btn_yada = _create_action_button("Yada Taşı", Color(0.18, 0.48, 0.66, 0.88))
	_btn_yada.pressed.connect(_on_yada_pressed)
	container.add_child(_btn_yada)

	_btn_blessing = _create_action_button("Tanrı Lütfu", Color(0.46, 0.30, 0.62, 0.88))
	_btn_blessing.pressed.connect(_on_blessing_pressed)
	container.add_child(_btn_blessing)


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
	if _player == null:
		return
	if _player.has_signal("stats_changed"):
		_player.connect("stats_changed", _on_player_stats_changed)
	if _player.has_signal("mount_state_changed"):
		_player.connect("mount_state_changed", _on_mount_state_changed)
	if _player.has_signal("akkilic_attack_performed"):
		_player.connect("akkilic_attack_performed", _on_akkilic_attack_performed)
	if _player.has_signal("yada_storm_activated"):
		_player.connect("yada_storm_activated", _on_yada_storm_activated)
	if _player.has_signal("player_defeated"):
		_player.connect("player_defeated", _on_player_defeated)


func _refresh_initial_bars() -> void:
	if _player != null:
		var h: float = float(_player.get("health"))
		var mh: float = float(_player.get("max_health"))
		var s: float = float(_player.get("stamina"))
		var ms: float = float(_player.get("max_stamina"))
		var k: int = int(_player.get("kut"))
		_on_player_stats_changed(h, mh, s, ms, k)


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= 0.4:
		_fps_timer = 0.0
		if _fps_label != null:
			_fps_label.text = "FPS: %d/%d" % [Engine.get_frames_per_second(), PerfGuard.target_fps]
	if _region_timer > 0.0:
		_region_timer = maxf(0.0, _region_timer - delta)
		if _region_timer == 0.0 and _region_label != null:
			_region_label.visible = false

	if _blessing_timer > 0.0:
		_blessing_timer = maxf(0.0, _blessing_timer - delta)
		_btn_blessing.text = "Lütuf %d" % ceili(_blessing_timer) if _blessing_timer > 0.0 else "Tanrı Lütfu"
		_btn_blessing.disabled = _blessing_timer > 0.0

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


func _on_graphics_pressed() -> void:
	_graphics_preset = (_graphics_preset + 1) % 3
	var names: Array[String] = ["Akıcı", "Dengeli", "Güzel"]
	_btn_graphics.text = names[_graphics_preset]
	if _world_bootstrap != null and _world_bootstrap.has_method("apply_graphics_preset"):
		_world_bootstrap.call("apply_graphics_preset", _graphics_preset)
	_status_label.text = "Grafik: %s" % names[_graphics_preset]


func _unhandled_input(event: InputEvent) -> void:
	if _player == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var view_size: Vector2 = get_viewport().get_visible_rect().size
		if touch.pressed:
			if touch.position.x < view_size.x * 0.45 and _joystick_touch_id == -1:
				_joystick_touch_id = touch.index
				_joystick_origin = _joystick_base.global_position + _joystick_base.size * 0.5
				_update_joystick(touch.position)
			elif touch.position.x >= view_size.x * 0.45 and touch.position.y < view_size.y * 0.70 and _camera_touch_id == -1:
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


func _on_player_stats_changed(health: float, max_health: float, stamina: float, max_stamina: float, kut: int) -> void:
	_health_bar.max_value = max_health
	_health_bar.value = health
	_health_label.text = "Can: %d / %d" % [int(health), int(max_health)]

	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina
	_stamina_label.text = "Dayanıklılık: %d / %d" % [int(stamina), int(max_stamina)]

	_kut_bar.max_value = 100.0
	_kut_bar.value = clampf(float(kut), 0.0, 100.0)
	_kut_label.text = "Kut: %d" % kut


func _on_mount_state_changed(is_mounted: bool) -> void:
	_btn_tulpar.text = "İn" if is_mounted else "Tulpar"
	_status_label.text = "Tulpar'a binildi!" if is_mounted else "Yaya hareket ediliyor."


func _on_akkilic_attack_performed(combo_step: int, damage: int) -> void:
	_status_label.text = "Akkılıç Kombo %d (%d hasar)" % [combo_step, damage]


func _on_yada_storm_activated(_center: Vector3, _radius: float, damage: int) -> void:
	_status_label.text = "Yada Taşı Fırtınası! (%d hasar)" % damage


func _on_player_defeated() -> void:
	_status_label.text = "Mete Han düştü!"


func _on_sword_pressed() -> void:
	if _player != null and _player.has_method("perform_akkilic_attack"):
		_player.call("perform_akkilic_attack")


func _on_shield_down() -> void:
	_shield_pressed = true
	if _player != null and _player.has_method("set_blocking"):
		_player.call("set_blocking", true)


func _on_shield_up() -> void:
	_shield_pressed = false
	if _player != null and _player.has_method("set_blocking"):
		_player.call("set_blocking", false)


func _on_arrow_pressed() -> void:
	if _player != null and _player.has_method("fire_islikli_ok"):
		var ok: bool = bool(_player.call("fire_islikli_ok"))
		_status_label.text = "Islıklı Ok atıldı!" if ok else "Islıklı Ok yetersiz veya beklemede."


func _on_tulpar_pressed() -> void:
	if _player != null and _player.has_method("toggle_mount"):
		_player.call("toggle_mount")


func _on_yada_pressed() -> void:
	if _player != null and _player.has_method("activate_yada_storm"):
		var ok: bool = bool(_player.call("activate_yada_storm"))
		if not ok:
			_status_label.text = "Yada Taşı beklemede veya yük kalmadı."


func _on_blessing_pressed() -> void:
	if _blessing_timer > 0.0 or _game_data == null or _player == null or bool(_player.get("is_dead")):
		return
	_blessing_timer = BLESSING_COOLDOWN
	_game_data.call("add_deity_favor", 0, 5)
	_game_data.call("add_resource", 4, 8)
	_game_data.call("cleanse_erlik_curse", 1)
	_player.call("heal", 35.0)
	_status_label.text = "Kök Tengri lütfu: +35 can, +8 Kut"
