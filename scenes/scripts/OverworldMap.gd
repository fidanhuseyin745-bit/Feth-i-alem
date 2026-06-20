extends Node2D
## Bozkır Destanı — Orta Asya Açık Dünya Haritası
## Gerçek mobil kontroller: Virtual Joystick + Pinch Zoom + Tap-to-Select
## Oba yükseltme · Düşman akını · Rastgele olaylar · Minimap

const MAP_W   := 900.0
const MAP_H   := 700.0
const OBA_R   := 14.0
const BTRIG   := 34.0
const PLR_SPD := 105.0
const JOY_R   := 62.0
const JOY_KR  := 26.0
const MINI_W  := 118.0
const MINI_H  := 82.0

@onready var cam      : Camera2D    = $Camera2D
@onready var parcalar : Node2D      = $Parties
@onready var hud      : CanvasLayer = $HUD

var plr_lbl      : Label      = null
var yaratik_lbls : Dictionary = {}

var lbl_altin   : Label = null
var lbl_savascı : Label = null
var lbl_yiyecek : Label = null
var lbl_moral   : Label = null
var lbl_gun     : Label = null
var lbl_seviye  : Label = null

var bot_panel  : PanelContainer = null
var bot_title  : Label = null
var bot_info   : Label = null
var btn_savas  : Button = null
var btn_gir    : Button = null
var btn_asker  : Button = null
var btn_konus  : Button = null
var btn_yuksel : Button = null

var olay_panel  : PanelContainer = null
var olay_label  : Label = null

var move_target    : Variant = null
var is_moving      := false
var nearby_hostile := ""
var nearby_dost    := ""
var nearby_oba     := ""
var sel_oba_id     := ""

# Düşman akın zamanlayıcısı
var raid_timer    := 0.0
const RAID_INTERVAL := 25.0

# Olay gösterim zamanlayıcısı
var olay_timer    := 0.0
const OLAY_SURE   := 3.5

# ── Touch & Joystick ─────────────────────────────────────────────────────────
var touches      : Dictionary = {}
var joy_active    := false
var joy_touch_idx := -1
var joy_origin    := Vector2.ZERO
var joy_knob_off  := Vector2.ZERO
var joy_dir       := Vector2.ZERO

var pinch_active  := false
var pinch_idx0    := -1
var pinch_idx1    := -1
var pinch_dist0   := 0.0
var pinch_zoom0   := Vector2.ONE

var tap_idx   := -1
var tap_start := Vector2.ZERO
var tap_moved := false

var cam_drag    := false
var drag_origin := Vector2.ZERO
var cam_origin  := Vector2.ZERO

# ── Sahne başlangıcı ─────────────────────────────────────────────────────────
func _ready() -> void:
	var baslangic : Vector2 = GameManager.player["world_pos"]
	cam.position = baslangic
	cam.zoom     = Vector2(1.8, 1.8)
	_oba_etiketleri_olustur()
	_oyuncu_etiketi_olustur()
	_yaratik_etiketleri_yenile()
	_hud_kur()
	if not GameManager.battle_result.is_empty():
		_savas_sonucu_uygula()

func _process(delta: float) -> void:
	_gun_tik(delta)
	_raid_tik(delta)
	_olay_tik(delta)
	_joystick_hareket(delta)
	_oyuncu_hareket(delta)
	_yaratik_hareket(delta)
	_yakinlik_kontrol()
	_otomatik_panel()
	_hud_guncelle()
	queue_redraw()

# ── Gün döngüsü ──────────────────────────────────────────────────────────────
func _gun_tik(delta: float) -> void:
	GameManager.gun_timer += delta
	if GameManager.gun_timer >= GameManager.GUN_DUR:
		GameManager.gun_timer = 0.0
		GameManager.gun += 1
		var gelir := GameManager.gelir_topla()
		GameManager.player["yiyecek"] = GameManager.maxi(0, int(GameManager.player["yiyecek"]) - 15)
		var olay := GameManager.rastgele_olay()
		var mesaj := "🌅 Gün %d — +%d altın" % [GameManager.gun, gelir]
		if not olay.is_empty():
			mesaj += "\n" + olay["mesaj"]
		_toast(mesaj, 3.5)
		_yaratiklar_guclendir()

func _yaratiklar_guclendir() -> void:
	for y : Dictionary in GameManager.yaratiklar:
		if y["hostile"]:
			y["guc"] = int(float(int(y["guc"])) * 1.04)
			y["speed"] = minf(float(y["speed"]) * 1.015, 60.0)

# ── Akın döngüsü ─────────────────────────────────────────────────────────────
func _raid_tik(delta: float) -> void:
	raid_timer += delta
	var aralik := maxf(8.0, RAID_INTERVAL - float(GameManager.gun) * 0.3)
	if raid_timer >= aralik:
		raid_timer = 0.0
		var sonuc := GameManager.dusman_akini()
		if not sonuc.is_empty():
			_toast("⚔ %s %s'ya saldırdı! -%d" % [
				sonuc["raider_adi"], sonuc["oba_adi"], sonuc["hasar"]], 3.0)

# ── Olay zamanlayıcısı ────────────────────────────────────────────────────────
func _olay_tik(delta: float) -> void:
	if olay_timer > 0.0:
		olay_timer -= delta
		if olay_timer <= 0.0 and olay_panel != null:
			olay_panel.visible = false

# ── Joystick hareketi ─────────────────────────────────────────────────────────
func _joystick_hareket(delta: float) -> void:
	if not joy_active or joy_dir.length() < 0.08:
		return
	move_target = null
	is_moving   = false
	var pp : Vector2 = GameManager.player["world_pos"]
	var np := (pp + joy_dir * PLR_SPD * delta).clamp(Vector2.ZERO, Vector2(MAP_W, MAP_H))
	GameManager.player["world_pos"] = np
	if plr_lbl:
		plr_lbl.position = np - Vector2(10.0, 12.0)
	cam.position = cam.position.lerp(np, delta * 3.2).clamp(Vector2.ZERO, Vector2(MAP_W, MAP_H))

# ── Tap-to-move hareketi ──────────────────────────────────────────────────────
func _oyuncu_hareket(delta: float) -> void:
	if not is_moving or move_target == null:
		return
	var pp : Vector2 = GameManager.player["world_pos"]
	var tp : Vector2 = move_target
	if pp.distance_to(tp) < 3.0:
		GameManager.player["world_pos"] = tp
		is_moving   = false
		move_target = null
	else:
		GameManager.player["world_pos"] = pp.move_toward(tp, PLR_SPD * delta)
	var cur : Vector2 = GameManager.player["world_pos"]
	if plr_lbl:
		plr_lbl.position = cur - Vector2(10.0, 12.0)
	cam.position = cam.position.lerp(cur, delta * 2.5).clamp(
		Vector2.ZERO, Vector2(MAP_W, MAP_H))

# ── Yaratık hareketi ──────────────────────────────────────────────────────────
func _yaratik_hareket(delta: float) -> void:
	var pp : Vector2 = GameManager.player["world_pos"]
	for y : Dictionary in GameManager.yaratiklar:
		if not yaratik_lbls.has(y["id"]):
			continue
		if not y["hostile"]:
			continue
		var cur    : Vector2 = y["pos"]
		var dist_p := cur.distance_to(pp)
		var hedef  : Vector2
		if dist_p < 180.0 and dist_p > BTRIG + 4.0:
			hedef = pp
		else:
			var patrol : Array = y["patrol"]
			var pidx   : int   = y["patrol_idx"]
			hedef = patrol[pidx]
			if cur.distance_to(hedef) < 4.0:
				y["patrol_idx"] = (pidx + 1) % patrol.size()
		var spd : float = y["speed"]
		y["pos"] = cur.move_toward(hedef, spd * delta)
		var lbl : Label = yaratik_lbls[y["id"]]
		lbl.position = Vector2(y["pos"]) - Vector2(10.0, 10.0)

# ── Yakınlık kontrolü ─────────────────────────────────────────────────────────
func _yakinlik_kontrol() -> void:
	var pp : Vector2 = GameManager.player["world_pos"]
	nearby_hostile = ""
	nearby_dost    = ""
	nearby_oba     = ""
	for y : Dictionary in GameManager.yaratiklar:
		var ypos : Vector2 = y["pos"]
		if pp.distance_to(ypos) < BTRIG:
			if y["hostile"]:
				nearby_hostile = y["id"]
			else:
				nearby_dost = y["id"]
			return
	for oid : String in GameManager.obalar:
		var opos : Vector2 = GameManager.obalar[oid]["pos"]
		if pp.distance_to(opos) < OBA_R * 3.5:
			nearby_oba = oid
			return

func _otomatik_panel() -> void:
	if bot_panel == null:
		return
	if not nearby_hostile.is_empty() and not bot_panel.visible:
		_hostile_panel_ac(nearby_hostile)

# ── Touch + Desktop giriş ────────────────────────────────────────────────────
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var idx : int     = event.index
		var pos : Vector2 = event.position
		if event.pressed:
			touches[idx] = pos
			_on_touch_down(idx, pos)
		else:
			_on_touch_up(idx, pos)
			touches.erase(idx)
	elif event is InputEventScreenDrag:
		var idx : int     = event.index
		var pos : Vector2 = event.position
		touches[idx] = pos
		_on_touch_move(idx, pos)
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					cam_drag    = true
					drag_origin = event.position
					cam_origin  = cam.position
				else:
					cam_drag = false
					if (event.position - drag_origin).length() < 8.0:
						_dokunu_isle(_ekran_to_dunya(event.position))
			MOUSE_BUTTON_WHEEL_UP:
				cam.zoom = (cam.zoom * 1.12).clamp(Vector2(0.5, 0.5), Vector2(5.0, 5.0))
			MOUSE_BUTTON_WHEEL_DOWN:
				cam.zoom = (cam.zoom * 0.88).clamp(Vector2(0.5, 0.5), Vector2(5.0, 5.0))
	elif event is InputEventMouseMotion and cam_drag:
		var d := event.position - drag_origin
		cam.position = (cam_origin - d / cam.zoom.x).clamp(
			Vector2.ZERO, Vector2(MAP_W, MAP_H))

func _on_touch_down(idx: int, pos: Vector2) -> void:
	var vp := get_viewport_rect().size
	if touches.size() >= 2:
		if not pinch_active and touches.size() == 2:
			var keys := touches.keys()
			pinch_idx0  = keys[0]
			pinch_idx1  = keys[1]
			pinch_dist0 = touches[pinch_idx0].distance_to(touches[pinch_idx1])
			pinch_zoom0 = cam.zoom
			pinch_active = true
		return
	if pos.x < vp.x * 0.42:
		joy_active    = true
		joy_touch_idx = idx
		joy_origin    = pos
		joy_knob_off  = Vector2.ZERO
		joy_dir       = Vector2.ZERO
	else:
		tap_idx   = idx
		tap_start = pos
		tap_moved = false

func _on_touch_move(idx: int, pos: Vector2) -> void:
	if pinch_active and (idx == pinch_idx0 or idx == pinch_idx1):
		var p0 : Vector2 = touches.get(pinch_idx0, pos)
		var p1 : Vector2 = touches.get(pinch_idx1, pos)
		var nd := p0.distance_to(p1)
		if pinch_dist0 > 1.0:
			var factor := nd / pinch_dist0
			cam.zoom = (pinch_zoom0 * factor).clamp(Vector2(0.5, 0.5), Vector2(5.0, 5.0))
		return
	if joy_active and idx == joy_touch_idx:
		joy_knob_off = (pos - joy_origin).limit_length(JOY_R)
		joy_dir = joy_knob_off.normalized() if joy_knob_off.length() > 8.0 else Vector2.ZERO
		return
	if idx == tap_idx and (pos - tap_start).length() > 12.0:
		tap_moved = true

func _on_touch_up(idx: int, pos: Vector2) -> void:
	if joy_active and idx == joy_touch_idx:
		joy_active    = false
		joy_knob_off  = Vector2.ZERO
		joy_dir       = Vector2.ZERO
		joy_touch_idx = -1
		return
	if pinch_active and (idx == pinch_idx0 or idx == pinch_idx1):
		pinch_active = false
		pinch_idx0   = -1
		pinch_idx1   = -1
		return
	if idx == tap_idx and not tap_moved:
		_dokunu_isle(_ekran_to_dunya(pos))
		tap_idx = -1

func _ekran_to_dunya(sp: Vector2) -> Vector2:
	return cam.position + (sp - get_viewport_rect().size * 0.5) / cam.zoom.x

func _dokunu_isle(wp: Vector2) -> void:
	for oid : String in GameManager.obalar:
		var opos : Vector2 = GameManager.obalar[oid]["pos"]
		if wp.distance_to(opos) < OBA_R * 3.5:
			_oba_panel_ac(oid)
			return
	for y : Dictionary in GameManager.yaratiklar:
		var ypos : Vector2 = y["pos"]
		if wp.distance_to(ypos) < 30.0:
			if y["hostile"]:
				_hostile_panel_ac(y["id"])
			else:
				_dost_panel_ac(y["id"])
			return
	move_target = wp.clamp(Vector2.ZERO, Vector2(MAP_W, MAP_H))
	is_moving   = true
	if bot_panel != null:
		bot_panel.visible = false
	sel_oba_id     = ""

# ── Paneller ─────────────────────────────────────────────────────────────────
func _oba_panel_ac(oid: String) -> void:
	sel_oba_id = oid
	var oba : Dictionary = GameManager.obalar[oid]
	var sev : int = int(oba["seviye"])
	var saglik_pct : int = int(100.0 * float(int(oba["saglik"])) / float(int(oba["max_saglik"])))
	bot_title.text = oba["ikon"] + " " + oba["name"] + " (Sv.%d)" % sev
	bot_info.text  = (
		"Savaşçı: %d  Gelir: %d altın/gün\n" % [int(oba["savascı"]), int(oba["gelir"])] +
		"Sağlık: %d%%  " % saglik_pct +
		("Yükseltmek: %d 🪙" % GameManager.OBA_YUKSELME_MALIYETI[sev] if sev < 3 else "★ MAKSİMUM")
	)
	btn_savas.visible  = false
	btn_gir.visible    = true
	btn_asker.visible  = true
	btn_konus.visible  = false
	btn_yuksel.visible = (sev < 3)
	bot_panel.visible  = true
	move_target = oba["pos"]
	is_moving   = true

func _hostile_panel_ac(yid: String) -> void:
	var y : Dictionary = GameManager.yaratik_bul(yid)
	if y.is_empty():
		return
	nearby_hostile = yid
	bot_title.text = "💀 " + y["name"]
	bot_info.text  = (
		y["aciklama"] + "\n" +
		"Güç: %d  XP: %d  (Gün: %d)" % [int(y["guc"]), int(y.get("exp_odul", 0)), GameManager.gun]
	)
	btn_savas.visible  = true
	btn_gir.visible    = false
	btn_asker.visible  = false
	btn_konus.visible  = false
	btn_yuksel.visible = false
	bot_panel.visible  = true

func _dost_panel_ac(yid: String) -> void:
	var y : Dictionary = GameManager.yaratik_bul(yid)
	if y.is_empty():
		return
	nearby_dost = yid
	var b : Dictionary = y.get("bereket", {})
	var bereket_str := ""
	if b.has("savascı"): bereket_str += "+%d savaşçı " % int(b["savascı"])
	if b.has("altin"):   bereket_str += "+%d altın "   % int(b["altin"])
	if b.has("yiyecek"): bereket_str += "+%d yiyecek " % int(b["yiyecek"])
	if b.has("moral"):   bereket_str += "+%d moral "   % int(b["moral"])
	bot_title.text = "✨ " + y["name"]
	bot_info.text  = y["aciklama"] + "\nBereket: " + bereket_str.strip_edges() + "\n+%d XP" % int(y.get("exp_odul", 0))
	btn_savas.visible  = false
	btn_gir.visible    = false
	btn_asker.visible  = false
	btn_konus.visible  = true
	btn_yuksel.visible = false
	bot_panel.visible  = true
	move_target = y["pos"]
	is_moving   = true

func _panel_kapat() -> void:
	if bot_panel:
		bot_panel.visible = false
	sel_oba_id     = ""
	nearby_hostile = ""
	nearby_dost    = ""

# ── Savaş ────────────────────────────────────────────────────────────────────
func _saldir() -> void:
	if nearby_hostile.is_empty():
		return
	var y : Dictionary = GameManager.yaratik_bul(nearby_hostile)
	if y.is_empty():
		return
	GameManager.pending_battle = {
		"enemy_id":      y["id"],
		"enemy_name":    y["name"],
		"enemy_faction": y["tur"],
		"enemy_troops":  int(y["guc"]),
		"is_city":       false,
	}
	GameManager.battle_result = {}
	get_tree().change_scene_to_file("res://scenes/BattleScene.tscn")

func _savas_sonucu_uygula() -> void:
	var res : Dictionary = GameManager.battle_result
	var pb  : Dictionary = GameManager.pending_battle
	if res.get("won", false):
		var altin := int(res.get("gold_gained", 100))
		var seviye_mesaj := res.get("seviye_mesaj", "")
		_yaratik_etiketleri_yenile()
		if pb.get("enemy_id", "") == "ejderha":
			GameManager.battle_result  = {}
			GameManager.pending_battle = {}
			_zafer_ekrani()
			return
		var mesaj := "⚔ Zafer! +%d altın" % altin
		if not seviye_mesaj.is_empty():
			mesaj += "\n" + seviye_mesaj
		_toast(mesaj, 3.0)
	else:
		_toast("💀 Yenilgi! Obaya çekildik.", 2.5)
		GameManager.player["world_pos"] = GameManager.en_yakin_oba()
		var geri : Vector2 = GameManager.player["world_pos"]
		if plr_lbl:
			plr_lbl.position = geri - Vector2(10.0, 12.0)
		cam.position = geri
	GameManager.battle_result  = {}
	GameManager.pending_battle = {}
	queue_redraw()

# ── Oba eylemleri ─────────────────────────────────────────────────────────────
func _oba_gir() -> void:
	if sel_oba_id.is_empty():
		return
	var oba := GameManager.obalar[sel_oba_id]
	GameManager.player["yiyecek"] = int(GameManager.player["yiyecek"]) + 100
	GameManager.player["moral"]   = GameManager.mini(100, int(GameManager.player["moral"]) + 10)
	# Oba'nın askerlerinden güç al
	if int(oba["saglik"]) > 30:
		GameManager.player["savascı"] = int(GameManager.player["savascı"]) + int(int(oba["savascı"]) / 10)
		_toast("🏕 Obada dinlendin. +100 yiyecek, +10 moral, +" + str(int(oba["savascı"]) / 10) + " asker", 2.5)
	else:
		_toast("🏕 Hasar görmüş oba. +100 yiyecek, +10 moral", 2.5)
	_panel_kapat()

func _asker_al() -> void:
	if sel_oba_id.is_empty():
		return
	var maliyet := 80
	if GameManager.altin_harca(maliyet):
		GameManager.player["savascı"] = int(GameManager.player["savascı"]) + 30
		GameManager.player["at"]      = int(GameManager.player["at"])      + 5
		_toast("🪖 30 savaşçı, 5 at katıldı! -%d altın" % maliyet, 2.5)
	else:
		_toast("Altın yetmez! (%d gerek)" % maliyet, 2.0)
	_panel_kapat()

func _konus() -> void:
	if nearby_dost.is_empty():
		return
	var mesaj := GameManager.bereket_ver(nearby_dost)
	_toast("✨ " + mesaj, 2.5)
	_yaratik_etiketleri_yenile()
	_panel_kapat()

func _oba_yukselт_btn() -> void:
	if sel_oba_id.is_empty():
		return
	var sonuc := GameManager.oba_yukselт(sel_oba_id)
	_toast(sonuc, 3.0)
	_panel_kapat()
	_oba_etiketleri_yenile()

# ── Zafer ekranı ─────────────────────────────────────────────────────────────
func _zafer_ekrani() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.04, 0.02, 0.00, 0.94)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(overlay)
	var lbl := Label.new()
	lbl.text = (
		"🐺 BOZKIR ÖZGÜRLÜĞE KAVUŞTU! 🐺\n\n" +
		"Ejderha yenildi!\n\n" +
		"Alper Bey Seviye %d olarak\n" % GameManager.player_seviye +
		"Orta Asya'nın büyük hakimi oldu.\n" +
		"Tüm Türk boyları tek bayrak altında toplandı.\n\n" +
		"☽ BOZKIR DESTANI TAMAMLANDI! ☽"
	)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.10))
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_bottom = -100.0
	overlay.add_child(lbl)
	var btn := Button.new()
	btn.text = "Ana Menü"
	btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	btn.offset_top    = -72.0
	btn.offset_bottom = -14.0
	btn.offset_left   = -120.0
	btn.offset_right  =  120.0
	btn.add_theme_stylebox_override("normal", _flat_style(Color(0.82, 0.62, 0.05), 10))
	btn.add_theme_color_override("font_color", Color(0.05, 0.03, 0.01))
	btn.add_theme_font_size_override("font_size", 20)
	btn.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn"))
	overlay.add_child(btn)

# ── Etiketler ─────────────────────────────────────────────────────────────────
func _oba_etiketleri_olustur() -> void:
	for n in parcalar.get_children():
		if n.name.begins_with("ObaLbl_"):
			n.queue_free()
	for oid : String in GameManager.obalar:
		var oba  := GameManager.obalar[oid]
		var opos : Vector2 = oba["pos"]
		var lbl  := Label.new()
		lbl.name = "ObaLbl_" + oid
		var sev_str := " ★" if int(oba["seviye"]) > 1 else ""
		lbl.text = oba["name"] + sev_str
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.55, 0.92))
		lbl.position = opos + Vector2(-float(str(oba["name"]).length()) * 3.2, OBA_R + 6.0)
		parcalar.add_child(lbl)

func _oba_etiketleri_yenile() -> void:
	_oba_etiketleri_olustur()

func _oyuncu_etiketi_olustur() -> void:
	if plr_lbl and is_instance_valid(plr_lbl):
		plr_lbl.queue_free()
	plr_lbl = Label.new()
	plr_lbl.text = "🐎"
	plr_lbl.add_theme_font_size_override("font_size", 22)
	var baslangic : Vector2 = GameManager.player["world_pos"]
	plr_lbl.position = baslangic - Vector2(10.0, 12.0)
	parcalar.add_child(plr_lbl)

func _yaratik_etiketleri_yenile() -> void:
	for n in yaratik_lbls.values():
		if is_instance_valid(n):
			n.queue_free()
	yaratik_lbls.clear()
	for y : Dictionary in GameManager.yaratiklar:
		var lbl := Label.new()
		lbl.text = "☠" if y["hostile"] else "✦"
		var renk : Color = GameManager.tur_color.get(y["tur"], Color.WHITE)
		lbl.add_theme_font_size_override("font_size", 20)
		lbl.add_theme_color_override("font_color", renk)
		var ypos : Vector2 = y["pos"]
		lbl.position = ypos - Vector2(10.0, 10.0)
		parcalar.add_child(lbl)
		yaratik_lbls[y["id"]] = lbl

# ── Ana çizim ─────────────────────────────────────────────────────────────────
func _draw() -> void:
	_draw_terrain()
	_draw_yollar()
	_draw_obalar()
	_draw_yaratiklar()
	_draw_oyuncu()
	_draw_minimap()
	_draw_joystick()

# ── Arazi çizimi ─────────────────────────────────────────────────────────────
func _draw_terrain() -> void:
	draw_rect(Rect2(0, 0, MAP_W, MAP_H), Color(0.67, 0.59, 0.27))

	# Kuzey çimen
	draw_rect(Rect2(0, 0, MAP_W, 178.0), Color(0.47, 0.57, 0.21))
	draw_rect(Rect2(0, 155, 330, 118.0), Color(0.49, 0.59, 0.23))

	# Orta yeşil yamalar
	draw_colored_polygon(PackedVector2Array([
		Vector2(120,288), Vector2(195,276), Vector2(215,335), Vector2(145,345),
	]), Color(0.54, 0.62, 0.24, 0.68))
	draw_colored_polygon(PackedVector2Array([
		Vector2(385,198), Vector2(460,188), Vector2(468,245), Vector2(392,252),
	]), Color(0.51, 0.60, 0.22, 0.63))

	# Kum çölü — alt sağ
	draw_colored_polygon(PackedVector2Array([
		Vector2(510,428), Vector2(900,375), Vector2(900,700), Vector2(472,700),
	]), Color(0.84, 0.74, 0.37))
	draw_colored_polygon(PackedVector2Array([
		Vector2(348,518), Vector2(532,488), Vector2(514,622), Vector2(318,642),
	]), Color(0.81, 0.71, 0.35))

	# Seyhun ırmağı
	draw_colored_polygon(PackedVector2Array([
		Vector2(0,326), Vector2(900,293), Vector2(900,314), Vector2(0,346),
	]), Color(0.18, 0.42, 0.72, 0.72))
	draw_line(Vector2(0,327), Vector2(900,294), Color(0.55, 0.78, 0.92, 0.30), 1.5)

	# Ceyhun ırmağı
	draw_colored_polygon(PackedVector2Array([
		Vector2(0,496), Vector2(625,468), Vector2(625,486), Vector2(0,514),
	]), Color(0.18, 0.42, 0.72, 0.60))
	draw_line(Vector2(0,497), Vector2(625,469), Color(0.55, 0.78, 0.92, 0.25), 1.2)

	# Vahaları
	_draw_vaha(Vector2(698, 558), 18)
	_draw_vaha(Vector2(822, 492), 14)
	_draw_vaha(Vector2(760, 630), 12)

	# Ormanlar
	for c in [Vector2(44,198), Vector2(98,213), Vector2(294,128),
			  Vector2(342,115), Vector2(518,153), Vector2(572,138)]:
		_draw_orman(c)

	# Altay dağları
	for pt in [Vector2(40,80), Vector2(80,55), Vector2(120,72),
			   Vector2(160,48), Vector2(200,68), Vector2(240,52), Vector2(280,70)]:
		_draw_dag(pt, 28, 36)

	# Tanrı dağları
	for pt in [Vector2(620,90), Vector2(665,65), Vector2(710,78),
			   Vector2(755,52), Vector2(800,70), Vector2(845,55)]:
		_draw_dag(pt, 26, 34)

	# Kum tepecikleri
	for i in range(7):
		var px := 595.0 + float(i) * 42.0
		var py := 498.0 + float((i * 7) % 6) * 17.0
		draw_arc(Vector2(px, py), 13.0, PI, TAU, 12, Color(0.77, 0.67, 0.29, 0.42), 2.0)

func _draw_vaha(center: Vector2, r: float) -> void:
	draw_circle(center, r, Color(0.29, 0.54, 0.24, 0.75))
	draw_circle(center, r * 0.55, Color(0.18, 0.40, 0.70, 0.60))

func _draw_orman(center: Vector2) -> void:
	draw_circle(center,               12.0, Color(0.24, 0.49, 0.17, 0.58))
	draw_circle(center + Vector2( 8,  5),  9.0, Color(0.27, 0.51, 0.19, 0.53))
	draw_circle(center + Vector2(-7,  6),  8.0, Color(0.21, 0.45, 0.15, 0.53))

func _draw_dag(peak: Vector2, hw: float, h: float) -> void:
	draw_colored_polygon(PackedVector2Array([
		peak + Vector2(-hw, 0), peak + Vector2(0, -h), peak + Vector2(hw, 0),
	]), Color(0.44, 0.39, 0.31))
	var sh := h * 0.38
	draw_colored_polygon(PackedVector2Array([
		peak + Vector2(-hw * 0.38, -h + sh),
		peak + Vector2(0, -h),
		peak + Vector2( hw * 0.38, -h + sh),
	]), Color(0.88, 0.88, 0.92))

func _draw_yollar() -> void:
	var yollar : Array[Array] = [
		["ana_oba","oguz"], ["oguz","kipcak"], ["kipcak","karluk"],
		["karluk","uygur"], ["ana_oba","kirgiz"], ["oguz","uygur"],
	]
	for r in yollar:
		var o1 = GameManager.obalar.get(r[0])
		var o2 = GameManager.obalar.get(r[1])
		if o1 and o2:
			draw_dashed_line(o1["pos"], o2["pos"], Color(0.75, 0.55, 0.22, 0.48), 1.8, 10.0)

func _draw_obalar() -> void:
	for oid : String in GameManager.obalar:
		var oba  := GameManager.obalar[oid]
		var pos  : Vector2 = oba["pos"]
		var sev  : int = int(oba["seviye"])
		var saglik_oran := float(int(oba["saglik"])) / float(int(oba["max_saglik"]))
		var renk := Color(0.92, 0.75, 0.12) if saglik_oran > 0.5 else Color(0.90, 0.40, 0.10)

		draw_circle(pos, OBA_R + 8.0, Color(renk.r, renk.g, renk.b, 0.15))
		draw_circle(pos, OBA_R, renk)
		draw_arc(pos, OBA_R, 0.0, TAU, 22, Color(1.0, 1.0, 0.8, 0.55), 1.5)

		# Seviye yıldızları
		for i in range(sev - 1):
			var star_pos := pos + Vector2(float(i) * 8.0 - 4.0, -(OBA_R + 12.0))
			draw_circle(star_pos, 3.5, Color(1.0, 0.90, 0.15))

		# Sağlık çubuğu
		var bar_w := OBA_R * 2.2
		var bar_x := pos.x - bar_w * 0.5
		var bar_y := pos.y + OBA_R + 5.0
		draw_rect(Rect2(bar_x, bar_y, bar_w, 3.5), Color(0.3, 0.1, 0.05))
		draw_rect(Rect2(bar_x, bar_y, bar_w * saglik_oran, 3.5), Color(0.2, 0.85, 0.25))

func _draw_yaratiklar() -> void:
	for y : Dictionary in GameManager.yaratiklar:
		var ypos : Vector2 = y["pos"]
		var renk : Color   = GameManager.tur_color.get(y["tur"], Color.RED)
		if y["hostile"]:
			draw_circle(ypos, 14.0, Color(renk.r, renk.g, renk.b, 0.20))
			draw_arc(ypos, 14.0, 0.0, TAU, 18, Color(renk.r, renk.g, renk.b, 0.88), 1.8)
		else:
			draw_circle(ypos, 18.0, Color(renk.r, renk.g, renk.b, 0.12))
			draw_circle(ypos, 12.0, Color(renk.r, renk.g, renk.b, 0.30))
			draw_arc(ypos, 12.0, 0.0, TAU, 16, Color(renk.r, renk.g, renk.b, 0.92), 2.2)

func _draw_oyuncu() -> void:
	var pp : Vector2 = GameManager.player["world_pos"]
	draw_circle(pp, 20.0, Color(1.0, 0.85, 0.10, 0.18))
	draw_circle(pp, 10.0, Color(1.0, 0.85, 0.10, 0.55))
	draw_arc(pp, 15.0, 0.0, TAU, 22, Color(1.0, 0.85, 0.10, 0.95), 2.2)

# ── Minimap ──────────────────────────────────────────────────────────────────
func _draw_minimap() -> void:
	var vp   := get_viewport_rect().size
	var zoom := cam.zoom.x
	var mw   := MINI_W / zoom
	var mh   := MINI_H / zoom
	var orig := _ekran_to_dunya(Vector2(vp.x - MINI_W - 8.0, 56.0))

	draw_rect(Rect2(orig, Vector2(mw, mh)), Color(0.06, 0.04, 0.01, 0.88))
	draw_rect(Rect2(orig, Vector2(mw, mh)), Color(0.72, 0.55, 0.14, 0.50), false, 1.0 / zoom)

	var sx := mw / MAP_W
	var sy := mh / MAP_H

	# Terrain tints
	draw_rect(Rect2(orig, Vector2(mw, mh * 0.25)), Color(0.47, 0.57, 0.21, 0.65))
	draw_colored_polygon(PackedVector2Array([
		orig + Vector2(mw * 0.57, mh * 0.61),
		orig + Vector2(mw,        mh * 0.54),
		orig + Vector2(mw,        mh),
		orig + Vector2(mw * 0.52, mh),
	]), Color(0.84, 0.74, 0.37, 0.65))

	# Rivers
	draw_line(orig + Vector2(0, mh * 0.46), orig + Vector2(mw, mh * 0.42),
		Color(0.20, 0.44, 0.74, 0.65), 1.2 / zoom)
	draw_line(orig + Vector2(0, mh * 0.72), orig + Vector2(mw * 0.70, mh * 0.68),
		Color(0.20, 0.44, 0.74, 0.50), 0.9 / zoom)

	# Obalar
	for oid : String in GameManager.obalar:
		var opos : Vector2 = GameManager.obalar[oid]["pos"]
		var mp   := orig + Vector2(opos.x * sx, opos.y * sy)
		draw_circle(mp, 2.5 / zoom, Color(0.92, 0.75, 0.12, 0.95))

	# Yaratıklar
	for y : Dictionary in GameManager.yaratiklar:
		var ypos : Vector2 = y["pos"]
		var mp   := orig + Vector2(ypos.x * sx, ypos.y * sy)
		var c    := Color(0.90, 0.18, 0.12) if y["hostile"] else Color(0.90, 0.80, 0.20)
		draw_circle(mp, 1.8 / zoom, c)

	# Oyuncu
	var pp   : Vector2 = GameManager.player["world_pos"]
	var pmp  := orig + Vector2(pp.x * sx, pp.y * sy)
	draw_circle(pmp, 3.2 / zoom, Color(1.0, 0.90, 0.15, 1.0))

	# Görüş çerçevesi
	var fw := (vp.x / zoom) * sx
	var fh := (vp.y / zoom) * sy
	var ftl := orig + Vector2(
		clampf(pp.x * sx - fw * 0.5, 0, mw - fw),
		clampf(pp.y * sy - fh * 0.5, 0, mh - fh)
	)
	draw_rect(Rect2(ftl, Vector2(fw, fh)), Color(1, 1, 1, 0.22), false, 0.7 / zoom)

# ── Joystick çizimi ───────────────────────────────────────────────────────────
func _draw_joystick() -> void:
	var vp   := get_viewport_rect().size
	var zoom := cam.zoom.x
	if not joy_active:
		var hint := _ekran_to_dunya(Vector2(75.0, vp.y - 130.0))
		var r    := JOY_R / zoom
		draw_arc(hint, r, 0.0, TAU, 32, Color(1, 1, 1, 0.10), 1.5 / zoom)
		draw_circle(hint, JOY_KR / zoom, Color(1, 1, 1, 0.07))
		return
	var base_w := _ekran_to_dunya(joy_origin)
	var knob_w := _ekran_to_dunya(joy_origin + joy_knob_off)
	var r      := JOY_R / zoom
	var kr     := JOY_KR / zoom
	draw_circle(base_w, r, Color(0.0, 0.0, 0.0, 0.38))
	draw_arc(base_w, r, 0.0, TAU, 32, Color(1.0, 0.85, 0.15, 0.55), 2.0 / zoom)
	draw_circle(knob_w, kr, Color(1.0, 0.85, 0.10, 0.80))
	draw_arc(knob_w, kr, 0.0, TAU, 20, Color(1.0, 1.0, 0.85, 0.90), 1.5 / zoom)

# ── HUD kurulum ───────────────────────────────────────────────────────────────
func _hud_kur() -> void:
	# Üst stat çubuğu
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", _flat_style(Color(0.07, 0.04, 0.01, 0.94), 0))
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 50.0
	hud.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	top.add_child(hb)
	lbl_altin   = _stat_lbl("🪙 500",   Color(1.00, 0.85, 0.10))
	lbl_savascı = _stat_lbl("⚔ 120",   Color(0.92, 0.60, 0.38))
	lbl_yiyecek = _stat_lbl("🍖 300",   Color(0.72, 0.92, 0.45))
	lbl_moral   = _stat_lbl("💙 85",    Color(0.50, 0.80, 0.95))
	lbl_seviye  = _stat_lbl("Sv.1",     Color(0.92, 0.72, 0.18))
	lbl_gun     = _stat_lbl("Gün 1",    Color(0.68, 0.68, 0.68))
	for l : Label in [lbl_altin, lbl_savascı, lbl_yiyecek, lbl_moral, lbl_seviye, lbl_gun]:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment  = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 12)
		hb.add_child(l)

	# Alt bilgi/eylem paneli
	bot_panel = PanelContainer.new()
	bot_panel.add_theme_stylebox_override("panel",
		_flat_style(Color(0.06, 0.04, 0.01, 0.95), 12, Color(0.85, 0.65, 0.12, 0.40), 1))
	bot_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_panel.offset_left   =  8.0
	bot_panel.offset_right  = -8.0
	bot_panel.offset_top    = -198.0
	bot_panel.offset_bottom =  -6.0
	bot_panel.visible = false
	hud.add_child(bot_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	bot_panel.add_child(vb)

	bot_title = Label.new()
	bot_title.add_theme_font_size_override("font_size", 17)
	bot_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.12))
	vb.add_child(bot_title)

	bot_info = Label.new()
	bot_info.add_theme_font_size_override("font_size", 12)
	bot_info.add_theme_color_override("font_color", Color(0.88, 0.78, 0.55))
	bot_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(bot_info)

	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 5)
	vb.add_child(br)

	btn_savas  = _hud_btn("⚔ Savaş!",    Color(0.68, 0.08, 0.08), _saldir)
	btn_gir    = _hud_btn("🏕 Dinlen",    Color(0.10, 0.42, 0.20), _oba_gir)
	btn_asker  = _hud_btn("🪖 Asker Al",  Color(0.10, 0.35, 0.65), _asker_al)
	btn_konus  = _hud_btn("✨ Bereket",   Color(0.72, 0.60, 0.05), _konus)
	btn_yuksel = _hud_btn("⬆ Yükselt",   Color(0.45, 0.20, 0.65), _oba_yukselт_btn)
	var btn_x  := _hud_btn("✕",           Color(0.22, 0.22, 0.22), _panel_kapat)

	for b : Button in [btn_savas, btn_gir, btn_asker, btn_konus, btn_yuksel, btn_x]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size   = Vector2(0, 52)
		br.add_child(b)

func _hud_guncelle() -> void:
	if lbl_altin:
		lbl_altin.text   = "🪙 %d" % int(GameManager.player["altin"])
	if lbl_savascı:
		lbl_savascı.text = "⚔ %d" % int(GameManager.player["savascı"])
	if lbl_yiyecek:
		lbl_yiyecek.text = "🍖 %d" % int(GameManager.player["yiyecek"])
	if lbl_moral:
		lbl_moral.text   = "💙 %d" % int(GameManager.player["moral"])
	if lbl_seviye:
		var exp_bar := int(100.0 * float(GameManager.player_exp) / float(GameManager.exp_gereken))
		lbl_seviye.text = "Sv.%d (%d%%)" % [GameManager.player_seviye, exp_bar]
	if lbl_gun:
		lbl_gun.text = "Gün %d" % GameManager.gun

# ── Yardımcı UI ──────────────────────────────────────────────────────────────
func _stat_lbl(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", color)
	return l

func _hud_btn(text: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_stylebox_override("normal",  _flat_style(color, 8))
	b.add_theme_stylebox_override("hover",   _flat_style(color.lightened(0.18), 8))
	b.add_theme_stylebox_override("pressed", _flat_style(color.darkened(0.18), 8))
	b.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(cb)
	return b

func _flat_style(bg: Color, radius: int = 8,
		border_color: Color = Color.TRANSPARENT, border_w: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color                  = bg
	s.corner_radius_top_left    = radius
	s.corner_radius_top_right   = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.border_color       = border_color
	s.border_width_top    = border_w
	s.border_width_bottom = border_w
	s.border_width_left   = border_w
	s.border_width_right  = border_w
	s.content_margin_left   = 7.0
	s.content_margin_right  = 7.0
	s.content_margin_top    = 5.0
	s.content_margin_bottom = 5.0
	return s

func _toast(msg: String, sure: float = 2.5) -> void:
	var lbl := Label.new()
	lbl.text = msg
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.40))
	lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lbl.offset_top   =  55.0
	lbl.offset_left  = -210.0
	lbl.offset_right =  210.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.75)
	sb.set_corner_radius_all(6)
	lbl.add_theme_stylebox_override("normal", sb)
	hud.add_child(lbl)
	var tw := create_tween()
	tw.tween_interval(sure)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.6)
	tw.tween_callback(lbl.queue_free)
