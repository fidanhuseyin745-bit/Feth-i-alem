extends Node3D
## WarManager — Bannerlord tarzı mobil savaş sistemi
## Piyade / Okçu / Süvari · Formasyon · Komuta · Moral sistemi

# ── Sinyaller ─────────────────────────────────────────────────────────────────
signal soldier_died(faction: String, troop_type: int, index: int)
signal battle_ended(winner: String)
signal battle_message(text: String)
signal morale_changed(faction: String, value: float)

# ── Enumlar ───────────────────────────────────────────────────────────────────
enum TroopType  { INFANTRY, ARCHER, CAVALRY }
enum SoldierState { IDLE, MOVING, ATTACKING, FLEEING, DEAD }
enum Formation  { LINE, COLUMN, WEDGE, LOOSE }
enum Command    { CHARGE, HOLD, RETREAT }

# ── Asker sayıları (toplam SOLDIER_COUNT, her fraksiyonda eşit) ────────────────
@export var SOLDIER_COUNT: int = 50

@export_group("Piyade")
@export var INF_COUNT:    int   = 15
@export var INF_HP:       int   = 100
@export var INF_SPEED:    float = 4.0
@export var INF_DAMAGE:   int   = 20
@export var INF_RANGE:    float = 1.8
@export var INF_COOLDOWN: float = 1.2

@export_group("Okçu")
@export var ARC_COUNT:    int   = 7
@export var ARC_HP:       int   = 60
@export var ARC_SPEED:    float = 2.5
@export var ARC_DAMAGE:   int   = 25
@export var ARC_RANGE:    float = 18.0
@export var ARC_COOLDOWN: float = 2.2

@export_group("Süvari")
@export var CAV_COUNT:    int   = 3
@export var CAV_HP:       int   = 180
@export var CAV_SPEED:    float = 9.0
@export var CAV_DAMAGE:   int   = 45
@export var CAV_RANGE:    float = 2.2
@export var CAV_COOLDOWN: float = 0.9

@export_group("Renkler — Osmanlı")
@export var CLR_OTT_INF: Color = Color(0.90, 0.72, 0.10)
@export var CLR_OTT_ARC: Color = Color(0.75, 0.55, 0.10)
@export var CLR_OTT_CAV: Color = Color(0.55, 0.35, 0.05)

@export_group("Renkler — Bizans")
@export var CLR_BYZ_INF: Color = Color(0.28, 0.52, 0.92)
@export var CLR_BYZ_ARC: Color = Color(0.18, 0.38, 0.75)
@export var CLR_BYZ_CAV: Color = Color(0.10, 0.22, 0.55)

@export var CLR_DEAD:    Color = Color(0.22, 0.22, 0.22, 0.4)

# ── İç durum ──────────────────────────────────────────────────────────────────
# _soldiers[faction][troop_type] → Array[Dictionary]
var _soldiers: Dictionary = {}

# _mmi[faction][troop_type] → MultiMeshInstance3D
# _mm [faction][troop_type] → MultiMesh
var _mmi: Dictionary = {}
var _mm:  Dictionary = {}

# Formasyon ve komuta durumu (per faction)
var _formation: Dictionary = { "ottoman": Formation.LINE,   "byzantine": Formation.LINE }
var _command:   Dictionary = { "ottoman": Command.CHARGE,   "byzantine": Command.CHARGE }

# Moral (0-100)
var _morale: Dictionary = { "ottoman": 100.0, "byzantine": 100.0 }

var _battle_active: bool = false

# Cephe yönü: Ottoman -Z, Byzantine +Z
const FACTION_DIR := { "ottoman": -1.0, "byzantine": 1.0 }

# ── Asker başlangıç şablonu ───────────────────────────────────────────────────
func _soldier_stats(tt: int) -> Dictionary:
	match tt:
		TroopType.INFANTRY: return {hp=INF_HP, max_hp=INF_HP, speed=INF_SPEED, damage=INF_DAMAGE, range=INF_RANGE, cooldown=INF_COOLDOWN}
		TroopType.ARCHER:   return {hp=ARC_HP, max_hp=ARC_HP, speed=ARC_SPEED, damage=ARC_DAMAGE, range=ARC_RANGE, cooldown=ARC_COOLDOWN}
		TroopType.CAVALRY:  return {hp=CAV_HP, max_hp=CAV_HP, speed=CAV_SPEED, damage=CAV_DAMAGE, range=CAV_RANGE, cooldown=CAV_COOLDOWN}
	return {}

func _troop_color(faction: String, tt: int) -> Color:
	if faction == "ottoman":
		match tt:
			TroopType.INFANTRY: return CLR_OTT_INF
			TroopType.ARCHER:   return CLR_OTT_ARC
			TroopType.CAVALRY:  return CLR_OTT_CAV
	else:
		match tt:
			TroopType.INFANTRY: return CLR_BYZ_INF
			TroopType.ARCHER:   return CLR_BYZ_ARC
			TroopType.CAVALRY:  return CLR_BYZ_CAV
	return Color.WHITE

# ── Mesh oluşturucular ────────────────────────────────────────────────────────
func _make_mesh(tt: int) -> Mesh:
	match tt:
		TroopType.INFANTRY:
			var c := CapsuleMesh.new(); c.radius = 0.28; c.height = 1.8; return c
		TroopType.ARCHER:
			var c := CapsuleMesh.new(); c.radius = 0.22; c.height = 1.7; return c
		TroopType.CAVALRY:
			var c := CapsuleMesh.new(); c.radius = 0.38; c.height = 2.4; return c
	return CapsuleMesh.new()

# ── Başlatma ──────────────────────────────────────────────────────────────────
func _ready() -> void:
	_build_multimeshes()
	_spawn_all()
	_battle_active = true
	battle_message.emit("Savaş başlıyor! ⚔")

func _build_multimeshes() -> void:
	var counts := [INF_COUNT, ARC_COUNT, CAV_COUNT]
	for faction in ["ottoman", "byzantine"]:
		_mmi[faction] = {}
		_mm[faction]  = {}
		for tt in [TroopType.INFANTRY, TroopType.ARCHER, TroopType.CAVALRY]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.instance_count = counts[tt]
			mm.mesh = _make_mesh(tt)

			var mmi := MultiMeshInstance3D.new()
			mmi.name = "MMI_%s_%d" % [faction.capitalize(), tt]
			mmi.multimesh = mm
			add_child(mmi)

			_mmi[faction][tt] = mmi
			_mm[faction][tt]  = mm

# ── Asker spawn ───────────────────────────────────────────────────────────────
func _spawn_all() -> void:
	for faction in ["ottoman", "byzantine"]:
		_soldiers[faction] = {}
		_spawn_type(faction, TroopType.INFANTRY, INF_COUNT)
		_spawn_type(faction, TroopType.ARCHER,   ARC_COUNT)
		_spawn_type(faction, TroopType.CAVALRY,  CAV_COUNT)

func _spawn_type(faction: String, tt: int, count: int) -> void:
	var dir   := FACTION_DIR[faction]
	var stats := _soldier_stats(tt)
	var color := _troop_color(faction, tt)
	var arr:   Array[Dictionary] = []

	var positions := _formation_positions(tt, count, faction, Formation.LINE)

	for i in range(count):
		var s := stats.duplicate()
		s["pos"]            = positions[i]
		s["velocity"]       = Vector3.ZERO
		s["state"]          = SoldierState.IDLE
		s["target_faction"] = "byzantine" if faction == "ottoman" else "ottoman"
		s["target_tt"]      = -1
		s["target_idx"]     = -1
		s["atk_cooldown"]   = randf_range(0.0, stats["cooldown"])
		s["local_index"]    = i
		s["troop_type"]     = tt
		s["faction"]        = faction
		arr.append(s)

		_mm[faction][tt].set_instance_transform(i, Transform3D(Basis.IDENTITY, s["pos"]))
		_mm[faction][tt].set_instance_color(i, color)

	_soldiers[faction][tt] = arr

# ── Formasyon pozisyon hesaplama ──────────────────────────────────────────────
func _formation_positions(tt: int, count: int, faction: String, fm: int) -> Array:
	var dir   := FACTION_DIR[faction]
	var cols  := ceili(sqrt(float(count)))
	var sp    := 2.2   ## asker aralığı
	var positions: Array = []

	## Temel başlangıç noktası: fraksiyon × asker tipi
	var base_z: float
	var base_x: float = 0.0
	match tt:
		TroopType.INFANTRY:
			base_z = dir * 18.0
		TroopType.ARCHER:
			base_z = dir * 26.0   ## okçular geride
		TroopType.CAVALRY:
			base_z = dir * 17.0
			base_x = 22.0         ## süvari kanatlarda (±x)

	match fm:
		Formation.LINE:
			for i in range(count):
				var row := i / cols
				var col := i % cols
				var x   := -(cols * sp) * 0.5 + col * sp + base_x * sign(i % 2 * 2 - 1 if tt == TroopType.CAVALRY else 1)
				## Süvari: yarısı sağa, yarısı sola
				if tt == TroopType.CAVALRY:
					x = base_x * (1 if i < count / 2 else -1) + (i % (count / 2)) * sp - sp
				positions.append(Vector3(x, 0.9, base_z + row * sp * dir * 0.6))

		Formation.COLUMN:
			for i in range(count):
				var x := -(sp * 0.5) + (i % 2) * sp
				positions.append(Vector3(x + base_x, 0.9, base_z + i * sp * dir * 0.8))

		Formation.WEDGE:
			for i in range(count):
				var tier := 0
				var rem  := i
				var w    := 1
				while rem >= w:
					rem -= w; tier += 1; w += 2
				var col_in_tier := rem - (w - 2) / 2
				positions.append(Vector3(col_in_tier * sp + base_x, 0.9,
					base_z + tier * sp * dir * 0.8))

		Formation.LOOSE:
			for i in range(count):
				positions.append(Vector3(
					randf_range(-10, 10) + base_x, 0.9, base_z + randf_range(-4, 4)))

	return positions

# ── Ana güncelleme döngüsü ────────────────────────────────────────────────────
func _process(delta: float) -> void:
	if not _battle_active:
		return
	for faction in ["ottoman", "byzantine"]:
		_update_faction(faction, delta)
	_sync_all_transforms()
	_check_battle_end()

func _update_faction(faction: String, delta: float) -> void:
	var enemy := "byzantine" if faction == "ottoman" else "ottoman"
	var cmd   := _command[faction]
	var moral := _morale[faction]

	for tt in [TroopType.INFANTRY, TroopType.ARCHER, TroopType.CAVALRY]:
		for soldier in _soldiers[faction][tt]:
			if soldier["state"] == SoldierState.DEAD:
				continue

			## Cooldown
			soldier["atk_cooldown"] -= delta

			## Moral bozuksa kaç
			if moral < 25.0 and randf() < 0.002:
				soldier["state"] = SoldierState.FLEEING

			if soldier["state"] == SoldierState.FLEEING:
				_do_flee(soldier, faction, delta)
				continue

			## Komuta göre davran
			match cmd:
				Command.HOLD:
					_do_hold(soldier, enemy, delta)
				Command.RETREAT:
					_do_flee(soldier, faction, delta)
				_:  ## CHARGE
					_do_charge(soldier, enemy, delta)

func _do_charge(soldier: Dictionary, enemy_faction: String, delta: float) -> void:
	## En yakın düşmanı bul
	var best := _find_nearest_enemy_any(soldier["pos"], enemy_faction)
	if best.is_empty():
		soldier["state"] = SoldierState.IDLE
		soldier["velocity"] = Vector3.ZERO
		return

	var to_target := best["pos"] - soldier["pos"]
	var dist      := to_target.length()
	var range_val := float(soldier["range"])

	if dist <= range_val:
		soldier["state"]    = SoldierState.ATTACKING
		soldier["velocity"] = Vector3.ZERO
		if soldier["atk_cooldown"] <= 0.0:
			soldier["atk_cooldown"] = soldier["cooldown"]
			_deal_damage(best, enemy_faction, int(soldier["damage"]))
	else:
		soldier["state"]    = SoldierState.MOVING
		var dir := to_target.normalized()
		dir += _separation_force(soldier, enemy_faction) * 0.35
		dir = dir.normalized()
		var spd := float(soldier["speed"])
		## Süvari hücum bonusu
		if soldier["troop_type"] == TroopType.CAVALRY and dist > 8.0:
			spd *= 1.4
		soldier["velocity"] = dir * spd
		soldier["pos"] += soldier["velocity"] * delta
		soldier["pos"].y = 0.9

func _do_hold(soldier: Dictionary, enemy_faction: String, delta: float) -> void:
	## Sadece menzile girenlere saldır, kendin ilerleme
	var best := _find_nearest_enemy_any(soldier["pos"], enemy_faction)
	if best.is_empty():
		soldier["state"]    = SoldierState.IDLE
		soldier["velocity"] = Vector3.ZERO
		return
	var dist := soldier["pos"].distance_to(best["pos"])
	var hold_range := float(soldier["range"]) * 1.5
	if dist <= hold_range:
		soldier["state"]    = SoldierState.ATTACKING
		soldier["velocity"] = Vector3.ZERO
		if soldier["atk_cooldown"] <= 0.0:
			soldier["atk_cooldown"] = soldier["cooldown"]
			_deal_damage(best, enemy_faction, int(soldier["damage"]))
	else:
		soldier["state"]    = SoldierState.IDLE
		soldier["velocity"] = Vector3.ZERO

func _do_flee(soldier: Dictionary, own_faction: String, delta: float) -> void:
	soldier["state"] = SoldierState.FLEEING
	var dir := Vector3(FACTION_DIR[own_faction], 0, FACTION_DIR[own_faction]).normalized()
	soldier["velocity"] = dir * float(soldier["speed"]) * 1.2
	soldier["pos"] += soldier["velocity"] * delta
	soldier["pos"].y = 0.9

# ── Ayrışma kuvveti (sıkışmayı önler) ────────────────────────────────────────
func _separation_force(soldier: Dictionary, enemy_faction: String) -> Vector3:
	var force := Vector3.ZERO
	var radius := 1.6
	var own    := soldier["faction"]
	for tt2 in [TroopType.INFANTRY, TroopType.ARCHER, TroopType.CAVALRY]:
		for other in _soldiers[own][tt2]:
			if other["state"] == SoldierState.DEAD: continue
			if other["local_index"] == soldier["local_index"] and other["troop_type"] == soldier["troop_type"]: continue
			var diff := soldier["pos"] - other["pos"]
			var d    := diff.length()
			if d < radius and d > 0.01:
				force += diff.normalized() * (1.0 - d / radius)
	return force

# ── En yakın düşman bulma ─────────────────────────────────────────────────────
func _find_nearest_enemy_any(from: Vector3, enemy_faction: String) -> Dictionary:
	var best_dist := INF
	var best_ref: Dictionary = {}
	for tt in [TroopType.INFANTRY, TroopType.ARCHER, TroopType.CAVALRY]:
		for e in _soldiers[enemy_faction][tt]:
			if e["state"] == SoldierState.DEAD: continue
			var d := from.distance_squared_to(e["pos"])
			if d < best_dist:
				best_dist = d
				best_ref  = e
	return best_ref

# ── Hasar uygula ──────────────────────────────────────────────────────────────
func _deal_damage(target: Dictionary, enemy_faction: String, dmg: int) -> void:
	target["hp"] -= dmg
	if target["hp"] > 0:
		return

	## Asker öldü
	target["hp"]    = 0
	target["state"] = SoldierState.DEAD
	target["velocity"] = Vector3.ZERO

	var idx := target["local_index"]
	var tt  := target["troop_type"]
	var dead_pos := target["pos"] + Vector3(0, -3.0, 0)
	_mm[enemy_faction][tt].set_instance_transform(idx, Transform3D(Basis.IDENTITY, dead_pos))
	_mm[enemy_faction][tt].set_instance_color(idx, CLR_DEAD)

	## Moral düşür
	var morale_loss: float
	match tt:
		TroopType.CAVALRY:  morale_loss = 4.0
		TroopType.ARCHER:   morale_loss = 2.5
		_:                  morale_loss = 1.5
	_morale[enemy_faction] = maxf(0.0, _morale[enemy_faction] - morale_loss)
	morale_changed.emit(enemy_faction, _morale[enemy_faction])

	if _morale[enemy_faction] < 25.0:
		var name_map := {"ottoman": "Osmanlı", "byzantine": "Bizans"}
		battle_message.emit("%s ordusu dağılıyor!" % name_map.get(enemy_faction))

	soldier_died.emit(enemy_faction, tt, idx)

# ── Transform senkronizasyonu ─────────────────────────────────────────────────
func _sync_all_transforms() -> void:
	for faction in ["ottoman", "byzantine"]:
		for tt in [TroopType.INFANTRY, TroopType.ARCHER, TroopType.CAVALRY]:
			var mm: MultiMesh = _mm[faction][tt]
			for s in _soldiers[faction][tt]:
				if s["state"] == SoldierState.DEAD: continue
				var basis := Basis.IDENTITY
				if s["velocity"].length_squared() > 0.05:
					basis = Basis.looking_at(s["velocity"].normalized(), Vector3.UP)
				mm.set_instance_transform(s["local_index"], Transform3D(basis, s["pos"]))

# ── Savaş sonu kontrolü ───────────────────────────────────────────────────────
func _check_battle_end() -> void:
	for faction in ["ottoman", "byzantine"]:
		if get_alive_count(faction) == 0:
			_battle_active = false
			var winner := "byzantine" if faction == "ottoman" else "ottoman"
			var name_map := {"ottoman": "Osmanlı", "byzantine": "Bizans"}
			battle_message.emit("⚔ Savaş bitti! Kazanan: %s" % name_map.get(winner))
			battle_ended.emit(winner)
			return

# ── Dışarıdan çağrılabilir API ────────────────────────────────────────────────
func get_alive_count(faction: String) -> int:
	var n := 0
	for tt in [TroopType.INFANTRY, TroopType.ARCHER, TroopType.CAVALRY]:
		for s in _soldiers.get(faction, {}).get(tt, []):
			if s["state"] != SoldierState.DEAD:
				n += 1
	return n

func get_morale(faction: String) -> float:
	return _morale.get(faction, 100.0)

func set_command(faction: String, cmd: int) -> void:
	if not _battle_active: return
	_command[faction] = cmd
	var names := ["Hücum", "Dur", "Geri Çekil"]
	var faction_name := "Osmanlı" if faction == "ottoman" else "Bizans"
	battle_message.emit("%s komutu: %s!" % [faction_name, names[cmd]])

func set_formation(faction: String, fm: int) -> void:
	if not _battle_active: return
	_formation[faction] = fm
	## Formasyona göre hedef pozisyonları yeniden hesapla
	for tt in [TroopType.INFANTRY, TroopType.ARCHER, TroopType.CAVALRY]:
		var arr: Array = _soldiers[faction][tt]
		var alive := arr.filter(func(s): return s["state"] != SoldierState.DEAD)
		var new_pos := _formation_positions(tt, alive.size(), faction, fm)
		for i in range(alive.size()):
			alive[i]["formation_target"] = new_pos[i]
	var fm_names := ["Saf", "Sütun", "Kama", "Dağıl"]
	battle_message.emit("Formasyon: %s!" % fm_names[fm])

func restart_battle() -> void:
	for faction in ["ottoman", "byzantine"]:
		if _mmi.has(faction):
			for tt in _mmi[faction]:
				_mmi[faction][tt].queue_free()
	_soldiers.clear(); _mmi.clear(); _mm.clear()
	_morale = {"ottoman": 100.0, "byzantine": 100.0}
	_command = {"ottoman": Command.CHARGE, "byzantine": Command.CHARGE}
	_formation = {"ottoman": Formation.LINE, "byzantine": Formation.LINE}
	_battle_active = false
	_ready()
