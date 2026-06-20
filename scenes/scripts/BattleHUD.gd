extends Control
## BattleHUD — Bannerlord tarzı mobil savaş arayüzü
## Tüm düğümler kodla oluşturulur, .tscn'e bağımlılık yoktur.

signal command_issued(faction: String, command: int)
signal formation_changed(faction: String, formation: int)
signal back_to_map()

## WarManager referansı
var _wm: Node = null

## UI referansları
var _ott_count:   Label
var _byz_count:   Label
var _ott_morale:  ProgressBar
var _byz_morale:  ProgressBar
var _msg_label:   Label
var _result_panel: PanelContainer
var _result_title: Label
var _result_body:  Label

var _msg_alpha: float = 0.0
var _msg_timer: float = 0.0

## Renk sabitleri
const C_OTTOMAN   := Color(0.90, 0.72, 0.10)
const C_BYZANTINE := Color(0.28, 0.52, 0.92)
const C_DARK      := Color(0.04, 0.03, 0.01, 0.85)
const C_BTN_RED   := Color(0.75, 0.15, 0.10)
const C_BTN_BLUE  := Color(0.12, 0.30, 0.65)
const C_BTN_GREEN := Color(0.15, 0.55, 0.22)
const C_TEXT      := Color(1.0, 0.95, 0.80)

# ── Kurulum ───────────────────────────────────────────────────────────────────
func _ready() -> void:
        _build_ui()

func connect_war_manager(wm: Node) -> void:
        _wm = wm
        wm.battle_message.connect(_show_message)
        wm.battle_ended.connect(_on_battle_ended)
        wm.morale_changed.connect(_on_morale_changed)

# ── UI oluşturma ──────────────────────────────────────────────────────────────
func _build_ui() -> void:
        set_anchors_and_offsets_preset(PRESET_FULL_RECT)

        ## ── Üst bilgi çubuğu ───────────────────────────────────────
        var top := _panel(self, Rect2(0, 0, 0, 0))
        top.set_anchor_and_offset(SIDE_LEFT,   0.0,  0)
        top.set_anchor_and_offset(SIDE_TOP,    0.0,  0)
        top.set_anchor_and_offset(SIDE_RIGHT,  1.0,  0)
        top.set_anchor_and_offset(SIDE_BOTTOM, 0.0, 80)
        top.self_modulate = C_DARK

        var top_row := HBoxContainer.new()
        top_row.set_anchor_and_offset(SIDE_LEFT,   0.0, 8)
        top_row.set_anchor_and_offset(SIDE_TOP,    0.0, 8)
        top_row.set_anchor_and_offset(SIDE_RIGHT,  1.0,-8)
        top_row.set_anchor_and_offset(SIDE_BOTTOM, 0.0,72)
        top_row.alignment = BoxContainer.ALIGNMENT_CENTER
        top_row.add_theme_constant_override("separation", 12)
        top.add_child(top_row)

        ## Ottoman bilgisi
        var ott_box := _vbox(top_row)
        _ott_count = _label(ott_box, "⚔ Türk Ordusu: 25", C_OTTOMAN, 16)
        _ott_morale = _morale_bar(ott_box, C_OTTOMAN)

        ## Orta başlık
        _label(_spacer(top_row), "⚔ SAVAŞ ⚔", C_TEXT, 20, true)

        ## Düşman bilgisi
        var byz_box := _vbox(top_row)
        _byz_count  = _label(byz_box, "💀 Düşman: 25", C_BYZANTINE, 16)
        _byz_morale = _morale_bar(byz_box, C_BYZANTINE)

        ## ── Mesaj etiketi (ortada, soluk geçiş) ────────────────────
        _msg_label = Label.new()
        _msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _msg_label.add_theme_font_size_override("font_size", 20)
        _msg_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.2))
        _msg_label.set_anchor_and_offset(SIDE_LEFT,   0.0, 20)
        _msg_label.set_anchor_and_offset(SIDE_TOP,    0.5,-20)
        _msg_label.set_anchor_and_offset(SIDE_RIGHT,  1.0,-20)
        _msg_label.set_anchor_and_offset(SIDE_BOTTOM, 0.5, 20)
        _msg_label.modulate.a = 0.0
        add_child(_msg_label)

        ## ── Alt komuta çubuğu ──────────────────────────────────────
        var bot := _panel(self, Rect2(0,0,0,0))
        bot.set_anchor_and_offset(SIDE_LEFT,   0.0,  0)
        bot.set_anchor_and_offset(SIDE_TOP,    1.0,-130)
        bot.set_anchor_and_offset(SIDE_RIGHT,  1.0,  0)
        bot.set_anchor_and_offset(SIDE_BOTTOM, 1.0,  0)
        bot.self_modulate = C_DARK

        var bot_row := HBoxContainer.new()
        bot_row.set_anchor_and_offset(SIDE_LEFT,   0.0,  8)
        bot_row.set_anchor_and_offset(SIDE_TOP,    0.0,  8)
        bot_row.set_anchor_and_offset(SIDE_RIGHT,  1.0, -8)
        bot_row.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -8)
        bot_row.alignment = BoxContainer.ALIGNMENT_CENTER
        bot_row.add_theme_constant_override("separation", 8)
        bot.add_child(bot_row)

        ## Komuta düğmeleri (Osmanlı komutası)
        _cmd_btn(bot_row, "⚔\nHücum!", C_BTN_RED,   func(): command_issued.emit("ottoman", 0))
        _cmd_btn(bot_row, "🛡\nDur!",   C_BTN_BLUE,  func(): command_issued.emit("ottoman", 1))
        _cmd_btn(bot_row, "↩\nGeri!",  Color(0.4,0.35,0.2), func(): command_issued.emit("ottoman", 2))

        ## Ayraç
        var sep := VSeparator.new()
        sep.custom_minimum_size.x = 2
        bot_row.add_child(sep)

        ## Formasyon düğmeleri
        _cmd_btn(bot_row, "≡\nSaf",   C_BTN_GREEN, func(): formation_changed.emit("ottoman", 0))
        _cmd_btn(bot_row, "△\nKama",  C_BTN_GREEN, func(): formation_changed.emit("ottoman", 2))
        _cmd_btn(bot_row, "⋯\nDağıl", C_BTN_GREEN, func(): formation_changed.emit("ottoman", 3))

        ## ── Zafer/Yenilgi paneli ────────────────────────────────────
        _result_panel = PanelContainer.new()
        _result_panel.set_anchor_and_offset(SIDE_LEFT,   0.5,-240)
        _result_panel.set_anchor_and_offset(SIDE_TOP,    0.5,-160)
        _result_panel.set_anchor_and_offset(SIDE_RIGHT,  0.5, 240)
        _result_panel.set_anchor_and_offset(SIDE_BOTTOM, 0.5, 160)
        _result_panel.hide()
        add_child(_result_panel)

        var res_vbox := VBoxContainer.new()
        res_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
        res_vbox.add_theme_constant_override("separation", 16)
        _result_panel.add_child(res_vbox)

        _result_title = _label(res_vbox, "Zafer!", Color(1.0, 0.85, 0.1), 36, true)
        _result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _result_body  = _label(res_vbox, "", C_TEXT, 18)
        _result_body.horizontal_alignment  = HORIZONTAL_ALIGNMENT_CENTER

        var back_btn := Button.new()
        back_btn.text = "← Haritaya Dön"
        back_btn.custom_minimum_size = Vector2(280, 60)
        back_btn.add_theme_font_size_override("font_size", 20)
        back_btn.pressed.connect(func(): back_to_map.emit())
        res_vbox.add_child(back_btn)

# ── Yardımcı oluşturucular ────────────────────────────────────────────────────
func _panel(parent: Control, _rect: Rect2) -> PanelContainer:
        var p := PanelContainer.new()
        parent.add_child(p)
        return p

func _vbox(parent: Node) -> VBoxContainer:
        var v := VBoxContainer.new()
        v.size_flags_horizontal = SIZE_EXPAND_FILL
        parent.add_child(v)
        return v

func _spacer(parent: Node) -> Control:
        var s := Control.new()
        s.size_flags_horizontal = SIZE_EXPAND_FILL
        parent.add_child(s)
        return s

func _label(parent: Node, text: String, color: Color, size: int, bold: bool = false) -> Label:
        var l := Label.new()
        l.text = text
        l.add_theme_color_override("font_color", color)
        l.add_theme_font_size_override("font_size", size)
        parent.add_child(l)
        return l

func _morale_bar(parent: Node, color: Color) -> ProgressBar:
        var pb := ProgressBar.new()
        pb.min_value = 0; pb.max_value = 100; pb.value = 100
        pb.custom_minimum_size = Vector2(110, 10)
        pb.show_percentage = false
        var fill_style := StyleBoxFlat.new()
        fill_style.bg_color = color
        fill_style.set_corner_radius_all(4)
        pb.add_theme_stylebox_override("fill", fill_style)
        parent.add_child(pb)
        return pb

func _cmd_btn(parent: Node, text: String, color: Color, callback: Callable) -> Button:
        var b := Button.new()
        b.text = text
        b.custom_minimum_size = Vector2(80, 90)
        b.add_theme_font_size_override("font_size", 14)
        b.add_theme_color_override("font_color", Color.WHITE)
        var st := StyleBoxFlat.new()
        st.bg_color = color
        st.set_corner_radius_all(10)
        b.add_theme_stylebox_override("normal", st)
        var st_h := st.duplicate() as StyleBoxFlat
        st_h.bg_color = color.lightened(0.25)
        b.add_theme_stylebox_override("hover",   st_h)
        b.add_theme_stylebox_override("pressed", st_h)
        b.pressed.connect(callback)
        parent.add_child(b)
        return b

# ── Güncelleme ────────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
        if _wm == null:
                return
        _ott_count.text = "⚔ Türk Ordusu: %d"  % _wm.get_alive_count("ottoman")
        _byz_count.text = "💀 Düşman: %d"       % _wm.get_alive_count("byzantine")

        ## Mesaj soluklaşma
        if _msg_timer > 0.0:
                _msg_timer -= delta
        else:
                _msg_label.modulate.a = maxf(0.0, _msg_label.modulate.a - delta * 1.5)

func _show_message(text: String) -> void:
        _msg_label.text = text
        _msg_label.modulate.a = 1.0
        _msg_timer = 3.0

func _on_battle_ended(winner: String) -> void:
        var titles := {"ottoman": "🐺 TÜRK ZAFERİ! ☽", "byzantine": "💀 DÜŞMAN ZAFERİ!"}
        var bodies  := {"ottoman": "Bozkır bizimdir!\nAlper Bey'in ordusu zafer kazandı!", "byzantine": "Geri çekiliyoruz...\nYeniden toplanıp saldıracağız!"}
        _result_title.text = titles.get(winner, "Savaş Bitti")
        _result_body.text  = bodies.get(winner, "")
        _result_panel.show()

func _on_morale_changed(faction: String, value: float) -> void:
        if faction == "ottoman":
                _ott_morale.value = value
        else:
                _byz_morale.value = value
