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
const TRIGGER_RADIUS: float = 34.0
const ENEMY_AGGRO: float = 26.0
const SPAWN_POINT := Vector3(0.0, 1.0, 16.0)
const FRIENDLY_OBAS: Array[Vector2] = [Vector2(0, 0), Vector2(-135, -125), Vector2(128, 122)]
const MARKET_RADIUS: float = 24.0

# Dalgalardaki sayılar EnemyType sırasıdır: 0 haydut, 1 Tepegöz, 2 akıncı, 3 komutan
const CAMPS: Array[Dictionary] = [
	{"id": "gozcu", "name": "Haydut Gözcüleri", "pos": Vector2(0, -38), "needs": [], "waves": [[0, 0]],
		"gold": 60, "ipek": 5, "ongun": ""},
	{"id": "kizilkir", "name": "Kızılkır Obası", "pos": Vector2(-145, 100), "needs": ["gozcu"], "waves": [[0, 0, 0], [2, 3]],
		"gold": 180, "ipek": 20, "ongun": "ates_tas"},
	{"id": "orman", "name": "Doğu Ormanı Pususu", "pos": Vector2(172, -42), "needs": ["gozcu"], "waves": [[2, 2, 2], [0, 3]],
		"gold": 180, "ipek": 30, "ongun": "kartal_tuyu"},
	{"id": "tepegoz", "name": "Tepegöz İni", "pos": Vector2(-188, -12), "needs": ["kizilkir", "orman"], "waves": [[1]],
		"gold": 400, "ipek": 60, "ongun": "umay_bezi"}
]

var conquered: Array[String] = []
var sharpen_count: int = 0
var won: bool = false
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
	for camp: Dictionary in CAMPS:
		if conquered.has(camp["id"]):
			_plant_banner(camp["pos"])
	_refresh_objective.call_deferred()


func _process(delta: float) -> void:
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
				message.emit("%s kilitli: önce öndeki obaları fethet!" % camp["name"])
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
	_plant_banner(camp["pos"])
	if _game_data != null:
		_game_data.call("add_resource", 0, int(camp["gold"]))
		_game_data.call("add_resource", 1, int(camp["ipek"]))
		_game_data.call("restock_islikli_ok", 10)
		_game_data.call("recharge_yada_stone", 1)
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


func _plant_banner(pos: Vector2) -> void:
	var y: float = _height(pos.x, pos.y)
	for part: Array in [
		[Vector3(0.16, 6.0, 0.16), Vector3(0.0, 3.0, 0.0), Color(0.30, 0.20, 0.12)],
		[Vector3(2.0, 1.3, 0.08), Vector3(1.08, 5.2, 0.0), Color(0.16, 0.55, 0.66)]
	]:
		var box := BoxMesh.new()
		box.size = part[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = mat
		mi.position = Vector3(pos.x, y, pos.y) + (part[1] as Vector3)
		add_child(mi)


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
	if _world != null:
		if target == Vector2.INF:
			_world.call("clear_waypoint")
		else:
			_world.call("set_waypoint", Vector3(target.x, 0.0, target.y))
	objective_changed.emit(text)


# --- Pazar ---------------------------------------------------------------

func is_near_market() -> bool:
	if _player == null or not _active.is_empty():
		return false
	var p := Vector2(_player.global_position.x, _player.global_position.z)
	for oba: Vector2 in FRIENDLY_OBAS:
		if p.distance_to(oba) <= MARKET_RADIUS:
			return true
	return false


func sharpen_price() -> int:
	return 100 + 60 * sharpen_count


func buy(item: String) -> String:
	var prices: Dictionary = {"heal": 30, "arrows": 25, "yada": 60, "sharpen": sharpen_price()}
	if _game_data == null or not prices.has(item):
		return ""
	if item == "heal" and float(_player.get("health")) >= float(_player.get("max_health")):
		return "Canın zaten dolu."
	if item == "arrows" and int(_game_data.get("islikli_ok_count")) >= int(_game_data.get("islikli_ok_max")):
		return "Sadak zaten dolu."
	if item == "yada" and int(_game_data.get("yada_stone_charges")) >= int(_game_data.get("yada_stone_max_charges")):
		return "Yada Taşı zaten dolu."
	if not bool(_game_data.call("spend_resource", 0, int(prices[item]))):
		return "Altın yetmiyor (%d gerekli)." % int(prices[item])
	Sfx.play("altin")
	var result: String = ""
	match item:
		"heal":
			_player.call("heal", 9999.0)
			result = "Şifacı yaralarını sardı."
		"arrows":
			_game_data.call("restock_islikli_ok", 12)
			result = "12 ıslıklı ok alındı."
		"yada":
			_game_data.call("recharge_yada_stone", 1)
			result = "Yada Taşı yüklendi."
		"sharpen":
			sharpen_count += 1
			_game_data.set("akkilic_base_damage", int(_game_data.get("akkilic_base_damage")) + 5)
			result = "Akkılıç bilendi: +5 hasar."
	save_game()
	return result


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
	boss_cleared.emit()
	save_game()
	defeated.emit(lost)


func respawn() -> void:
	_player.call("revive", SPAWN_POINT)
	_refresh_objective()


func new_campaign() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	_game_data.call("reset_all")
	get_tree().reload_current_scene()


func save_game() -> void:
	if not save_enabled or _game_data == null:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"conquered": conquered, "sharpen": sharpen_count, "won": won,
		"game": _game_data.call("to_dict")
	}))


func load_game() -> void:
	if not save_enabled or _game_data == null or not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (data is Dictionary):
		return
	conquered.clear()
	for id: Variant in data.get("conquered", []):
		conquered.append(str(id))
	sharpen_count = int(data.get("sharpen", 0))
	won = bool(data.get("won", false))
	_game_data.call("from_dict", data.get("game", {}))
