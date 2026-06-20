extends Node3D
## BattleScene — WarManager, BattleCamera ve BattleHUD koordinatörü
## GameManager (Bozkır Destanı) entegrasyonu: XP, seviye, kayıp, ganimet

var _battle_over := false

func _ready() -> void:
	var wm  := $WarManager   as Node
	var cam := $BattleCamera as Node
	var hud := $UI/HUD       as Node

	var pb := GameManager.pending_battle
	if not pb.is_empty():
		var player_total : int = GameManager.toplam_savascı()
		var enemy_total  : int = int(pb.get("enemy_troops", 200))
		var scale : float = float(player_total + enemy_total) / 500.0
		wm.SOLDIER_COUNT = int(clamp(50.0 * scale, 10.0, 80.0))
		wm.INF_COUNT     = int(clamp(float(wm.INF_COUNT) * scale, 3.0, 40.0))
		wm.ARC_COUNT     = int(clamp(float(wm.ARC_COUNT) * scale, 2.0, 20.0))
		wm.CAV_COUNT     = int(clamp(float(wm.CAV_COUNT) * scale, 1.0, 15.0))

	hud.connect_war_manager(wm)
	hud.command_issued.connect(func(faction: String, cmd: int):
		wm.set_command(faction, cmd))
	hud.formation_changed.connect(func(faction: String, fm: int):
		wm.set_formation(faction, fm))

	hud.back_to_map.connect(_return_to_overworld)

	if wm.has_signal("battle_ended"):
		wm.battle_ended.connect(_on_battle_ended)

	if cam.has_method("focus_on"):
		cam.focus_on(Vector3(0.0, 0.0, 0.0))

func _on_battle_ended(winner: String) -> void:
	if _battle_over:
		return
	_battle_over = true

	var pb         := GameManager.pending_battle
	var player_won := (winner == "ottoman")
	var cas_pct    := 0.15 if player_won else 0.50
	var altin_kazanc := 0
	var seviye_mesaj := ""

	GameManager.kayip_ver(cas_pct)

	if player_won:
		altin_kazanc = int(pb.get("enemy_troops", 100)) * 2
		GameManager.altin_ekle(altin_kazanc)
		GameManager.yaratik_sil(pb.get("enemy_id", ""))
		seviye_mesaj = GameManager.savas_exp_kazan(pb.get("enemy_id", ""), true)

	GameManager.battle_result = {
		"won":          player_won,
		"gold_gained":  altin_kazanc,
		"cas_pct":      cas_pct,
		"seviye_mesaj": seviye_mesaj,
	}

	await get_tree().create_timer(3.0).timeout
	get_tree().change_scene_to_file("res://scenes/Overworld.tscn")

func _return_to_overworld() -> void:
	if not _battle_over:
		GameManager.battle_result = {"won": false, "gold_gained": 0, "cas_pct": 0.0, "seviye_mesaj": ""}
	get_tree().change_scene_to_file("res://scenes/Overworld.tscn")
