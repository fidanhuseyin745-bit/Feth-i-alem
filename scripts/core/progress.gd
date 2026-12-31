extends Node

## Seviye, ürünler, tarlalar, pazar stoğu, sandıklar ve yan görevler (autoload).

signal changed
signal toast(text: String)
signal leveled(level: int)

const CROPS: Dictionary = {
	"bugday": {"name": "Buğday", "seed": 5, "grow": 40.0, "yield": 3, "price": 6, "color": Color(0.93, 0.75, 0.25)},
	"kavun": {"name": "Kavun", "seed": 12, "grow": 90.0, "yield": 3, "price": 14, "color": Color(0.55, 0.78, 0.22)},
	"keten": {"name": "Keten", "seed": 20, "grow": 150.0, "yield": 3, "price": 26, "color": Color(0.45, 0.55, 0.95)},
}
# Her köyde fiyat farklı: ucuz olandan alıp pahalı olana satmak kazandırır
const VILLAGES: Dictionary = {
	"han": {"name": "Han Otağı Pazarı", "mult": {"bugday": 1.0, "kavun": 1.0, "keten": 0.9}},
	"bozkurt": {"name": "Bozkurt Köyü Pazarı", "mult": {"bugday": 1.6, "kavun": 0.8, "keten": 1.2}},
	"akca": {"name": "Akça Kervan Pazarı", "mult": {"bugday": 0.8, "kavun": 1.5, "keten": 1.7}},
}
const FISH_PRICES: Dictionary = {"han": 14, "bozkurt": 17, "akca": 21}
const QUESTS: Array[Dictionary] = [
	{"id": "hasat", "text": "3 kez hasat yap", "stat": "harvest", "goal": 3, "gold": 80},
	{"id": "ticaret", "text": "Pazarda 10 ürün sat", "stat": "sold", "goal": 10, "gold": 150},
	{"id": "sandik", "text": "5 hazine sandığı aç", "stat": "chest", "goal": 5, "gold": 200},
	{"id": "avci", "text": "20 düşman devir", "stat": "kill", "goal": 20, "gold": 200},
	{"id": "usta", "text": "Seviye 5 ol", "stat": "level", "goal": 5, "gold": 250},
	{"id": "bereketli_toprak", "text": "10 kez hasat yap", "stat": "harvest", "goal": 10, "gold": 180},
	{"id": "kervan_ustasi", "text": "Pazarda 30 ürün sat", "stat": "sold", "goal": 30, "gold": 240},
	{"id": "hazine_avi", "text": "10 hazine sandığı aç", "stat": "chest", "goal": 10, "gold": 300},
	{"id": "bozkir_koruyucusu", "text": "50 düşman devir", "stat": "kill", "goal": 50, "gold": 350},
	{"id": "bas_savasci", "text": "Seviye 10 ol", "stat": "level", "goal": 10, "gold": 450},
]
const STOCK_MAX: int = 10
const DAILY_REWARD_PATH: String = "user://gunluk_odul.cfg"
const DAILY_REWARD_GOLD: int = 100
const TUTORIAL_PATH: String = "user://ogretici.cfg"
# Ana hikâye: hangi köylüyle, hangi şart sağlanınca konuşulur
const STORY: Array[Dictionary] = [
	{"npc": "han", "need": "", "gold": 30, "goal": "Han Otağı'nda Aybike Bacı ile konuş", "lines": [
		"Hoş geldin Mete! Kızıl sancaklı haydutlar dört kaleyi tuttu.",
		"Ama aç karnına savaşılmaz. Şu tarlaya bir ekin ek, büyüyünce biç.",
		"Umay ile Asena da yanında. Sağdaki yüzlerden onlara geçebilirsin."]},
	{"npc": "han", "need": "harvest", "gold": 80, "goal": "Bir ekin biç, sonra Aybike Bacı'ya dön", "lines": [
		"İlk hasadın bereketli olsun!",
		"Kuzeydeki Gözcü Kalesi yolumuzu kesiyor. Işık sütununu izle ve kaleyi al."]},
	{"npc": "bozkurt", "need": "castle:gozcu", "gold": 150, "goal": "Gözcü Kalesi'ni al, sonra Bozkurt Köyü'nde Tomris'i bul", "lines": [
		"Gözcü Kalesi düştü demek! Haber tez yayıldı.",
		"Batıda Kızılkır, doğuda Orman Kalesi var. İkisini de alırsan Tepegöz'ün yolu açılır.",
		"İki elementi aynı düşmana vurmayı unutma: ateşe rüzgâr kat, gör bak."]},
	{"npc": "han", "need": "castle:kizilkir,orman", "gold": 250, "goal": "Kızılkır ve Orman kalelerini al, sonra Han Otağı'na dön", "lines": [
		"Üç kale de senin. Geriye tek gözlü dev kaldı.",
		"Tepegöz Hisarı batıdaki kızıl kanyonda. Silahlarını bilet, yemeğini al, öyle git."]},
	{"npc": "han", "need": "castle:tepegoz", "gold": 600, "goal": "Tepegöz'ü devir, sonra Aybike Bacı'ya dön", "lines": [
		"Tepegöz devrildi! Bozkır yeniden özgür.",
		"Tarlalar senin, pazarlar senin, yollar senin. Sağ ol, Mete Han."]},
]
const BAG_MAX: int = 60

var level: int = 1
var xp: int = 0
var goods: Dictionary = {}
var plots: Dictionary = {}
var stock: Dictionary = {}
var chests: Array = []
var stats: Dictionary = {}
var claimed: Array = []
var story: int = 0
var waypoints: Array = []
var weapons: Dictionary = {}
var _restock: float = 0.0
var _tutorial_seen: Dictionary = {}


func _ready() -> void:
	reset()
	var tutorial_config := ConfigFile.new()
	if tutorial_config.load(TUTORIAL_PATH) == OK:
		var saved_seen: Variant = tutorial_config.get_value("ipuclari", "gorulen", {})
		if saved_seen is Dictionary:
			_tutorial_seen = saved_seen


func tutorial_hint(id: String, text: String) -> void:
	if bool(_tutorial_seen.get(id, false)):
		return
	_tutorial_seen[id] = true
	var config := ConfigFile.new()
	config.set_value("ipuclari", "gorulen", _tutorial_seen)
	var err: Error = config.save(TUTORIAL_PATH)
	if err != OK:
		push_error("Öğretici ilerlemesi kaydedilemedi: %s" % error_string(err))
	toast.emit(text)


func reset() -> void:
	level = 1
	xp = 0
	goods = {"bugday": 3, "kavun": 0, "keten": 0, "balik": 0}
	plots = {}
	stock = {}
	for v: String in VILLAGES:
		stock[v] = {"bugday": STOCK_MAX, "kavun": STOCK_MAX, "keten": STOCK_MAX}
	chests = []
	stats = {"harvest": 0, "sold": 0, "chest": 0, "kill": 0, "level": 1}
	claimed = []
	story = 0
	waypoints = ["han"]
	weapons = {"mete": 1, "umay": 1, "asena": 1}
	changed.emit()


func _process(delta: float) -> void:
	_restock += delta
	if _restock < 20.0:
		return
	_restock = 0.0
	for v: String in stock:
		for c: String in stock[v]:
			stock[v][c] = mini(STOCK_MAX, int(stock[v][c]) + 1)
	changed.emit()


func _gold() -> Node:
	return get_node("/root/GameData")


func xp_needed() -> int:
	return 80 + 60 * (level - 1)


func power() -> float:
	return 1.0 + 0.08 * float(level - 1)


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_needed() and level < 30:
		xp -= xp_needed()
		level += 1
		leveled.emit(level)
		toast.emit("Seviye %d! Can ve saldırı arttı." % level)
		set_stat("level", level)
	changed.emit()


func add_stat(key: String, amount: int = 1) -> void:
	set_stat(key, int(stats.get(key, 0)) + amount)


func set_stat(key: String, value: int) -> void:
	stats[key] = value
	_claim_completed_quests()
	changed.emit()


func _claim_completed_quests() -> void:
	for q: Dictionary in QUESTS:
		if int(stats.get(q["stat"], 0)) >= int(q["goal"]) and not claimed.has(q["id"]):
			claimed.append(q["id"])
			_gold().call("add_resource", 0, int(q["gold"]))
			toast.emit("Görev tamam: %s  +%d altın" % [q["text"], q["gold"]])


# --- Tarım ---------------------------------------------------------------

func plot_state(id: String) -> Dictionary:
	if not plots.has(id):
		return {"crop": "", "ratio": 0.0}
	var p: Dictionary = plots[id]
	var ratio: float = clampf((Time.get_unix_time_from_system() - float(p["at"])) / float(CROPS[p["crop"]]["grow"]), 0.0, 1.0)
	return {"crop": p["crop"], "ratio": ratio}


func plant(id: String, crop: String) -> bool:
	if plots.has(id) or not CROPS.has(crop) or not bool(_gold().call("spend_resource", 0, int(CROPS[crop]["seed"]))):
		return false
	plots[id] = {"crop": crop, "at": Time.get_unix_time_from_system()}
	changed.emit()
	return true


func harvest(id: String) -> String:
	var state: Dictionary = plot_state(id)
	if state["crop"] == "" or float(state["ratio"]) < 1.0:
		return ""
	var crop: String = state["crop"]
	var count: int = mini(int(CROPS[crop]["yield"]), BAG_MAX - int(goods[crop]))
	if count <= 0:
		toast.emit("Çanta dolu, önce pazarda sat.")
		return ""
	goods[crop] = int(goods[crop]) + count
	plots.erase(id)
	add_stat("harvest")
	add_xp(8)
	return "+%d %s" % [count, CROPS[crop]["name"]]


# --- Ticaret -------------------------------------------------------------

func sell_price(village: String, crop: String) -> int:
	if crop == "balik":
		return int(FISH_PRICES.get(village, 0))
	if not VILLAGES.has(village) or not CROPS.has(crop):
		return 0
	return roundi(float(CROPS[crop]["price"]) * float(VILLAGES[village]["mult"][crop]))


func buy_price(village: String, crop: String) -> int:
	if not VILLAGES.has(village) or not CROPS.has(crop):
		return 0
	return ceili(float(CROPS[crop]["price"]) * float(VILLAGES[village]["mult"][crop]) * 1.3)


func sell(village: String, crop: String, amount: int) -> int:
	if amount <= 0 or not VILLAGES.has(village) or not goods.has(crop):
		return 0
	var n: int = mini(amount, int(goods[crop]))
	if n <= 0:
		return 0
	goods[crop] = int(goods[crop]) - n
	var total: int = n * sell_price(village, crop)
	if total <= 0:
		goods[crop] = int(goods[crop]) + n
		return 0
	_gold().call("add_resource", 0, total)
	add_stat("sold", n)
	return total


func add_goods(item: String, amount: int) -> int:
	if amount <= 0 or (not CROPS.has(item) and item != "balik"):
		return 0
	var current: int = int(goods.get(item, 0))
	var added: int = mini(amount, maxi(0, BAG_MAX - current))
	if added <= 0:
		return 0
	goods[item] = current + added
	changed.emit()
	return added


func claim_daily_reward() -> bool:
	var date: Dictionary = Time.get_date_dict_from_system()
	var today: String = "%04d-%02d-%02d" % [date["year"], date["month"], date["day"]]
	var config := ConfigFile.new()
	if config.load(DAILY_REWARD_PATH) not in [OK, ERR_FILE_NOT_FOUND]:
		push_error("Günlük ödül kaydı okunamadı.")
		return false
	if str(config.get_value("gunluk", "son_tarih", "")) == today:
		return false
	config.set_value("gunluk", "son_tarih", today)
	var err: Error = config.save(DAILY_REWARD_PATH)
	if err != OK:
		push_error("Günlük ödül kaydedilemedi: %s" % error_string(err))
		return false
	_gold().call("add_resource", 0, DAILY_REWARD_GOLD)
	var conquest: Node = get_tree().get_first_node_in_group("conquest")
	if conquest != null:
		conquest.call("save_game")
	return true


func buy(village: String, crop: String) -> bool:
	if int(stock[village][crop]) <= 0 or int(goods[crop]) >= BAG_MAX:
		return false
	if not bool(_gold().call("spend_resource", 0, buy_price(village, crop))):
		return false
	stock[village][crop] = int(stock[village][crop]) - 1
	goods[crop] = int(goods[crop]) + 1
	changed.emit()
	return true


func consume(crop: String) -> bool:
	if int(goods[crop]) <= 0:
		return false
	goods[crop] = int(goods[crop]) - 1
	changed.emit()
	return true


# --- Hikâye --------------------------------------------------------------

func _story_met(need: String) -> bool:
	if need == "":
		return true
	if need == "harvest":
		return int(stats["harvest"]) > 0
	var manager: Node = get_tree().get_first_node_in_group("conquest")
	if manager == null:
		return false
	for id: String in need.trim_prefix("castle:").split(","):
		if not (manager.get("conquered") as Array).has(id):
			return false
	return true


func story_goal() -> String:
	return "" if story >= STORY.size() else str(STORY[story]["goal"])


func story_ready(npc: String) -> bool:
	return story < STORY.size() and STORY[story]["npc"] == npc and _story_met(STORY[story]["need"])


# Köylüyle konuş: bekleyen görev varsa ilerlet, yoksa sohbet
func talk(npc: String) -> Dictionary:
	if story_ready(npc):
		var step: Dictionary = STORY[story]
		story += 1
		_gold().call("add_resource", 0, int(step["gold"]))
		toast.emit("Hikâye ilerledi: +%d altın" % int(step["gold"]))
		add_xp(40)
		return {"lines": step["lines"]}
	var chat: Dictionary = {
		"han": "Gök Taşlarına dokun, haritadan göz açıp kapayınca gidersin.",
		"bozkurt": "Burada buğday pahalıya gider. Keteni ise Akça'da sat.",
		"akca": "Kavun ve keten bizde iyi para eder, buğdayı bizden ucuza al.",
	}
	var lines: Array = [chat.get(npc, "Yolun açık olsun.")]
	if story < STORY.size():
		lines.append("Sıradaki iş: %s." % story_goal())
	return {"lines": lines}


# --- Silah geliştirme ----------------------------------------------------

func weapon_cost(hero: String) -> int:
	return 90 * int(weapons.get(hero, 1))


func weapon_power(hero: String) -> float:
	return 1.0 + 0.12 * float(int(weapons.get(hero, 1)) - 1)


func upgrade_weapon(hero: String) -> bool:
	if int(weapons[hero]) >= 10 or not bool(_gold().call("spend_resource", 0, weapon_cost(hero))):
		return false
	weapons[hero] = int(weapons[hero]) + 1
	changed.emit()
	return true


# --- Sandık ve kayıt -----------------------------------------------------

func open_chest(index: int) -> void:
	if chests.has(index):
		return
	chests.append(index)
	var gold: int = 40 + (index % 4) * 20
	_gold().call("add_resource", 0, gold)
	toast.emit("Hazine: +%d altın" % gold)
	add_stat("chest")
	add_xp(25)


func to_dict() -> Dictionary:
	return {"level": level, "xp": xp, "goods": goods, "plots": plots, "stock": stock,
		"chests": chests, "stats": stats, "claimed": claimed, "story": story, "waypoints": waypoints, "weapons": weapons}


func from_dict(d: Dictionary) -> void:
	reset()
	level = clampi(int(d.get("level", 1)), 1, 30)
	xp = maxi(0, int(d.get("xp", 0)))
	var saved_goods: Variant = d.get("goods", {})
	if saved_goods is Dictionary:
		for key: Variant in saved_goods:
			var crop: String = str(key)
			if CROPS.has(crop) or crop == "balik":
				goods[crop] = maxi(0, int(saved_goods[key]))
	var saved_plots: Variant = d.get("plots", {})
	if saved_plots is Dictionary:
		for key: Variant in saved_plots:
			var plot: Variant = saved_plots[key]
			if not (plot is Dictionary):
				continue
			var crop: String = str(plot.get("crop", ""))
			var planted_at: Variant = plot.get("at", null)
			if CROPS.has(crop) and (planted_at is int or planted_at is float):
				plots[str(key)] = {"crop": crop, "at": float(planted_at)}
	var saved_stock: Variant = d.get("stock", {})
	if saved_stock is Dictionary:
		for village_key: Variant in saved_stock:
			var village: String = str(village_key)
			var village_stock: Variant = saved_stock[village_key]
			if not VILLAGES.has(village) or not (village_stock is Dictionary):
				continue
			for crop_key: Variant in village_stock:
				var crop: String = str(crop_key)
				if CROPS.has(crop):
					stock[village][crop] = clampi(int(village_stock[crop_key]), 0, STOCK_MAX)
	var saved_chests: Variant = d.get("chests", [])
	if saved_chests is Array:
		for index: Variant in saved_chests:
			if (index is int or index is float) and not chests.has(int(index)):
				chests.append(int(index))
	var saved_stats: Variant = d.get("stats", {})
	if saved_stats is Dictionary:
		for key: Variant in saved_stats:
			stats[str(key)] = maxi(0, int(saved_stats[key]))
	var saved_claimed: Variant = d.get("claimed", [])
	if saved_claimed is Array:
		for quest_id: Variant in saved_claimed:
			for quest: Dictionary in QUESTS:
				if quest["id"] == str(quest_id) and not claimed.has(str(quest_id)):
					claimed.append(str(quest_id))
					break
	story = clampi(int(d.get("story", 0)), 0, STORY.size())
	var saved_waypoints: Variant = d.get("waypoints", ["han"])
	if saved_waypoints is Array:
		waypoints.clear()
		for waypoint: Variant in saved_waypoints:
			waypoints.append(str(waypoint))
	var saved_weapons: Variant = d.get("weapons", {})
	if saved_weapons is Dictionary:
		for key: Variant in saved_weapons:
			var hero: String = str(key)
			if weapons.has(hero):
				weapons[hero] = clampi(int(saved_weapons[key]), 1, 10)
	_claim_completed_quests()
	changed.emit()
