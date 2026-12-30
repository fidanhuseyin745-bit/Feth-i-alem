extends Node3D

## ÖTÜKEN: Kök Börü — Fetih Modu
## Düşman obaları, dalgalar, ödüller, ölüm/yeniden doğma ve sefer kaydı.

signal objective_changed(text: String)
signal message(text: String)
signal boss_spawned(boss: Node)
signal boss_cleared
signal defeated(lost_gold: int)
signal victory

const EnemyScript = preload("res://scripts/combat/enemy_ai.gd")
const SAVE_PATH: String = "user://sefer.json"
const TRIGGER_RADIUS: float = 36.0
const ENEMY_AGGRO: float = 26.0
const SPAWN_POINT := Vector3(0.0, 1.0, 16.0)

# Dalgalardaki sayılar EnemyType sırasıdır: 0 haydut, 1 Tepegöz, 2 akıncı, 3 komutan
const CAMPS: Array[Dictionary] = [
	{"id": "gozcu", "name": "Gözcü Kalesi", "pos": Vector2(0, -62), "needs": [], "waves": [[0, 0]],
		"gold": 60, "ipek": 5, "ongun": ""},
	{"id": "kizilkir", "name": "Kızılkır Kalesi", "pos": Vector2(-145, 100), "needs": ["gozcu"], "waves": [[0, 0, 0], [2, 3]],
		"gold": 180, "ipek": 20, "ongun": "ates_tas"},
	{"id": "orman", "name": "Orman Kalesi", "pos": Vector2(172, -42), "needs": ["gozcu"], "waves": [[2, 2, 2], [0, 3]],
		"gold": 180, "ipek": 30, "ongun": "kartal_tuyu"},
	{"id": "tepegoz", "name": "Tepegöz Hisarı", "pos": Vector2(-188, -12), "needs": ["kizilkir", "orman"], "waves": [[1]],
		"gold": 400, "ipek": 60, "ongun": "umay_bezi"}
]

var conquered: Array[String] = []
var sharpen_count: int = 0
var won: bool = false
var target_pos: Vector2 = Vector2.INF
var save_enabled: bool = true

var _player: CharacterBody3D
var _world: Node
var _game_data: Node
var _active: Dictionary = {}
var _wave_index: int = 0
var _alive: Array[Node] = []
var _lock_hint_timer: float = 0.0
var _tick: float = 0.0


func _ready() -> void:
	add_to_group("conquest")
	_game_data = get_node_or_null("/root/GameData")
	_world = get_tree().get_first_node_in_group("world_bootstrap")
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if _player != null:
		_player.connect("player_defeated", _on_player_defeated)
	load_game()
	for id: String in conquered:
		_capture(id)
	_refresh_objective.call_deferred()


var _autosave: float = 0.0


func _notification(what: int) -> void:
	# Telefonda arka plana alınınca kaydet
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


func _process(delta: float) -> void:
	_autosave += delta
	if _autosave >= 15.0:
		_autosave = 0.0
		save_game()
	_lock_hint_timer = maxf(0.0, _lock_hint_timer - delta)
	_tick += delta
	if _tick < 0.25 or _player == null or won or bool(_player.get("is_dead")):
		return
	_tick = 0.0
	if not _active.is_empty():
		return
	var p := Vector2(_player.global_position.x, _player.global_position.z)
	for camp: Dictionary in CAMPS:
		if conquered.has(camp["id"]) or p.distance_to(camp["pos"]) > TRIGGER_RADIUS:
			continue
		if not is_unlocked(camp):
			if _lock_hint_timer <= 0.0:
				_lock_hint_timer = 8.0
				message.emit("%s kilitli: önce öndeki kaleleri fethet!" % camp["name"])
			continue
		_active = camp
		_wave_index = 0
		_spawn_wave()
		break


func is_unlocked(camp: Dictionary) -> bool:
	for need: String in camp["needs"]:
		if not conquered.has(need):
			return false
	return true


func alive_count() -> int:
	return _alive.size()


func _height(x: float, z: float) -> float:
	return float(_world.call("get_terrain_height", x, z)) if _world != null else 0.0


func _spawn_wave() -> void:
	var waves: Array = _active["waves"]
	var types: Array = waves[_wave_index]
	var center: Vector2 = _active["pos"]
	for i: int in range(types.size()):
		var a: float = TAU * float(i) / float(types.size())
		var x: float = center.x + cos(a) * 4.0
		var z: float = center.y + sin(a) * 4.0
		var enemy := CharacterBody3D.new()
		enemy.set_script(EnemyScript)
		enemy.set("enemy_type", types[i])
		enemy.set("aggro_distance", ENEMY_AGGRO + TRIGGER_RADIUS)
		enemy.set("sleep_distance", 90.0)
		enemy.set("wake_distance", 80.0)
		enemy.position = Vector3(x, _height(x, z) + 0.6, z)
		var castle: Node3D = _world.call("get_castle", _active["id"]) if _world != null else null
		if castle != null:
			enemy.set("wall_center", castle.get("center"))
			enemy.set("wall_radius", castle.get("radius"))
			enemy.set("gate", castle.get("gate"))
		add_child(enemy)
		_alive.append(enemy)
		enemy.connect("enemy_defeated", _on_enemy_defeated.bind(enemy))
		if int(types[i]) == 1:
			boss_spawned.emit(enemy)
	message.emit("%s — Dalga %d/%d" % [_active["name"], _wave_index + 1, waves.size()])
	_refresh_objective()


func _on_enemy_defeated(_type: int, _xp: int, _gold: int, enemy: Node) -> void:
	_alive.erase(enemy)
	if not _alive.is_empty():
		_refresh_objective()
		return
	_wave_index += 1
	if _wave_index < (_active["waves"] as Array).size():
		_spawn_wave()
	else:
		_conquer(_active)


func _conquer(camp: Dictionary) -> void:
	_active = {}
	conquered.append(str(camp["id"]))
	_capture(str(camp["id"]))
	if _game_data != null:
		_game_data.call("add_resource", 0, int(camp["gold"]))
		_game_data.call("add_resource", 1, int(camp["ipek"]))
		if str(camp["ongun"]) != "":
			_game_data.call("add_ongun", str(camp["ongun"]))
	message.emit("%s FETHEDİLDİ!  +%d altın" % [camp["name"], camp["gold"]])
	boss_cleared.emit()
	Sfx.play("zafer", -2.0, 0.0)
	if str(camp["id"]) == "tepegoz":
		won = true
		victory.emit()
	save_game()
	_refresh_objective()


func _capture(id: String) -> void:
	if _world != null:
		_world.call("capture_castle", id)


func _refresh_objective() -> void:
	var text: String = "Tüm bozkır fethedildi!"
	var target := Vector2.INF
	if not _active.is_empty():
		text = "%s: %d düşman kaldı" % [_active["name"], _alive.size()]
		target = _active["pos"]
	else:
		var names: Array[String] = []
		for camp: Dictionary in CAMPS:
			if not conquered.has(camp["id"]) and is_unlocked(camp):
				names.append(str(camp["name"]))
				if target == Vector2.INF:
					target = camp["pos"]
		if not names.is_empty():
			text = "Fethet: " + " / ".join(names)
	text += "\nFetih %d/%d" % [conquered.size(), CAMPS.size()]
	target_pos = target
	if _world != null:
		if target == Vector2.INF:
			_world.call("clear_waypoint")
		else:
			_world.call("set_waypoint", Vector3(target.x, 0.0, target.y))
	objective_changed.emit(text)


# --- Demirci (pazar tezgâhında) --------------------------------------------

func sharpen_price() -> int:
	return 100 + 60 * sharpen_count


func buy(item: String) -> String:
	var prices: Dictionary = {"sharpen": sharpen_price()}
	if _game_data == null or not prices.has(item):
		return ""
	if not bool(_game_data.call("spend_resource", 0, int(prices[item]))):
		return "Altın yetmiyor (%d gerekli)." % int(prices[item])
	Sfx.play("altin")
	sharpen_count += 1
	_game_data.set("akkilic_base_damage", int(_game_data.get("akkilic_base_damage")) + 5)
	save_game()
	return "Silahlar bilendi: bütün takıma +5 hasar."


# --- Ölüm, kayıt ----------------------------------------------------------

func _on_player_defeated() -> void:
	var lost: int = 0
	if _game_data != null:
		lost = int(_game_data.call("get_resource", 0)) / 4
		_game_data.call("spend_resource", 0, lost)
	for enemy: Node in _alive:
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemies")
			enemy.queue_free()
	_alive.clear()
	_active = {}
	get_tree().call_group("wild", "reset")
	boss_cleared.emit()
	save_game()
	defeated.emit(lost)


func respawn() -> void:
	_player.call("revive", SPAWN_POINT)
	_refresh_objective()


func new_campaign() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		if err != OK:
			push_error("Sefer kaydı silinemedi: %s" % error_string(err))
			return
	_game_data.call("reset_all")
	Progress.reset()
	get_tree().reload_current_scene()


func save_game() -> void:
	if not save_enabled or _game_data == null:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"conquered": conquered, "sharpen": sharpen_count, "won": won,
		"game": _game_data.call("to_dict"), "progress": Progress.to_dict()
	}))


func load_game() -> void:
	if not save_enabled or _game_data == null or not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (data is Dictionary):
		return
	conquered.clear()
	var saved_conquered: Variant = data.get("conquered", [])
	if saved_conquered is Array:
		for id: Variant in saved_conquered:
			var saved_id: String = str(id)
			for camp: Dictionary in CAMPS:
				if camp["id"] == saved_id and not conquered.has(saved_id):
					conquered.append(saved_id)
					break
	sharpen_count = maxi(0, int(data.get("sharpen", 0)))
	won = bool(data.get("won", false))
	var saved_game: Variant = data.get("game", {})
	if saved_game is Dictionary:
		_game_data.call("from_dict", saved_game)
	var saved_progress: Variant = data.get("progress", {})
	if saved_progress is Dictionary:
		Progress.from_dict(saved_progress)
