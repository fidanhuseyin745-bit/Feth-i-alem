extends Control

## ÖTÜKEN: Kök Börü — FPS Dostu Mini Harita & Tam Ekran Dünya Haritası
## İkinci SubViewport veya tepe Camera3D KULLANMAZ.
## Açılışta 1 kez 256x256 ImageTexture üretir (eskitilmiş parşömen/deri teması).

const MAP_IMG_SIZE: int = 256
const WORLD_SIZE: float = 640.0
const HALF_WORLD: float = 320.0

var _world: Node
var _player: Node3D
var _map_tex: ImageTexture
var _oba_list: Array[Dictionary] = []
var _waypoint_pos: Vector2 = Vector2.ZERO
var _has_waypoint: bool = false
var _selected_oba: Dictionary = {}

var _minimap_panel: Panel
var _minimap_rect: TextureRect
var _player_dot: ColorRect
var _waypoint_dot: ColorRect
var _region_label: Label

var _fullscreen_overlay: Panel
var _full_map_rect: TextureRect
var _info_card: PanelContainer
var _info_title: Label
var _info_desc: Label
var _btn_fast_travel: Button
var _refresh_timer: float = 0.0


func setup(world_bootstrap: Node, player_node: Node3D) -> void:
	_world = world_bootstrap
	_player = player_node
	if _world != null and _world.has_method("get_oba_list"):
		_oba_list = []
		for oba: Dictionary in _world.call("get_oba_list"):
			var copy: Dictionary = oba.duplicate()
			var stone: String = {"han_otagi": "han", "dogu_ormani": "dogu"}.get(copy.get("id", ""), "")
			for site: Array in _world.get("WAYPOINT_SITES"):
				if (site[2] as Vector2).distance_to(copy["pos"]) < 45.0:
					stone = site[0]
			if stone != "":
				copy["stone"] = stone
			_oba_list.append(copy)
	_bake_map_texture()
	_build_minimap()
	_build_fullscreen_map()


func _make_style(bg: Color, border: Color, corner: int = 8, bw: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(corner)
	return s


func _bake_map_texture() -> void:
	var img := Image.create_empty(MAP_IMG_SIZE, MAP_IMG_SIZE, false, Image.FORMAT_RGBA8)
	for py: int in range(MAP_IMG_SIZE):
		for px: int in range(MAP_IMG_SIZE):
			var wx: float = -HALF_WORLD + (float(px) / float(MAP_IMG_SIZE - 1)) * WORLD_SIZE
			var wz: float = -HALF_WORLD + (float(py) / float(MAP_IMG_SIZE - 1)) * WORLD_SIZE
			var h: float = 0.0
			var is_river: bool = false
			var road_d: float = 999.0
			if _world != null:
				h = float(_world.call("get_terrain_height", wx, wz))
				is_river = bool(_world.call("is_river_zone", wx, wz))
				road_d = float(_world.call("get_road_distance", wx, wz))

			var col := Color(0.24, 0.22, 0.16, 1.0) # Koyu parşömen bozkır
			if is_river and h < -0.5:
				col = Color(0.12, 0.26, 0.29, 1.0) # Gök Nehir
			elif road_d < 7.0:
				col = Color(0.46, 0.39, 0.28, 1.0) # Toprak kervan yolu
			elif wx < -110.0 and h > 3.0:
				var cs: float = clampf(h * 0.015, -0.06, 0.08)
				col = Color(0.38, 0.24, 0.19, 1.0) + Color(cs, cs * 0.8, cs * 0.7, 0.0) # Kızıl Kanyon
			elif h > 14.0:
				col = Color(0.55, 0.54, 0.52, 1.0) # Yüksek dağ
			else:
				var forest_blend: float = clampf((wx - 90.0) / 80.0, 0.0, 1.0) * (0.5 + 0.5 * sin(wx * 0.07) * cos(wz * 0.07))
				var shade: float = clampf(h * 0.018, -0.08, 0.10)
				col = col.lerp(Color(0.18, 0.25, 0.14, 1.0), forest_blend * 0.65) + Color(shade, shade * 0.9, shade * 0.7, 0.0)
			img.set_pixel(px, py, col)

	_map_tex = ImageTexture.create_from_image(img)


func _build_minimap() -> void:
	_minimap_panel = Panel.new()
	_minimap_panel.name = "MiniMapPanel"
	_minimap_panel.anchor_left = 1.0
	_minimap_panel.anchor_right = 1.0
	_minimap_panel.offset_left = -152.0
	_minimap_panel.offset_top = 86.0
	_minimap_panel.offset_right = -18.0
	_minimap_panel.offset_bottom = 220.0
	_minimap_panel.add_theme_stylebox_override("panel", _make_style(Color(0.12, 0.10, 0.08, 0.88), Color(0.55, 0.44, 0.23, 0.95), 8, 2))
	add_child(_minimap_panel)

	_minimap_rect = TextureRect.new()
	_minimap_rect.texture = _map_tex
	_minimap_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_minimap_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_minimap_rect.offset_left = 4.0
	_minimap_rect.offset_top = 4.0
	_minimap_rect.offset_right = -4.0
	_minimap_rect.offset_bottom = -4.0
	_minimap_rect.gui_input.connect(_on_minimap_gui_input)
	_minimap_panel.add_child(_minimap_rect)

	# K / G / D / B pusula harfleri
	var compass_data: Array[Array] = [
		["K", Vector2(58, 2)], ["G", Vector2(58, 112)],
		["B", Vector2(4, 56)], ["D", Vector2(114, 56)]
	]
	for item: Array in compass_data:
		var lbl := Label.new()
		lbl.text = str(item[0])
		lbl.position = item[1]
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(0.90, 0.78, 0.50))
		_minimap_panel.add_child(lbl)

	# Oba simgeleri
	for oba: Dictionary in _oba_list:
		var dot := ColorRect.new()
		dot.size = Vector2(6, 6)
		dot.color = oba["color"]
		var p: Vector2 = _world_to_rect(oba["pos"], Vector2(126, 126))
		dot.position = p - Vector2(3, 3)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_minimap_rect.add_child(dot)

	_waypoint_dot = ColorRect.new()
	_waypoint_dot.size = Vector2(7, 7)
	_waypoint_dot.color = Color(0.95, 0.80, 0.25)
	_waypoint_dot.visible = false
	_waypoint_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_rect.add_child(_waypoint_dot)

	_player_dot = ColorRect.new()
	_player_dot.size = Vector2(8, 8)
	_player_dot.color = Color(1.0, 0.96, 0.85)
	_player_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_rect.add_child(_player_dot)

	_region_label = Label.new()
	_region_label.position = Vector2(-10, 136)
	_region_label.size = Vector2(154, 22)
	_region_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_region_label.text = "Han Otağı"
	_region_label.add_theme_font_size_override("font_size", 12)
	_region_label.add_theme_color_override("font_color", Color(0.88, 0.78, 0.56))
	_minimap_panel.add_child(_region_label)


func _build_fullscreen_map() -> void:
	_fullscreen_overlay = Panel.new()
	_fullscreen_overlay.name = "FullscreenMap"
	_fullscreen_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fullscreen_overlay.visible = false
	_fullscreen_overlay.add_theme_stylebox_override("panel", _make_style(Color(0.09, 0.07, 0.05, 0.94), Color(0.55, 0.44, 0.23, 0.95), 0, 2))
	add_child(_fullscreen_overlay)

	var title := Label.new()
	title.text = "ÖTÜKEN DÜNYA HARİTASI"
	title.anchor_left = 0.5
	title.anchor_right = 0.5
	title.offset_left = -180.0
	title.offset_top = 16.0
	title.offset_right = 180.0
	title.offset_bottom = 48.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.88, 0.75, 0.48))
	_fullscreen_overlay.add_child(title)

	var btn_close := Button.new()
	btn_close.text = "Kapat"
	btn_close.anchor_left = 1.0
	btn_close.anchor_right = 1.0
	btn_close.offset_left = -110.0
	btn_close.offset_top = 16.0
	btn_close.offset_right = -24.0
	btn_close.offset_bottom = 52.0
	btn_close.add_theme_stylebox_override("normal", _make_style(Color(0.32, 0.16, 0.14), Color(0.65, 0.50, 0.30), 6, 1))
	btn_close.pressed.connect(func() -> void: _fullscreen_overlay.visible = false)
	_fullscreen_overlay.add_child(btn_close)

	_full_map_rect = TextureRect.new()
	_full_map_rect.texture = _map_tex
	_full_map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_full_map_rect.anchor_left = 0.5
	_full_map_rect.anchor_top = 0.5
	_full_map_rect.anchor_right = 0.5
	_full_map_rect.anchor_bottom = 0.5
	_full_map_rect.offset_left = -240.0
	_full_map_rect.offset_top = -230.0
	_full_map_rect.offset_right = 240.0
	_full_map_rect.offset_bottom = 250.0
	_full_map_rect.gui_input.connect(_on_full_map_gui_input)
	_fullscreen_overlay.add_child(_full_map_rect)

	for oba: Dictionary in _oba_list:
		var btn := Button.new()
		btn.text = str(oba["name"])
		btn.size = Vector2(108, 28)
		var pos2d: Vector2 = _world_to_rect(oba["pos"], Vector2(480, 480))
		btn.position = pos2d - Vector2(54, 14)
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_stylebox_override("normal", _make_style(Color(0.16, 0.13, 0.10, 0.90), oba["color"], 6, 2))
		var oba_copy: Dictionary = oba
		btn.pressed.connect(func() -> void: _select_oba(oba_copy))
		_full_map_rect.add_child(btn)

	_info_card = PanelContainer.new()
	_info_card.anchor_left = 0.5
	_info_card.anchor_top = 1.0
	_info_card.anchor_right = 0.5
	_info_card.anchor_bottom = 1.0
	_info_card.offset_left = -260.0
	_info_card.offset_top = -94.0
	_info_card.offset_right = 260.0
	_info_card.offset_bottom = -16.0
	_info_card.add_theme_stylebox_override("panel", _make_style(Color(0.14, 0.11, 0.08, 0.95), Color(0.55, 0.44, 0.23, 0.95), 8, 2))
	_fullscreen_overlay.add_child(_info_card)

	var hbox := HBoxContainer.new()
	_info_card.add_child(hbox)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(vbox)

	_info_title = Label.new()
	_info_title.text = "Bir yer seç veya iz bırakmak için haritaya dokun"
	_info_title.add_theme_font_size_override("font_size", 15)
	_info_title.add_theme_color_override("font_color", Color(0.92, 0.80, 0.52))
	vbox.add_child(_info_title)

	_info_desc = Label.new()
	_info_desc.text = "Dost köylere Hızlı Git kullanılabilir."
	_info_desc.add_theme_font_size_override("font_size", 12)
	_info_desc.add_theme_color_override("font_color", Color(0.78, 0.72, 0.62))
	vbox.add_child(_info_desc)

	_btn_fast_travel = Button.new()
	_btn_fast_travel.text = "Hızlı Git"
	_btn_fast_travel.custom_minimum_size = Vector2(118, 44)
	_btn_fast_travel.disabled = true
	_btn_fast_travel.add_theme_stylebox_override("normal", _make_style(Color(0.24, 0.36, 0.28), Color(0.55, 0.72, 0.58), 6, 1))
	_btn_fast_travel.pressed.connect(_on_fast_travel_pressed)
	hbox.add_child(_btn_fast_travel)


func is_open() -> bool:
	return _fullscreen_overlay != null and _fullscreen_overlay.visible


func _world_to_rect(wpos: Vector2, rect_size: Vector2) -> Vector2:
	var nx: float = clampf((wpos.x + HALF_WORLD) / WORLD_SIZE, 0.0, 1.0)
	var nz: float = clampf((wpos.y + HALF_WORLD) / WORLD_SIZE, 0.0, 1.0)
	return Vector2(nx * rect_size.x, nz * rect_size.y)


func _on_minimap_gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		_fullscreen_overlay.visible = true


func _on_full_map_gui_input(event: InputEvent) -> void:
	var clicked: bool = false
	var local_pos: Vector2 = Vector2.ZERO
	if event is InputEventMouseButton and event.pressed:
		clicked = true
		local_pos = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch and event.pressed:
		clicked = true
		local_pos = (event as InputEventScreenTouch).position
	if not clicked:
		return

	var rsize: Vector2 = _full_map_rect.size
	var wx: float = (local_pos.x / maxf(1.0, rsize.x)) * WORLD_SIZE - HALF_WORLD
	var wz: float = (local_pos.y / maxf(1.0, rsize.y)) * WORLD_SIZE - HALF_WORLD
	_waypoint_pos = Vector2(wx, wz)
	_has_waypoint = true
	_waypoint_dot.visible = true
	_waypoint_dot.position = _world_to_rect(_waypoint_pos, _minimap_rect.size) - Vector2(3.5, 3.5)
	if _world != null and _world.has_method("set_waypoint"):
		_world.call("set_waypoint", Vector3(wx, 0.0, wz))
	_info_title.text = "İz Bırakıldı"
	_info_desc.text = "Koordinat: %d, %d" % [int(wx), int(wz)]


func _select_oba(oba: Dictionary) -> void:
	_selected_oba = oba
	_info_title.text = "%s — %s" % [str(oba["name"]), str(oba["faction"])]
	var open: bool = oba.has("stone") and Progress.waypoints.has(oba["stone"])
	_info_desc.text = str(oba["features"]) if open else str(oba["features"]) + " (Işınlanmak için Gök Taşı'nı uyandır)"
	_btn_fast_travel.disabled = not open


func _on_fast_travel_pressed() -> void:
	if _selected_oba.is_empty() or _player == null:
		return
	var target: Vector2 = _selected_oba["pos"]
	for stone: Node in get_tree().get_nodes_in_group("waypoints"):
		var at := Vector2((stone as Node3D).global_position.x, (stone as Node3D).global_position.z)
		if stone.get("waypoint_id") == _selected_oba.get("stone"):
			target = at - Vector2(0.0, 12.0) + Vector2(2.5, 2.5)
	var y: float = 0.5
	if _world != null and _world.has_method("get_terrain_height"):
		y = float(_world.call("get_terrain_height", target.x, target.y + 12.0)) + 1.0
	_player.global_position = Vector3(target.x, y, target.y + 12.0)
	_fullscreen_overlay.visible = false


func _process(delta: float) -> void:
	_refresh_timer += delta
	if _refresh_timer < 0.2:
		return
	_refresh_timer = 0.0
	if _player == null or not is_instance_valid(_player):
		return
	var p2 := Vector2(_player.global_position.x, _player.global_position.z)
	_player_dot.position = _world_to_rect(p2, _minimap_rect.size) - Vector2(4, 4)
	if _world != null and _world.has_method("get_region_name"):
		_region_label.text = str(_world.call("get_region_name", _player.global_position))
