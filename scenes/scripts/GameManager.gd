extends Node
## GameManager — Bozkır Destanı · Orta Asya Türklüğü
## Autoload: tüm sahnelerden erişilen global oyun durumu

# ── Oyuncu ────────────────────────────────────────────────────────────────────
var player : Dictionary = {
	"name":      "Alper Bey",
	"altin":     500,
	"yiyecek":   300,
	"savascı":   120,
	"at":        40,
	"moral":     85,
	"world_pos": Vector2(200.0, 300.0),
}

var player_seviye : int   = 1
var player_exp    : int   = 0
var exp_gereken   : int   = 500

var gun           : int   = 1
var gun_timer     : float = 0.0
const GUN_DUR     : float = 9.0

# ── Envanter ──────────────────────────────────────────────────────────────────
var envanter      : Array = []   # Array of Dictionary
var donanim       : Dictionary = {
	"silah":  "",
	"kalkan": "",
	"zırh":   "",
	"miğfer": "",
}
var ata_binildi   : bool = false

# Sahaya düşmüş eşyalar
var dunya_esyalari : Array = []

# Gün saati (0–24, görsel gece/gündüz için)
var gun_saati     : float = 8.0
const SAAT_HIZ    : float = 2.4   # gerçek saniye başına oyun-içi saat

# ── Eşya veritabanı ───────────────────────────────────────────────────────────
const ESYA_DB : Dictionary = {
	"demir_kilic": {
		"isim": "Demir Kılıç", "ikon": "⚔", "tur": "silah",
		"saldir": 15, "savunma": 0, "deger": 100,
		"aciklama": "Sıradan bir demir kılıç.",
	},
	"goc_yay": {
		"isim": "Göçer Yayı", "ikon": "🏹", "tur": "silah",
		"saldir": 22, "savunma": 0, "deger": 150,
		"aciklama": "Uzak mesafeli göçer yayı.",
	},
	"mizrak": {
		"isim": "Bozkır Mızrağı", "ikon": "🗡", "tur": "silah",
		"saldir": 18, "savunma": 2, "deger": 120,
		"aciklama": "Atlı savaşçının mızrağı.",
	},
	"altun_kilic": {
		"isim": "Altun Kılıç", "ikon": "✨⚔", "tur": "silah",
		"saldir": 35, "savunma": 0, "deger": 800,
		"aciklama": "Efsanevi Türk altın kılıcı.",
	},
	"ahsap_kalkan": {
		"isim": "Ahşap Kalkan", "ikon": "🛡", "tur": "kalkan",
		"saldir": 0, "savunma": 10, "deger": 80,
		"aciklama": "Sıradan ahşap kalkan.",
	},
	"demir_kalkan": {
		"isim": "Demir Kalkan", "ikon": "🛡", "tur": "kalkan",
		"saldir": 0, "savunma": 22, "deger": 250,
		"aciklama": "Ağır ama sağlam.",
	},
	"deri_zirh": {
		"isim": "Deri Zırh", "ikon": "🧥", "tur": "zırh",
		"saldir": 0, "savunma": 8, "deger": 90,
		"aciklama": "Hafif deri zırh.",
	},
	"halka_zirh": {
		"isim": "Halka Zırh", "ikon": "🧥", "tur": "zırh",
		"saldir": 0, "savunma": 20, "deger": 400,
		"aciklama": "Demir halka zırh, orta ağırlık.",
	},
	"börk": {
		"isim": "Börk", "ikon": "🪖", "tur": "miğfer",
		"saldir": 0, "savunma": 5, "deger": 60,
		"aciklama": "Türk savaşçısının börk başlığı.",
	},
	"demir_migfer": {
		"isim": "Demir Miğfer", "ikon": "🪖", "tur": "miğfer",
		"saldir": 0, "savunma": 14, "deger": 280,
		"aciklama": "Sağlam demir miğfer.",
	},
	"yiyecek_torbasi": {
		"isim": "Yiyecek Torbası", "ikon": "🎒", "tur": "tuketim",
		"yiyecek": 120, "deger": 50,
		"aciklama": "+120 yiyecek sağlar.",
	},
	"sifa_otu": {
		"isim": "Şifa Otu", "ikon": "🌿", "tur": "tuketim",
		"moral": 25, "deger": 40,
		"aciklama": "+25 moral sağlar.",
	},
	"altin_kese": {
		"isim": "Altın Kese", "ikon": "💰", "tur": "tuketim",
		"altin": 200, "deger": 200,
		"aciklama": "+200 altın sağlar.",
	},
	"bozkurt_pencesi": {
		"isim": "Bozkurt Pençesi", "ikon": "🐾", "tur": "ozel",
		"saldir": 8, "moral_bonus": 15, "deger": 350,
		"aciklama": "Bozkurt'tan alınan kutsal pençe. +8 saldırı, +15 moral.",
	},
	"umay_kolyesi": {
		"isim": "Umay Kolyesi", "ikon": "🌸", "tur": "ozel",
		"savunma": 12, "yiyecek_bonus": 50, "deger": 500,
		"aciklama": "Umay Ana'nın kolyesi. +12 savunma, her gün +50 yiyecek.",
	},
}

# ── Obalar ────────────────────────────────────────────────────────────────────
var obalar : Dictionary = {
	"ana_oba": {
		"name": "Ana Oba", "sahip": "turk",
		"pos": Vector2(200, 300), "savascı": 80, "gelir": 50,
		"ikon": "🏕", "seviye": 1, "saglik": 100, "max_saglik": 100,
	},
	"oguz": {
		"name": "Oğuzlar Obası", "sahip": "turk",
		"pos": Vector2(380, 195), "savascı": 150, "gelir": 80,
		"ikon": "🏕", "seviye": 1, "saglik": 100, "max_saglik": 100,
	},
	"kipcak": {
		"name": "Kıpçaklar Obası", "sahip": "turk",
		"pos": Vector2(580, 175), "savascı": 200, "gelir": 90,
		"ikon": "🏕", "seviye": 1, "saglik": 100, "max_saglik": 100,
	},
	"karluk": {
		"name": "Karluklar Obası", "sahip": "turk",
		"pos": Vector2(720, 280), "savascı": 130, "gelir": 70,
		"ikon": "🏕", "seviye": 1, "saglik": 100, "max_saglik": 100,
	},
	"uygur": {
		"name": "Uygurlar Obası", "sahip": "turk",
		"pos": Vector2(640, 420), "savascı": 160, "gelir": 95,
		"ikon": "🏕", "seviye": 1, "saglik": 100, "max_saglik": 100,
	},
	"kirgiz": {
		"name": "Kırgızlar Obası", "sahip": "turk",
		"pos": Vector2(140, 420), "savascı": 110, "gelir": 60,
		"ikon": "🏕", "seviye": 1, "saglik": 100, "max_saglik": 100,
	},
}

# ── Yaratıklar ────────────────────────────────────────────────────────────────
var yaratiklar : Array = []

# ── Renk haritası ─────────────────────────────────────────────────────────────
var tur_color : Dictionary = {
	"tepegoz":   Color(0.75, 0.35, 0.10),
	"ejderha":   Color(0.85, 0.10, 0.10),
	"azdaha":    Color(0.40, 0.72, 0.12),
	"konakayan": Color(0.20, 0.20, 0.22),
	"dev":       Color(0.65, 0.50, 0.20),
	"albasti":   Color(0.62, 0.22, 0.78),
	"erlik":     Color(0.40, 0.05, 0.50),
	"kamcidev":  Color(0.70, 0.25, 0.05),
	"bozkurt":   Color(0.90, 0.90, 0.82),
	"umay":      Color(0.92, 0.80, 0.20),
	"bilge":     Color(0.88, 0.78, 0.55),
	"kayra":     Color(0.30, 0.60, 0.95),
}

# ── Savaş ─────────────────────────────────────────────────────────────────────
var pending_battle : Dictionary = {}
var battle_result  : Dictionary = {}
var bekleyen_olay  : Dictionary = {}

# ── Ayarlar ───────────────────────────────────────────────────────────────────
var ayarlar : Dictionary = {
	"ses_muzik":  80,
	"ses_efekt":  90,
	"titresim":   true,
	"dil":        "Türkçe",
	"joystick_boyut": 1.0,
}

# ── Oba yükseltme maliyeti ────────────────────────────────────────────────────
const OBA_YUKSELME_MALIYETI : Array[int] = [0, 300, 700]

# ── _ready ────────────────────────────────────────────────────────────────────
func _ready() -> void:
	_yaratiklar_sifirla()
	_dunya_esyalari_olustur()

# ── Temel fonksiyonlar ────────────────────────────────────────────────────────
func toplam_savascı() -> int:
	return int(player["savascı"])

func altin_harca(miktar: int) -> bool:
	if int(player["altin"]) >= miktar:
		player["altin"] = int(player["altin"]) - miktar
		return true
	return false

func altin_ekle(miktar: int) -> void:
	player["altin"] = int(player["altin"]) + miktar

func kayip_ver(yuzde: float) -> void:
	player["savascı"] = maxi(0, int(int(player["savascı"]) * (1.0 - yuzde)))
	player["at"]      = maxi(0, int(int(player["at"])      * (1.0 - yuzde * 0.5)))
	player["moral"]   = maxi(0, int(player["moral"]) - 10)

func gelir_topla() -> int:
	var toplam : int = 0
	for oba_key : String in obalar:
		var oba : Dictionary = obalar[oba_key]
		var saglik_oran : float = float(int(oba["saglik"])) / float(int(oba["max_saglik"]))
		var efektif_gelir : int = int(float(int(oba["gelir"])) * saglik_oran)
		toplam += efektif_gelir
	# Umay kolyesi bonusu
	if donanim.get("ozel", "") == "umay_kolyesi":
		var yf : int = ESYA_DB["umay_kolyesi"].get("yiyecek_bonus", 0)
		player["yiyecek"] = int(player["yiyecek"]) + yf
	altin_ekle(toplam)
	return toplam

func yaratik_bul(yid: String) -> Dictionary:
	for y : Dictionary in yaratiklar:
		if y["id"] == yid:
			return y
	return {}

func yaratik_sil(yid: String) -> void:
	var yeni : Array = []
	for y : Dictionary in yaratiklar:
		if y["id"] != yid:
			yeni.append(y)
	yaratiklar = yeni

func en_yakin_oba() -> Vector2:
	var pp : Vector2 = player["world_pos"]
	var best := Vector2(200.0, 300.0)
	var bd   := 999999.0
	for oba_key : String in obalar:
		var oba : Dictionary = obalar[oba_key]
		var d : float = pp.distance_to(oba["pos"])
		if d < bd:
			bd   = d
			best = oba["pos"]
	return best

func bereket_ver(yid: String) -> String:
	var y : Dictionary = yaratik_bul(yid)
	if y.is_empty() or not y.has("bereket"):
		return ""
	var b     : Dictionary = y["bereket"]
	var mesaj : String = ""
	if b.has("savascı"):
		player["savascı"] = int(player["savascı"]) + int(b["savascı"])
		mesaj += "+%d savaşçı " % int(b["savascı"])
	if b.has("altin"):
		altin_ekle(int(b["altin"]))
		mesaj += "+%d altın " % int(b["altin"])
	if b.has("yiyecek"):
		player["yiyecek"] = int(player["yiyecek"]) + int(b["yiyecek"])
		mesaj += "+%d yiyecek " % int(b["yiyecek"])
	if b.has("moral"):
		player["moral"] = mini(100, int(player["moral"]) + int(b["moral"]))
		mesaj += "+%d moral " % int(b["moral"])
	if b.has("esya"):
		var eid : String = str(b["esya"])
		envantere_ekle(eid, 1)
		mesaj += "+%s " % str(ESYA_DB.get(eid, {}).get("isim", eid))
	exp_kazan(int(y.get("exp_odul", 50)))
	yaratik_sil(yid)
	return mesaj.strip_edges()

# ── Seviye sistemi ────────────────────────────────────────────────────────────
func exp_kazan(miktar: int) -> String:
	player_exp += miktar
	var mesaj : String = ""
	while player_exp >= exp_gereken:
		player_exp    -= exp_gereken
		player_seviye += 1
		exp_gereken    = int(float(exp_gereken) * 1.5)
		player["savascı"] = int(player["savascı"]) + 20
		player["at"]      = int(player["at"]) + 5
		player["moral"]   = mini(100, int(player["moral"]) + 15)
		mesaj = "⬆ SEVİYE %d! +20 savaşçı, +5 at, +15 moral" % player_seviye
	return mesaj

# ── Oba yükseltme ─────────────────────────────────────────────────────────────
func oba_yukseltilebilir_mi(oid: String) -> bool:
	if not obalar.has(oid):
		return false
	var oba : Dictionary = obalar[oid]
	var sev : int = int(oba["seviye"])
	if sev >= 3:
		return false
	return int(player["altin"]) >= OBA_YUKSELME_MALIYETI[sev]

func oba_yukselт(oid: String) -> String:
	if not obalar.has(oid):
		return ""
	var oba : Dictionary = obalar[oid]
	var sev : int = int(oba["seviye"])
	if sev >= 3:
		return "Oba zaten en yüksek seviyede!"
	var maliyet : int = OBA_YUKSELME_MALIYETI[sev]
	if not altin_harca(maliyet):
		return "Altın yetmez! (%d gerek)" % maliyet
	oba["seviye"]     = sev + 1
	oba["gelir"]      = int(oba["gelir"])      + 40
	oba["savascı"]    = int(oba["savascı"])    + 50
	oba["max_saglik"] = int(oba["max_saglik"]) + 50
	oba["saglik"]     = int(oba["saglik"])     + 50
	exp_kazan(80)
	return "🏕 %s Seviye %d! +40 gelir, +50 asker" % [str(oba["name"]), sev + 1]

# ── Düşman akını ──────────────────────────────────────────────────────────────
func dusman_akini() -> Dictionary:
	var aktif_dusmanlar : Array = []
	for y : Dictionary in yaratiklar:
		if bool(y["hostile"]):
			aktif_dusmanlar.append(y)
	if aktif_dusmanlar.is_empty():
		return {}
	var oba_keys : Array = obalar.keys()
	var hedef_oid : String = str(oba_keys[randi() % oba_keys.size()])
	var hedef_oba : Dictionary = obalar[hedef_oid]
	var raider    : Dictionary = aktif_dusmanlar[randi() % aktif_dusmanlar.size()]
	var hasar : int = int(float(int(raider["guc"])) * 0.12 * (1.0 + float(gun) * 0.02))
	hasar = mini(hasar, int(hedef_oba["saglik"]))
	hedef_oba["saglik"] = maxi(0, int(hedef_oba["saglik"]) - hasar)
	return {
		"oba_adi":    str(hedef_oba["name"]),
		"raider_adi": str(raider["name"]),
		"hasar":      hasar,
	}

# ── Günlük rastgele olay ──────────────────────────────────────────────────────
func rastgele_olay() -> Dictionary:
	var r : int = randi() % 12
	match r:
		0, 1:
			var bonus : int = 80 + randi() % 120
			altin_ekle(bonus)
			return {"tip": "iyi", "mesaj": "🐎 Tüccarlar geçti! +%d altın" % bonus}
		2:
			var bonus : int = 30 + randi() % 50
			player["yiyecek"] = int(player["yiyecek"]) + bonus
			return {"tip": "iyi", "mesaj": "🌾 Bereketli hasat! +%d yiyecek" % bonus}
		3:
			var bonus : int = 10 + randi() % 25
			player["savascı"] = int(player["savascı"]) + bonus
			return {"tip": "iyi", "mesaj": "🪖 Gönüllüler katıldı! +%d savaşçı" % bonus}
		4:
			var kayip : int = 20 + randi() % 40
			player["yiyecek"] = maxi(0, int(player["yiyecek"]) - kayip)
			return {"tip": "kotu", "mesaj": "🌪 Kum fırtınası! -%d yiyecek" % kayip}
		5:
			var kayip : int = 5 + randi() % 15
			player["savascı"] = maxi(0, int(player["savascı"]) - kayip)
			return {"tip": "kotu", "mesaj": "💨 Askerler firar etti! -%d savaşçı" % kayip}
		6:
			# Yerde eşya bırak
			_sahaya_esya_birak()
			return {"tip": "iyi", "mesaj": "✨ Bozkırda bir şey parladı! Yaklaş."}
		7:
			var bonus : int = 15 + randi() % 30
			player["moral"] = mini(100, int(player["moral"]) + bonus)
			return {"tip": "iyi", "mesaj": "🎵 Ozan şarkı söyledi! +%d moral" % bonus}
		_:
			return {}

func _sahaya_esya_birak() -> void:
	var aday_ids : Array[String] = [
		"demir_kilic", "goc_yay", "ahsap_kalkan", "deri_zirh",
		"yiyecek_torbasi", "sifa_otu", "altin_kese", "börk",
	]
	var eid : String = aday_ids[randi() % aday_ids.size()]
	var pp : Vector2 = player["world_pos"]
	var offset := Vector2(float(randi() % 120 - 60), float(randi() % 120 - 60))
	dunya_esyalari.append({
		"id": eid + "_" + str(randi()),
		"esya_id": eid,
		"pos": (pp + offset).clamp(Vector2(20, 20), Vector2(880, 680)),
	})

# ── Envanter ──────────────────────────────────────────────────────────────────
func envantere_ekle(esya_id: String, adet: int = 1) -> void:
	for slot : Dictionary in envanter:
		if str(slot["id"]) == esya_id:
			slot["adet"] = int(slot["adet"]) + adet
			return
	envanter.append({"id": esya_id, "adet": adet})

func envanterdeki_adet(esya_id: String) -> int:
	for slot : Dictionary in envanter:
		if str(slot["id"]) == esya_id:
			return int(slot["adet"])
	return 0

func esya_kullan(esya_id: String) -> String:
	if not ESYA_DB.has(esya_id):
		return ""
	var esya : Dictionary = ESYA_DB[esya_id]
	var tur : String = str(esya.get("tur", ""))
	if tur == "tuketim":
		# Tükenilebilir
		var adet : int = envanterdeki_adet(esya_id)
		if adet <= 0:
			return "Envanterde yok!"
		# Kullan
		if esya.has("yiyecek"):
			player["yiyecek"] = int(player["yiyecek"]) + int(esya["yiyecek"])
		if esya.has("moral"):
			player["moral"] = mini(100, int(player["moral"]) + int(esya["moral"]))
		if esya.has("altin"):
			altin_ekle(int(esya["altin"]))
		# Adeti düşür
		for slot : Dictionary in envanter:
			if str(slot["id"]) == esya_id:
				slot["adet"] = int(slot["adet"]) - 1
				if int(slot["adet"]) <= 0:
					envanter.erase(slot)
				break
		return "✅ %s kullanıldı!" % str(esya["isim"])
	else:
		# Kuşanılabilir
		return esya_kusan(esya_id)

func esya_kusan(esya_id: String) -> String:
	if not ESYA_DB.has(esya_id):
		return ""
	var esya : Dictionary = ESYA_DB[esya_id]
	var tur : String = str(esya.get("tur", ""))
	var slot_adi : String = ""
	match tur:
		"silah":  slot_adi = "silah"
		"kalkan": slot_adi = "kalkan"
		"zırh":   slot_adi = "zırh"
		"miğfer": slot_adi = "miğfer"
		"ozel":   slot_adi = "ozel"
		_: return "Bu eşya kuşanılamaz."
	donanim[slot_adi] = esya_id
	return "🗡 %s kuşanıldı!" % str(esya["isim"])

func esya_al(world_id: String) -> String:
	var idx : int = -1
	for i : int in range(dunya_esyalari.size()):
		var de : Dictionary = dunya_esyalari[i]
		if str(de["id"]) == world_id:
			idx = i
			break
	if idx < 0:
		return ""
	var de : Dictionary = dunya_esyalari[idx]
	var eid : String = str(de["esya_id"])
	envantere_ekle(eid, 1)
	dunya_esyalari.remove_at(idx)
	if ESYA_DB.has(eid):
		return "📦 %s alındı!" % str(ESYA_DB[eid]["isim"])
	return "📦 Eşya alındı!"

# ── Savaş XP ──────────────────────────────────────────────────────────────────
func savas_exp_kazan(enemy_id: String, kazanildi: bool) -> String:
	if not kazanildi:
		return ""
	var y : Dictionary = yaratik_bul(enemy_id)
	if y.is_empty():
		return ""
	return exp_kazan(int(y.get("exp_odul", 50)))

# ── Toplam saldırı / savunma (ekipmanlı) ──────────────────────────────────────
func toplam_saldir() -> int:
	var base : int = 20 + player_seviye * 5
	var slot : String = str(donanim.get("silah", ""))
	if slot != "" and ESYA_DB.has(slot):
		base += int(ESYA_DB[slot].get("saldir", 0))
	slot = str(donanim.get("ozel", ""))
	if slot != "" and ESYA_DB.has(slot):
		base += int(ESYA_DB[slot].get("saldir", 0))
	return base

func toplam_savunma() -> int:
	var base : int = 10 + player_seviye * 3
	for sl : String in ["kalkan", "zırh", "miğfer", "ozel"]:
		var sid : String = str(donanim.get(sl, ""))
		if sid != "" and ESYA_DB.has(sid):
			base += int(ESYA_DB[sid].get("savunma", 0))
	return base

func hareket_hizi() -> float:
	return 180.0 if ata_binildi else 105.0

# ── Yardımcı ──────────────────────────────────────────────────────────────────
func mini(a: int, b: int) -> int:
	return a if a < b else b

func maxi(a: int, b: int) -> int:
	return a if a > b else b

# ── Oyunu sıfırla ─────────────────────────────────────────────────────────────
func sifirla() -> void:
	player = {
		"name": "Alper Bey", "altin": 500, "yiyecek": 300,
		"savascı": 120, "at": 40, "moral": 85,
		"world_pos": Vector2(200.0, 300.0),
	}
	player_seviye  = 1
	player_exp     = 0
	exp_gereken    = 500
	gun            = 1
	gun_timer      = 0.0
	gun_saati      = 8.0
	ata_binildi    = false
	envanter       = []
	donanim        = {"silah": "", "kalkan": "", "zırh": "", "miğfer": ""}
	dunya_esyalari = []
	pending_battle = {}
	battle_result  = {}
	bekleyen_olay  = {}
	# Başlangıç eşyaları
	envantere_ekle("demir_kilic", 1)
	envantere_ekle("ahsap_kalkan", 1)
	envantere_ekle("yiyecek_torbasi", 2)
	_yaratiklar_sifirla()
	_obalar_sifirla()
	_dunya_esyalari_olustur()

func _yaratiklar_sifirla() -> void:
	yaratiklar = [
		{
			"id": "tepegoz", "tur": "tepegoz", "name": "Tepegöz",
			"pos": Vector2(330, 370), "guc": 280, "speed": 28.0, "hostile": true,
			"patrol": [Vector2(330,370), Vector2(370,330), Vector2(295,350)],
			"patrol_idx": 0, "exp_odul": 150,
			"aciklama": "Tek gözlü bozkır devi. Yavaş ama yıkıcı.",
		},
		{
			"id": "ejderha", "tur": "ejderha", "name": "Ejderha",
			"pos": Vector2(760, 345), "guc": 850, "speed": 20.0, "hostile": true,
			"patrol": [Vector2(760,345), Vector2(800,310), Vector2(730,380)],
			"patrol_idx": 0, "exp_odul": 1000,
			"aciklama": "Bozkırın ateş ejderi. ANA DÜŞMAN!",
		},
		{
			"id": "azdaha", "tur": "azdaha", "name": "Azdaha",
			"pos": Vector2(490, 285), "guc": 420, "speed": 24.0, "hostile": true,
			"patrol": [Vector2(490,285), Vector2(530,260), Vector2(460,310)],
			"patrol_idx": 0, "exp_odul": 220,
			"aciklama": "Kötü ruhun dev yılanı. Zehirli ve sinsi.",
		},
		{
			"id": "konakayan", "tur": "konakayan", "name": "Konakayan",
			"pos": Vector2(230, 175), "guc": 190, "speed": 48.0, "hostile": true,
			"patrol": [Vector2(230,175), Vector2(265,145), Vector2(200,160)],
			"patrol_idx": 0, "exp_odul": 100,
			"aciklama": "Karanlık kara kurt. Çok hızlı ve tehlikeli.",
		},
		{
			"id": "dev_ata", "tur": "dev", "name": "Dev Ata",
			"pos": Vector2(555, 460), "guc": 550, "speed": 18.0, "hostile": true,
			"patrol": [Vector2(555,460), Vector2(595,430), Vector2(520,490)],
			"patrol_idx": 0, "exp_odul": 300,
			"aciklama": "Çöl derinliklerinden çıkan kum devi.",
		},
		{
			"id": "albasti", "tur": "albasti", "name": "Albastı",
			"pos": Vector2(440, 500), "guc": 160, "speed": 35.0, "hostile": true,
			"patrol": [Vector2(440,500), Vector2(475,475), Vector2(410,520)],
			"patrol_idx": 0, "exp_odul": 80,
			"aciklama": "Gece çıkan kötü ruh. Zayıf ama hızlı.",
		},
		{
			"id": "erlik", "tur": "erlik", "name": "Erlik'in Gölgesi",
			"pos": Vector2(680, 540), "guc": 380, "speed": 30.0, "hostile": true,
			"patrol": [Vector2(680,540), Vector2(720,510), Vector2(650,570)],
			"patrol_idx": 0, "exp_odul": 200,
			"aciklama": "Yeraltı tanrısı Erlik'in karanlık ruhu.",
		},
		{
			"id": "kamcidev", "tur": "kamcidev", "name": "Kamçılı Dev",
			"pos": Vector2(310, 490), "guc": 320, "speed": 22.0, "hostile": true,
			"patrol": [Vector2(310,490), Vector2(350,460), Vector2(280,520)],
			"patrol_idx": 0, "exp_odul": 170,
			"aciklama": "Büyük kamçısıyla vuran bozkır devi.",
		},
		{
			"id": "bozkurt", "tur": "bozkurt", "name": "Bozkurt",
			"pos": Vector2(285, 245), "guc": 0, "speed": 0.0, "hostile": false,
			"patrol": [Vector2(285,245)], "patrol_idx": 0, "exp_odul": 60,
			"aciklama": "Türk'ün kutsal rehberi. Yaklaş ve güç al.",
			"bereket": {"savascı": 50, "moral": 15, "esya": "bozkurt_pencesi"},
		},
		{
			"id": "umay_ana", "tur": "umay", "name": "Umay Ana",
			"pos": Vector2(455, 355), "guc": 0, "speed": 0.0, "hostile": false,
			"patrol": [Vector2(455,355)], "patrol_idx": 0, "exp_odul": 120,
			"aciklama": "Tanrıça ve koruyucu ana. İyileştirir, çoğaltır.",
			"bereket": {"savascı": 80, "altin": 200, "moral": 20, "esya": "umay_kolyesi"},
		},
		{
			"id": "ak_sakalli", "tur": "bilge", "name": "Ak Sakallı İhtiyar",
			"pos": Vector2(375, 455), "guc": 0, "speed": 0.0, "hostile": false,
			"patrol": [Vector2(375,455)], "patrol_idx": 0, "exp_odul": 100,
			"aciklama": "Ülgen'in elçisi. Bilgeliği ve altını boldur.",
			"bereket": {"altin": 600, "yiyecek": 150},
		},
		{
			"id": "kayra", "tur": "kayra", "name": "Kayra Han Elçisi",
			"pos": Vector2(170, 155), "guc": 0, "speed": 0.0, "hostile": false,
			"patrol": [Vector2(170,155)], "patrol_idx": 0, "exp_odul": 200,
			"aciklama": "Gök tanrısı Kayra Han'ın elçisi. Güçlü bereket verir.",
			"bereket": {"savascı": 120, "altin": 400, "moral": 30},
		},
	]

func _obalar_sifirla() -> void:
	for oid : String in obalar:
		obalar[oid]["seviye"]     = 1
		obalar[oid]["saglik"]     = 100
		obalar[oid]["max_saglik"] = 100
	obalar["ana_oba"]["gelir"]   = 50
	obalar["oguz"]["gelir"]      = 80
	obalar["kipcak"]["gelir"]    = 90
	obalar["karluk"]["gelir"]    = 70
	obalar["uygur"]["gelir"]     = 95
	obalar["kirgiz"]["gelir"]    = 60
	obalar["ana_oba"]["savascı"] = 80
	obalar["oguz"]["savascı"]    = 150
	obalar["kipcak"]["savascı"]  = 200
	obalar["karluk"]["savascı"]  = 130
	obalar["uygur"]["savascı"]   = 160
	obalar["kirgiz"]["savascı"]  = 110

func _dunya_esyalari_olustur() -> void:
	dunya_esyalari = []
	var baslangic_esyalari : Array[Dictionary] = [
		{"esya_id": "demir_kilic",   "pos": Vector2(260, 320)},
		{"esya_id": "ahsap_kalkan",  "pos": Vector2(350, 360)},
		{"esya_id": "sifa_otu",      "pos": Vector2(180, 380)},
		{"esya_id": "yiyecek_torbasi","pos": Vector2(430, 270)},
		{"esya_id": "altin_kese",    "pos": Vector2(520, 350)},
		{"esya_id": "goc_yay",       "pos": Vector2(620, 230)},
		{"esya_id": "deri_zirh",     "pos": Vector2(300, 460)},
		{"esya_id": "börk",          "pos": Vector2(480, 430)},
	]
	for i : int in range(baslangic_esyalari.size()):
		var b : Dictionary = baslangic_esyalari[i]
		dunya_esyalari.append({
			"id":      str(b["esya_id"]) + "_w" + str(i),
			"esya_id": str(b["esya_id"]),
			"pos":     Vector2(b["pos"]),
		})
