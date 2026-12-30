extends Node

## ÖTÜKEN: Kök Börü — Merkezi Oyun Verisi (Autoload)
## Godot 4.3+ / Statik tipli GDScript

enum Deity {
	KOK_TENGRI,
	KIZAGAN,
	UMAY_ANA,
	ALAZ_HAN,
	BURKUT_ATA,
	ULGEN,
	ERLIK
}

enum ResourceType {
	ALTIN,
	IPEK,
	ERZAK,
	AT,
	KUT
}

signal resource_changed(resource_type: ResourceType, new_value: int, delta: int)
signal gold_earned(amount: int, total: int)
signal akkilic_leveled_up(new_level: int, spirit_power: int)
signal deity_favor_changed(deity: Deity, new_favor: int)
signal erlik_curse_changed(level: int, is_active: bool)
signal yada_stone_used(charges_left: int, weather_effect: String)
signal ongun_added(ongun_id: String, total_count: int)

const MAX_DEITY_FAVOR: int = 100
const MIN_DEITY_FAVOR: int = 0
const MAX_ERLIK_CURSE: int = 5
const MAX_AKKILIC_LEVEL: int = 10

const DEITY_METADATA: Dictionary = {
	Deity.KOK_TENGRI: {
		"id": "kok_tengri",
		"name": "Kök Tengri",
		"domain": "Gök, Kut ve Mutlak Düzen",
		"bonus": "Kut kazanımı ve tüm bozkır direnci artar."
	},
	Deity.KIZAGAN: {
		"id": "kizagan",
		"name": "Kızagan",
		"domain": "Savaş ve Savaşçı Öfkesi",
		"bonus": "Akkılıç ve yakın dövüş hasarı artar."
	},
	Deity.UMAY_ANA: {
		"id": "umay_ana",
		"name": "Umay Ana",
		"domain": "Bereket, Şifa ve Soy Koruyuculuğu",
		"bonus": "Erzak verimi ve iyileşme gücü artar."
	},
	Deity.ALAZ_HAN: {
		"id": "alaz_han",
		"name": "Alaz Han",
		"domain": "Ateş, Ocak ve Arınma",
		"bonus": "Otağ ateşi güçlenir, Erlik laneti etkisi azalır."
	},
	Deity.BURKUT_ATA: {
		"id": "burkut_ata",
		"name": "Bürküt Ata",
		"domain": "Kartal Gözü ve Gökyüzü Rehberliği",
		"bonus": "Islıklı Ok isabeti ve keşif menzili artar."
	},
	Deity.ULGEN: {
		"id": "ulgen",
		"name": "Ülgen",
		"domain": "İyilik, Bilgelik ve Gök Işığı",
		"bonus": "Ruh gücü ve Yada Taşı yeniden dolum hızı artar."
	},
	Deity.ERLIK: {
		"id": "erlik",
		"name": "Erlik Han",
		"domain": "Yeraltı, Karanlık ve Lanet",
		"bonus": "Lanet yükseldikçe Kut düşer ve düşmanlar sertleşir."
	}
}

const DEFAULT_ONGUN_CATALOG: Dictionary = {
	"kok_boru": {
		"name": "Kök Börü Ongunu",
		"deity": Deity.KOK_TENGRI,
		"kut_bonus": 10,
		"attack_bonus": 3
	},
	"kartal_tuyu": {
		"name": "Bürküt Tüyü Ongunu",
		"deity": Deity.BURKUT_ATA,
		"kut_bonus": 6,
		"attack_bonus": 2
	},
	"ates_tas": {
		"name": "Alaz Köz Ongunu",
		"deity": Deity.ALAZ_HAN,
		"kut_bonus": 5,
		"curse_resist": 1
	},
	"umay_bezi": {
		"name": "Umay Kut Bağlı",
		"deity": Deity.UMAY_ANA,
		"kut_bonus": 8,
		"supply_bonus": 10
	}
}

# Temel kaynaklar
var resources: Dictionary = {
	ResourceType.ALTIN: 150,
	ResourceType.IPEK: 20,
	ResourceType.ERZAK: 100,
	ResourceType.AT: 12,
	ResourceType.KUT: 50
}

# İnanç / lütuf puanları (0 - 100)
var deity_favor: Dictionary = {
	Deity.KOK_TENGRI: 40,
	Deity.KIZAGAN: 25,
	Deity.UMAY_ANA: 30,
	Deity.ALAZ_HAN: 20,
	Deity.BURKUT_ATA: 20,
	Deity.ULGEN: 25,
	Deity.ERLIK: 0
}

# Erlik laneti durumu
var erlik_curse_level: int = 0
var erlik_curse_active: bool = false

# Akkılıç seviye / ruh sistemi
var akkilic_level: int = 1
var akkilic_spirit_xp: int = 0
var akkilic_spirit_power: int = 18
var akkilic_base_damage: int = 24

# Islıklı Ok sistemi
var islikli_ok_count: int = 18
var islikli_ok_max: int = 36
var islikli_ok_morale_shock: int = 15

# Yada Taşı (hava ve doğa kontrolü)
var yada_stone_unlocked: bool = true
var yada_stone_charges: int = 3
var yada_stone_max_charges: int = 5
var yada_last_effect: String = "acik_gok"

# Ongun tılsımları (id -> adet)
var ongun_talisman_counts: Dictionary = {
	"kok_boru": 1
}

var active_ongun_ids: Array[String] = ["kok_boru"]


func get_resource(resource_type: ResourceType) -> int:
	return int(resources.get(resource_type, 0))


func add_resource(resource_type: ResourceType, amount: int) -> int:
	if amount == 0:
		return get_resource(resource_type)
	var current: int = get_resource(resource_type)
	var next_val: int = maxi(0, current + amount)
	var actual_delta: int = next_val - current
	resources[resource_type] = next_val
	resource_changed.emit(resource_type, next_val, actual_delta)
	if resource_type == ResourceType.ALTIN and actual_delta > 0:
		gold_earned.emit(actual_delta, next_val)
	return next_val


func spend_resource(resource_type: ResourceType, amount: int) -> bool:
	if amount <= 0:
		return true
	var current: int = get_resource(resource_type)
	if current < amount:
		return false
	var next_val: int = current - amount
	resources[resource_type] = next_val
	resource_changed.emit(resource_type, next_val, -amount)
	return true


func get_deity_favor(deity: Deity) -> int:
	return int(deity_favor.get(deity, 0))


func get_deity_name(deity: Deity) -> String:
	var meta: Dictionary = DEITY_METADATA.get(deity, {})
	return str(meta.get("name", "Bilinmeyen"))


func add_deity_favor(deity: Deity, amount: int) -> int:
	var current: int = get_deity_favor(deity)
	var next_val: int = clampi(current + amount, MIN_DEITY_FAVOR, MAX_DEITY_FAVOR)
	deity_favor[deity] = next_val
	deity_favor_changed.emit(deity, next_val)
	if deity == Deity.ERLIK:
		_recalculate_erlik_curse()
	return next_val


func apply_erlik_curse(levels: int = 1) -> void:
	if levels <= 0:
		return
	var resist: int = get_total_curse_resist()
	var effective: int = maxi(1, levels - resist)
	erlik_curse_level = clampi(erlik_curse_level + effective, 0, MAX_ERLIK_CURSE)
	erlik_curse_active = erlik_curse_level > 0
	erlik_curse_changed.emit(erlik_curse_level, erlik_curse_active)


func cleanse_erlik_curse(levels: int = 1) -> void:
	if levels <= 0:
		return
	erlik_curse_level = clampi(erlik_curse_level - levels, 0, MAX_ERLIK_CURSE)
	erlik_curse_active = erlik_curse_level > 0
	erlik_curse_changed.emit(erlik_curse_level, erlik_curse_active)


func _recalculate_erlik_curse() -> void:
	var erlik_val: int = get_deity_favor(Deity.ERLIK)
	var computed_level: int = clampi(int(erlik_val / 20), 0, MAX_ERLIK_CURSE)
	if computed_level != erlik_curse_level:
		erlik_curse_level = computed_level
		erlik_curse_active = erlik_curse_level > 0
		erlik_curse_changed.emit(erlik_curse_level, erlik_curse_active)


func get_akkilic_xp_for_next_level() -> int:
	return akkilic_level * 100


func add_akkilic_spirit_xp(amount: int) -> bool:
	if amount <= 0 or akkilic_level >= MAX_AKKILIC_LEVEL:
		return false
	akkilic_spirit_xp += amount
	var leveled: bool = false
	while akkilic_level < MAX_AKKILIC_LEVEL and akkilic_spirit_xp >= get_akkilic_xp_for_next_level():
		akkilic_spirit_xp -= get_akkilic_xp_for_next_level()
		akkilic_level += 1
		akkilic_base_damage += 6
		akkilic_spirit_power += 10
		leveled = true
		akkilic_leveled_up.emit(akkilic_level, akkilic_spirit_power)
	return leveled


func get_akkilic_total_damage() -> int:
	var kizagan_bonus: int = int(get_deity_favor(Deity.KIZAGAN) / 10)
	var ongun_bonus: int = get_total_ongun_attack_bonus()
	var curse_penalty: int = erlik_curse_level * 2
	return maxi(1, akkilic_base_damage + kizagan_bonus + ongun_bonus - curse_penalty)


func fire_islikli_ok(amount: int = 1) -> bool:
	if amount <= 0 or islikli_ok_count < amount:
		return false
	islikli_ok_count -= amount
	return true


func restock_islikli_ok(amount: int) -> int:
	if amount <= 0:
		return islikli_ok_count
	islikli_ok_count = clampi(islikli_ok_count + amount, 0, islikli_ok_max)
	return islikli_ok_count


func use_yada_stone(weather_effect: String = "firtina") -> bool:
	if not yada_stone_unlocked or yada_stone_charges <= 0:
		return false
	yada_stone_charges -= 1
	yada_last_effect = weather_effect
	yada_stone_used.emit(yada_stone_charges, yada_last_effect)
	return true


func recharge_yada_stone(amount: int = 1) -> int:
	if amount <= 0:
		return yada_stone_charges
	yada_stone_charges = clampi(yada_stone_charges + amount, 0, yada_stone_max_charges)
	return yada_stone_charges


func add_ongun(ongun_id: String, count: int = 1) -> int:
	if count <= 0 or not DEFAULT_ONGUN_CATALOG.has(ongun_id):
		return int(ongun_talisman_counts.get(ongun_id, 0))
	var next_count: int = int(ongun_talisman_counts.get(ongun_id, 0)) + count
	ongun_talisman_counts[ongun_id] = next_count
	if not active_ongun_ids.has(ongun_id):
		active_ongun_ids.append(ongun_id)
	ongun_added.emit(ongun_id, next_count)
	return next_count


func get_total_ongun_attack_bonus() -> int:
	var total: int = 0
	for ongun_id: String in active_ongun_ids:
		var entry: Dictionary = DEFAULT_ONGUN_CATALOG.get(ongun_id, {})
		total += int(entry.get("attack_bonus", 0))
	return total


func get_total_curse_resist() -> int:
	var total: int = 0
	for ongun_id: String in active_ongun_ids:
		var entry: Dictionary = DEFAULT_ONGUN_CATALOG.get(ongun_id, {})
		total += int(entry.get("curse_resist", 0))
	return total


func reset_all() -> void:
	resources = {
		ResourceType.ALTIN: 150,
		ResourceType.IPEK: 20,
		ResourceType.ERZAK: 100,
		ResourceType.AT: 12,
		ResourceType.KUT: 50
	}
	deity_favor = {
		Deity.KOK_TENGRI: 40,
		Deity.KIZAGAN: 25,
		Deity.UMAY_ANA: 30,
		Deity.ALAZ_HAN: 20,
		Deity.BURKUT_ATA: 20,
		Deity.ULGEN: 25,
		Deity.ERLIK: 0
	}
	erlik_curse_level = 0
	erlik_curse_active = false
	akkilic_level = 1
	akkilic_spirit_xp = 0
	akkilic_spirit_power = 18
	akkilic_base_damage = 24
	islikli_ok_count = 18
	yada_stone_unlocked = true
	yada_stone_charges = 3
	yada_last_effect = "acik_gok"
	ongun_talisman_counts = {"kok_boru": 1}
	active_ongun_ids = ["kok_boru"]


func to_dict() -> Dictionary:
	return {
		"resources": resources.duplicate(),
		"deity_favor": deity_favor.duplicate(),
		"erlik_curse_level": erlik_curse_level,
		"erlik_curse_active": erlik_curse_active,
		"akkilic_level": akkilic_level,
		"akkilic_spirit_xp": akkilic_spirit_xp,
		"akkilic_spirit_power": akkilic_spirit_power,
		"akkilic_base_damage": akkilic_base_damage,
		"islikli_ok_count": islikli_ok_count,
		"yada_stone_unlocked": yada_stone_unlocked,
		"yada_stone_charges": yada_stone_charges,
		"yada_last_effect": yada_last_effect,
		"ongun_talisman_counts": ongun_talisman_counts.duplicate(),
		"active_ongun_ids": active_ongun_ids.duplicate()
	}


func from_dict(data: Dictionary) -> void:
	if data.has("resources") and data["resources"] is Dictionary:
		for key in data["resources"].keys():
			resources[int(key)] = int(data["resources"][key])
	if data.has("deity_favor") and data["deity_favor"] is Dictionary:
		for key in data["deity_favor"].keys():
			deity_favor[int(key)] = int(data["deity_favor"][key])
	erlik_curse_level = clampi(int(data.get("erlik_curse_level", 0)), 0, MAX_ERLIK_CURSE)
	erlik_curse_active = bool(data.get("erlik_curse_active", erlik_curse_level > 0))
	akkilic_level = clampi(int(data.get("akkilic_level", 1)), 1, MAX_AKKILIC_LEVEL)
	akkilic_spirit_xp = maxi(0, int(data.get("akkilic_spirit_xp", 0)))
	akkilic_spirit_power = maxi(0, int(data.get("akkilic_spirit_power", 18)))
	akkilic_base_damage = maxi(1, int(data.get("akkilic_base_damage", 24)))
	islikli_ok_count = clampi(int(data.get("islikli_ok_count", 18)), 0, islikli_ok_max)
	yada_stone_unlocked = bool(data.get("yada_stone_unlocked", true))
	yada_stone_charges = clampi(int(data.get("yada_stone_charges", 3)), 0, yada_stone_max_charges)
	yada_last_effect = str(data.get("yada_last_effect", "acik_gok"))
	if data.has("ongun_talisman_counts") and data["ongun_talisman_counts"] is Dictionary:
		ongun_talisman_counts = data["ongun_talisman_counts"].duplicate()
	active_ongun_ids.clear()
	if data.has("active_ongun_ids") and data["active_ongun_ids"] is Array:
		for item in data["active_ongun_ids"]:
			active_ongun_ids.append(str(item))
