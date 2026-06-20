extends Node2D

const Utils = preload("res://scenes/scripts/Utils.gd")

@onready var new_game_btn = $UI/MenuContainer/NewGameBtn
@onready var faction_btn  = $UI/MenuContainer/FactionBtn
@onready var history_btn  = $UI/MenuContainer/HistoryBtn

func _ready() -> void:
	new_game_btn.pressed.connect(_yolculuga_basla)
	faction_btn.pressed.connect(_boy_goster)
	history_btn.pressed.connect(_mitoloji_goster)
	_buton_stilleri()

func _buton_stilleri() -> void:
	Utils.apply_button_style(new_game_btn, Color(0.82, 0.62, 0.05), Color(0.05, 0.03, 0.01))
	var ikincil_bg     := Color(0.18, 0.13, 0.05)
	var ikincil_fg     := Color(0.92, 0.80, 0.50)
	var ikincil_border := Color(0.82, 0.62, 0.05, 0.55)
	Utils.apply_button_style(faction_btn, ikincil_bg, ikincil_fg, 10, ikincil_border, 1)
	Utils.apply_button_style(history_btn, ikincil_bg, ikincil_fg, 10, ikincil_border, 1)

func _yolculuga_basla() -> void:
	GameManager.sifirla()
	get_tree().change_scene_to_file("res://scenes/Overworld.tscn")

func _boy_goster() -> void:
	Utils.show_dialog(
		$UI,
		"Türk Boyları",
		"🐺 Oğuzlar — Batı Türklüğünün atası\n🏇 Kıpçaklar — Bozkırın atlı savaşçıları\n🦅 Karluklar — Doğu Türkistan beyleri\n📜 Uygurlar — Yazının ve kültürün mirasçısı\n⛰ Kırgızlar — Altay'ın özgür çocukları\n\nTüm boylar tek bayrak altında toplanacak!\n\nHer obayı ziyaret et, yükselt ve güçlen.\nEjderha'yı yen — Bozkır'ı kurtar!",
		Vector2(440, 400)
	)

func _mitoloji_goster() -> void:
	Utils.show_dialog(
		$UI,
		"Türk Mitolojisi",
		"💀 Tepegöz — Tek gözlü bozkır devi (150 XP)\n🔥 Ejderha — Ana düşman, en güçlü yaratık (1000 XP)\n🐍 Azdaha — Kötülüğün dev yılanı (220 XP)\n🐺 Konakayan — Karanlık kara kurt (100 XP)\n👹 Dev Ata — Kum çölünün devi (300 XP)\n👻 Albastı — Gecelerin kötü ruhu (80 XP)\n\n✨ Bozkurt — Kutsal rehber, güç verir\n🌸 Umay Ana — Koruyucu tanrıça, bolluk verir\n🧙 Ak Sakallı — Ülgen'in bilge elçisi, altın verir\n\nGüçlen · Seviyle · Obaları Yükselt · Zafer Kazan",
		Vector2(460, 520)
	)
