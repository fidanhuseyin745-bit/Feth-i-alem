extends Control

## ÖTÜKEN: Kök Börü — Fetih arayüzü: görev, altın, patron canı, pazar, ölüm/zafer.
## Stil ve buton üretimi mobile_hud.gd yardımcılarından gelir.

var _hud: CanvasLayer
var _manager: Node
var _game_data: Node

var _quest_label: Label
var _gold_label: Label
var _boss_bar: ProgressBar
var _boss_label: Label
var _market_button: Button
var _market_panel: PanelContainer
var _market_note: Label
var _sharpen_button: Button
var _end_panel: Panel
var _end_title: Label
var _end_desc: Label
var _end_button: Button
var _end_is_victory: bool = false
var _tick: float = 0.0


func setup(hud: CanvasLayer, manager: Node, game_data: Node) -> void:
	_hud = hud
	_manager = manager
	_game_data = game_data
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_quest()
	_build_boss_bar()
	_build_market()
	_build_end_panel()
	_manager.connect("objective_changed", func(text: String) -> void: _quest_label.text = text)
	_manager.connect("message", func(text: String) -> void: _hud.call("show_message", text))
	_manager.connect("boss_spawned", _on_boss_spawned)
	_manager.connect("boss_cleared", func() -> void: _show_boss(false))
	_manager.connect("defeated", _on_defeated)
	_manager.connect("victory", _on_victory)


func _panel_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = _hud.call("_make_style", Color(0.08, 0.07, 0.06, 0.92), Color(0.75, 0.62, 0.35, 0.65), 10, 1)
	style.set_content_margin_all(10.0)
	return style


func _label(font_size: int, color: Color = Color(0.95, 0.92, 0.85)) -> Label:
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return lbl


func _button(text: String, color: Color, action: Callable) -> Button:
	var btn: Button = _hud.call("_create_action_button", text, color)
	btn.pressed.connect(action)
	return btn


func _place(node: Control, anchor: Vector2, rect: Rect2) -> void:
	node.anchor_left = anchor.x
	node.anchor_right = anchor.x
	node.anchor_top = anchor.y
	node.anchor_bottom = anchor.y
	node.offset_left = rect.position.x
	node.offset_top = rect.position.y
	node.offset_right = rect.end.x
	node.offset_bottom = rect.end.y
	add_child(node)


func _build_quest() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(panel, Vector2.ZERO, Rect2(18, 172, 270, 60))
	var box := VBoxContainer.new()
	panel.add_child(box)
	_gold_label = _label(14, Color(0.96, 0.88, 0.55))
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(_gold_label)
	_quest_label = _label(13)
	_quest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_quest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_label.custom_minimum_size = Vector2(248, 0)
	box.add_child(_quest_label)


func _build_boss_bar() -> void:
	_boss_label = _label(15, Color(1.0, 0.72, 0.55))
	_boss_label.text = "TEPEGÖZ"
	_place(_boss_label, Vector2(0.5, 0.0), Rect2(-180, 90, 360, 20))
	_boss_bar = _hud.call("_create_progress_bar", 1.0, 1.0, Color(0.78, 0.18, 0.16))
	_place(_boss_bar, Vector2(0.5, 0.0), Rect2(-180, 114, 360, 14))
	_show_boss(false)


func _show_boss(visible_now: bool) -> void:
	_boss_label.visible = visible_now
	_boss_bar.visible = visible_now


func _on_boss_spawned(boss: Node) -> void:
	_boss_bar.max_value = float(boss.get("max_health"))
	_boss_bar.value = _boss_bar.max_value
	_show_boss(true)
	boss.connect("enemy_damaged", func(current: float, _max: float) -> void: _boss_bar.value = current)


func _build_market() -> void:
	_market_button = _button("Pazar", Color(0.36, 0.44, 0.24, 0.92), _toggle_market)
	_market_button.visible = false
	_place(_market_button, Vector2(0.5, 1.0), Rect2(-60, -88, 120, 68))

	_market_panel = PanelContainer.new()
	_market_panel.add_theme_stylebox_override("panel", _panel_style())
	_market_panel.visible = false
	_place(_market_panel, Vector2(0.5, 0.5), Rect2(-160, -170, 320, 300))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_market_panel.add_child(box)
	var title := _label(18, Color(1.0, 0.90, 0.60))
	title.text = "Oba Pazarı"
	box.add_child(title)
	var color := Color(0.30, 0.24, 0.16, 0.95)
	for item: Array in [["Şifa (30 altın)", "heal"], ["12 Islıklı Ok (25 altın)", "arrows"], ["Yada Yükü (60 altın)", "yada"], ["", "sharpen"]]:
		var btn: Button = _button(str(item[0]), color, _on_buy.bind(str(item[1])))
		btn.custom_minimum_size = Vector2(0, 40)
		box.add_child(btn)
		if item[1] == "sharpen":
			_sharpen_button = btn
	_market_note = _label(12)
	box.add_child(_market_note)
	var close: Button = _button("Kapat", Color(0.32, 0.16, 0.14, 0.95), _toggle_market)
	close.custom_minimum_size = Vector2(0, 36)
	box.add_child(close)


func _toggle_market() -> void:
	_market_panel.visible = not _market_panel.visible
	_market_note.text = ""
	_sharpen_button.text = "Akkılıç Bile (%d altın)" % int(_manager.call("sharpen_price"))


func _on_buy(item: String) -> void:
	_market_note.text = str(_manager.call("buy", item))
	_sharpen_button.text = "Akkılıç Bile (%d altın)" % int(_manager.call("sharpen_price"))


func _build_end_panel() -> void:
	_end_panel = Panel.new()
	_end_panel.add_theme_stylebox_override("panel", _hud.call("_make_style", Color(0.06, 0.04, 0.03, 0.86), Color(0.55, 0.44, 0.23), 0, 0))
	_end_panel.visible = false
	_end_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_end_panel)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 16)
	_end_panel.add_child(box)
	_end_title = _label(34, Color(1.0, 0.90, 0.60))
	box.add_child(_end_title)
	_end_desc = _label(16)
	box.add_child(_end_desc)
	_end_button = _button("", Color(0.24, 0.36, 0.28, 0.95), _on_end_pressed)
	_end_button.custom_minimum_size = Vector2(240, 60)
	_end_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_end_button)


func _show_end(title: String, desc: String, button_text: String) -> void:
	_market_panel.visible = false
	_end_title.text = title
	_end_desc.text = desc
	_end_button.text = button_text
	_end_panel.visible = true
	_hud.call("release_controls")


func _on_defeated(lost_gold: int) -> void:
	_end_is_victory = false
	_show_end("Mete Han düştü", "%d altın yitirdin. Fethettiğin obalar sende kalır." % lost_gold, "Han Otağı'nda doğ")


func _on_victory() -> void:
	_end_is_victory = true
	_show_end("FETİH TAMAM!", "Tepegöz devrildi, bozkır artık senin.", "Yeni Sefer")


func _on_end_pressed() -> void:
	_end_panel.visible = false
	if _end_is_victory:
		_manager.call("new_campaign")
	else:
		_manager.call("respawn")


func _process(delta: float) -> void:
	if _manager == null:
		return
	_tick += delta
	if _tick < 0.25:
		return
	_tick = 0.0
	_gold_label.text = "Altın %d  •  Ok %d  •  Yada %d  •  Akkılıç Sv.%d" % [
		int(_game_data.call("get_resource", 0)), int(_game_data.get("islikli_ok_count")),
		int(_game_data.get("yada_stone_charges")), int(_game_data.get("akkilic_level"))]
	var near: bool = bool(_manager.call("is_near_market"))
	_market_button.visible = near and not _end_panel.visible
	if not near:
		_market_panel.visible = false
