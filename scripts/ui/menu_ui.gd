extends Control

## Açılış ekranı, duraklatma menüsü (görev, çanta, ayar), pazar ve ekim pencereleri.
## Açıkken oyun durur.

const Heroes = preload("res://scripts/player/heroes.gd")

var _hud: CanvasLayer
var _shade: ColorRect
var _panel: PanelContainer
var _box: VBoxContainer
var _page: String = ""
var _village: String = ""
var _plot: Node
var _note: String = ""
var _confirm_new: bool = false
var _speaker: String = ""
var _lines: Array = []
var _line: int = 0


func setup(hud: CanvasLayer) -> void:
	_hud = hud
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ColorRect.new()
	_shade.color = Color(0.02, 0.03, 0.06, 0.62)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	add_child(_shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	var style: StyleBoxFlat = _hud.call("_make_style", Color(0.08, 0.10, 0.16, 0.96), Color(0.85, 0.74, 0.46, 0.8), 18, 2)
	style.set_content_margin_all(18.0)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.visible = false
	center.add_child(_panel)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(540, 0)
	_box.add_theme_constant_override("separation", 10)
	_panel.add_child(_box)


func is_open() -> bool:
	return _page != ""


func open(page: String) -> void:
	_page = page
	_note = ""
	_confirm_new = false
	_hud.call("release_controls")
	_shade.visible = true
	_panel.visible = true
	get_tree().paused = true
	_render()


func open_market(village: String) -> void:
	_village = village
	open("pazar")


func open_planting(plot: Node) -> void:
	_plot = plot
	open("ekim")


func open_talk(speaker: String, lines: Array) -> void:
	_speaker = speaker
	_lines = lines
	_line = 0
	open("konus")


func close() -> void:
	_page = ""
	_shade.visible = false
	_panel.visible = false
	get_tree().paused = false


func _text(value: String, size_px: int = 15, color: Color = Color(0.94, 0.93, 0.88), parent: Node = null) -> Label:
	var lbl := Label.new()
	lbl.text = value
	lbl.add_theme_font_size_override("font_size", size_px)
	lbl.add_theme_color_override("font_color", color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(parent if parent != null else _box).add_child(lbl)
	return lbl


func _button(text: String, action: Callable, parent: Node = null, color: Color = Color(0.22, 0.30, 0.44, 0.95)) -> Button:
	var btn: Button = _hud.call("_create_action_button", text, color)
	btn.custom_minimum_size = Vector2(0, 48)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(action)
	(parent if parent != null else _box).add_child(btn)
	return btn


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	return row


func _render() -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	match _page:
		"baslik": _page_title()
		"nasil": _page_help()
		"gorev", "canta", "ayar": _page_pause()
		"pazar": _page_market()
		"ekim": _page_planting()
		"konus": _page_talk()
		"takim": _page_pause()


func _page_title() -> void:
	var gold := Color(1.0, 0.88, 0.55)
	_text("ÖTÜKEN: KÖK BÖRÜ", 34, gold)
	_text("Üç yiğit, dört kale, bereketli bozkır", 15)
	if Progress.claim_daily_reward():
		_text("Günlük ödül alındı: +%d altın!" % Progress.DAILY_REWARD_GOLD, 18, gold)
	else:
		_text("Günlük ödül: günde bir kez alınır.", 14, Color(0.82, 0.9, 0.72))
	_button("Oyuna Başla", close, null, Color(0.20, 0.42, 0.34, 0.95))
	_button("Nasıl Oynanır", open.bind("nasil"))
	_button("Eminim, kaydı sil" if _confirm_new else "Yeni Sefer", _on_new_game, null, Color(0.42, 0.22, 0.18, 0.95))


func _on_new_game() -> void:
	if not _confirm_new:
		_confirm_new = true
		_render()
		return
	close()
	get_tree().get_first_node_in_group("conquest").call("new_campaign")


func _page_help() -> void:
	_text("Nasıl Oynanır", 22, Color(1.0, 0.88, 0.55))
	for line: String in [
		"Sol çubukla yürü, ekranın sağını kaydırarak bak.",
		"Sağdaki yüzlerle kahraman değiştir: Mete Han (gök), Umay (ateş), Asena (yel).",
		"İki farklı elementi aynı düşmana vurursan tepkime olur, hasar katlanır.",
		"Yıldız butonu dolunca büyük güç açılır.",
		"Zıpla, havada bir daha basılı tut: kanat açılır.",
		"Köylerde tarla ek ve biç, pazarda ucuza al pahalıya sat. Ekin aynı zamanda yemeğindir.",
		"Işık sütununu takip et ve dört kaleyi fethet."]:
		_text(line, 14)
	_button("Geri", open.bind("baslik"))


func _page_pause() -> void:
	var tabs: HBoxContainer = _row()
	for tab: Array in [["Görevler", "gorev"], ["Takım", "takim"], ["Çanta", "canta"], ["Ayarlar", "ayar"]]:
		_button(tab[0], open.bind(tab[1]), tabs, Color(0.40, 0.34, 0.18, 0.98) if _page == tab[1] else Color(0.18, 0.22, 0.32, 0.95))
	if _page == "takim":
		var gold: int = int(get_node("/root/GameData").call("get_resource", 0))
		_text("Altının: %d   •   Takım seviyesi %d" % [gold, Progress.level], 15, Color(0.96, 0.88, 0.55))
		for h: Dictionary in Heroes.LIST:
			var id: String = h["id"]
			var row: HBoxContainer = _row()
			var damage: int = int(float(h["damage"]) * Progress.power() * Progress.weapon_power(id))
			var info: Label = _text("%s — silah %d\ncan %d • saldırı %d\n%s / %s" % [h["name"], Progress.weapons[id], int(float(h["hp"]) * Progress.power()), damage, h["skill"], h["burst"]], 14, Heroes.COLORS[h["element"]].lightened(0.4), row)
			info.custom_minimum_size = Vector2(330, 0)
			var btn: Button = _button("Geliştir (%d altın)" % Progress.weapon_cost(id) if Progress.weapons[id] < 10 else "En üst", func() -> void:
				if Progress.upgrade_weapon(id):
					Sfx.play("altin")
				_render(), row, Color(0.40, 0.30, 0.16, 0.95))
			btn.disabled = Progress.weapons[id] >= 10 or gold < Progress.weapon_cost(id)
	elif _page == "gorev":
		if Progress.story_goal() != "":
			_text("Ana görev: %s" % Progress.story_goal(), 16, Color(1.0, 0.85, 0.45))
		for q: Dictionary in Progress.QUESTS:
			var done: bool = Progress.claimed.has(q["id"])
			var have: int = mini(int(q["goal"]), int(Progress.stats.get(q["stat"], 0)))
			_text("%s %s   %d/%d   (%d altın)" % ["✔" if done else "•", q["text"], have, q["goal"], q["gold"]], 15,
				Color(0.6, 0.95, 0.65) if done else Color(0.94, 0.93, 0.88))
	elif _page == "canta":
		_text("Seviye %d   •   Deneyim %d/%d" % [Progress.level, Progress.xp, Progress.xp_needed()], 16)
		for crop: String in Progress.CROPS:
			_text("%s: %d" % [Progress.CROPS[crop]["name"], Progress.goods[crop]], 16)
		_text("Balık: %d" % int(Progress.goods.get("balik", 0)), 16)
		_button("Yemek ye", func() -> void:
			var player: Node = get_tree().get_first_node_in_group("player")
			player.call("eat")
			_render())
	else:
		var world: Node = get_tree().get_first_node_in_group("world_bootstrap")
		_button("Grafik: %s" % ["Akıcı", "Dengeli", "Güzel"][PerfGuard.preset], func() -> void:
			world.call("apply_graphics_preset", (PerfGuard.preset + 1) % 3)
			_render())
		_text(["Eski telefonlar için: gölgesiz, az ot.", "Önerilen: gölgeli ve pürüzsüz kenarlar.", "Güçlü telefonlar için: en net görüntü, uzak görüş, parıltı."][PerfGuard.preset], 13)
		_button("Müzik: Açık" if Sfx.music_enabled else "Müzik: Kapalı", func() -> void:
			Sfx.toggle_music()
			_render())
		_button("Ses efektleri: Açık" if Sfx.sfx_enabled else "Ses efektleri: Kapalı", func() -> void:
			Sfx.toggle_sfx()
			_render())
		_button("Ana Ekran", open.bind("baslik"))
	_button("Oyuna Dön", close, null, Color(0.20, 0.42, 0.34, 0.95))


func _page_market() -> void:
	var manager: Node = get_tree().get_first_node_in_group("conquest")
	var gold: int = int(get_node("/root/GameData").call("get_resource", 0))
	_text(Progress.VILLAGES[_village]["name"], 22, Color(1.0, 0.88, 0.55))
	_text("Altının: %d" % gold, 15, Color(0.96, 0.88, 0.55))
	for crop: String in Progress.CROPS:
		var row: HBoxContainer = _row()
		var name_label: Label = _text("%s\nçanta %d • tezgâh %d" % [Progress.CROPS[crop]["name"], Progress.goods[crop], Progress.stock[_village][crop]], 14, Color(0.94, 0.93, 0.88), row)
		name_label.custom_minimum_size = Vector2(170, 0)
		_button("Sat +%d" % Progress.sell_price(_village, crop), _trade.bind("sell", crop, 1), row, Color(0.20, 0.42, 0.30, 0.95))
		_button("Hepsini sat", _trade.bind("sell", crop, 999), row, Color(0.20, 0.36, 0.30, 0.95))
		_button("Al -%d" % Progress.buy_price(_village, crop), _trade.bind("buy", crop, 1), row, Color(0.40, 0.28, 0.18, 0.95))
	var fish_count: int = int(Progress.goods.get("balik", 0))
	if fish_count > 0:
		var fish_row: HBoxContainer = _row()
		_text("Balık\nçantada %d" % fish_count, 14, Color(0.94, 0.93, 0.88), fish_row)
		_button("Balık sat +%d" % Progress.sell_price(_village, "balik"), _trade.bind("sell", "balik", 1), fish_row, Color(0.20, 0.42, 0.30, 0.95))
		_button("Hepsini sat", _trade.bind("sell", "balik", 999), fish_row, Color(0.20, 0.36, 0.30, 0.95))
	_button("Demirci: silahları bile (%d altın)" % int(manager.call("sharpen_price")), func() -> void:
		_note = str(manager.call("buy", "sharpen"))
		_render())
	_text(_note if _note != "" else "İpucu: bir köyde ucuz olan başka köyde pahalıdır.", 13)
	_button("Kapat", close, null, Color(0.32, 0.16, 0.14, 0.95))


func _trade(kind: String, crop: String, amount: int) -> void:
	if kind == "sell":
		var total: int = Progress.sell(_village, crop, amount)
		_note = "+%d altın" % total if total > 0 else "Satacak ürün yok."
	else:
		_note = "Alındı." if Progress.buy(_village, crop) else "Altın, tezgâh ya da çanta yetmiyor."
	if _note != "Satacak ürün yok.":
		Sfx.play("altin")
	_render()


func _page_talk() -> void:
	_text(_speaker, 22, Color(1.0, 0.85, 0.45))
	_text(str(_lines[_line]), 18)
	_button("Devam" if _line < _lines.size() - 1 else "Tamam", func() -> void:
		_line += 1
		if _line >= _lines.size():
			close()
		else:
			_render(), null, Color(0.20, 0.42, 0.34, 0.95))


func _page_planting() -> void:
	_text("Ne ekeceksin?", 22, Color(1.0, 0.88, 0.55))
	for crop: String in Progress.CROPS:
		var c: Dictionary = Progress.CROPS[crop]
		_button("%s — tohum %d altın, %d sn, %d ürün" % [c["name"], c["seed"], int(c["grow"]), c["yield"]], func() -> void:
			if bool(_plot.call("plant", crop)):
				Sfx.play("toprak", -10.0)
				close()
			else:
				_note = "Tohum için altın yetmiyor."
				_render(), null, Color(0.28, 0.38, 0.20, 0.95))
	if _note != "":
		_text(_note, 13)
	_button("Vazgeç", close, null, Color(0.32, 0.16, 0.14, 0.95))
