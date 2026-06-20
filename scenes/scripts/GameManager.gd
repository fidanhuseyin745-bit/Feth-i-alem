extends Node
## GameManager — Bozkır Destanı · Orta Asya Türklüğü
## Autoload: tüm sahnelerden erişilen global oyun durumu

# ── Oyuncu ────────────────────────────────────────────────────────────────────
var player := {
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

# ── Obalar ────────────────────────────────────────────────────────────────────
var obalar := {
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
var yaratiklar : Array = [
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
		"aciklama": "Bozkırın kahredici ateş ejderi. Ana tehdit.",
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
		"aciklama": "Karanlık kara kurt. Çok hızlı, tehlikeli.",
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
		"aciklama": "Gece çıkan kötü ruh. Zayıf ama çok süratlı.",
	},
	{
		"id": "bozkurt", "tur": "bozkurt", "name": "Bozkurt",
		"pos": Vector2(285, 245), "guc": 0, "speed": 0.0, "hostile": false,
		"patrol": [Vector2(285,245)], "patrol_idx": 0, "exp_odul": 60,
		"aciklama": "Türk'ün kutsal rehberi. Yaklaş ve güç al.",
		"bereket": {"savascı": 50, "moral": 15},
	},
	{
		"id": "umay_ana", "tur": "umay", "name": "Umay Ana",
		"pos": Vector2(455, 355), "guc": 0, "speed": 0.0, "hostile": false,
		"patrol": [Vector2(455,355)], "patrol_idx": 0, "exp_odul": 120,
		"aciklama": "Tanrıça ve koruyucu ana. İyileştirir, çoğaltır.",
		"bereket": {"savascı": 80, "altin": 200, "moral": 20},
	},
	{
		"id": "ak_sakalli", "tur": "bilge", "name": "Ak Sakallı İhtiyar",
		"pos": Vector2(375, 455), "guc": 0, "speed": 0.0, "hostile": false,
		"patrol": [Vector2(375,455)], "patrol_idx": 0, "exp_odul": 100,
		"aciklama": "Ülgen'in elçisi. Bilgeliği ve altını boldur.",
		"bereket": {"altin": 600, "yiyecek": 150},
	},
]

# ── Renk haritası ─────────────────────────────────────────────────────────────
var tur_color := {
	"tepegoz":   Color(0.75, 0.35, 0.10),
	"ejderha":   Color(0.85, 0.10, 0.10),
	"azdaha":    Color(0.40, 0.72, 0.12),
	"konakayan": Color(0.20, 0.20, 0.22),
	"dev":       Color(0.65, 0.50, 0.20),
	"albasti":   Color(0.62, 0.22, 0.78),
	"bozkurt":   Color(0.90, 0.90, 0.82),
	"umay":      Color(0.92, 0.80, 0.20),
	"bilge":     Color(0.88, 0.78, 0.55),
}

# ── Savaş ─────────────────────────────────────────────────────────────────────
var pending_battle : Dictionary = {}
var battle_result  : Dictionary = {}

# ── Rastgele olaylar ──────────────────────────────────────────────────────────
var bekleyen_olay  : Dictionary = {}

# ── Seviye yükseltme maliyeti (altın) ─────────────────────────────────────────
const OBA_YUKSELME_MALIYETI := [0, 300, 700]  # seviye 1→2 = 300, 2→3 = 700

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
	player["savascı"] = max(0, int(int(player["savascı"]) * (1.0 - yuzde)))
	player["at"]      = max(0, int(int(player["at"])      * (1.0 - yuzde * 0.5)))
	player["moral"]   = max(0, int(player["moral"]) - 10)

func gelir_topla() -> int:
	var toplam := 0
	for oba in obalar.values():
		var saglik_oran : float = float(int(oba["saglik"])) / float(int(oba["max_saglik"]))
		var efektif_gelir := int(float(int(oba["gelir"])) * saglik_oran)
		toplam += efektif_gelir
	altin_ekle(toplam)
	return toplam

func yaratik_bul(yid: String) -> Dictionary:
	for y in yaratiklar:
		if y["id"] == yid:
			return y
	return {}

func yaratik_sil(yid: String) -> void:
	yaratiklar = yaratiklar.filter(func(y): return y["id"] != yid)

func en_yakin_oba() -> Vector2:
	var pp  := Vector2(player["world_pos"])
	var best := Vector2(200.0, 300.0)
	var bd   := 999999.0
	for oba in obalar.values():
		var d := pp.distance_to(oba["pos"])
		if d < bd:
			bd   = d
			best = oba["pos"]
	return best

func bereket_ver(yid: String) -> String:
	var y := yaratik_bul(yid)
	if y.is_empty() or not y.has("bereket"):
		return ""
	var b     : Dictionary = y["bereket"]
	var mesaj := ""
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
		player["moral"] = min(100, int(player["moral"]) + int(b["moral"]))
		mesaj += "+%d moral " % int(b["moral"])
	exp_kazan(int(y.get("exp_odul", 50)))
	yaratik_sil(yid)
	return mesaj.strip_edges()

# ── Seviye sistemi ────────────────────────────────────────────────────────────
func exp_kazan(miktar: int) -> String:
	player_exp += miktar
	var mesaj := ""
	while player_exp >= exp_gereken:
		player_exp    -= exp_gereken
		player_seviye += 1
		exp_gereken    = int(float(exp_gereken) * 1.5)
		player["savascı"] = int(player["savascı"]) + 20
		player["at"]      = int(player["at"])      + 5
		player["moral"]   = min(100, int(player["moral"]) + 15)
		mesaj = "⬆ SEVİYE %d! +20 savaşçı, +5 at, +15 moral" % player_seviye
	return mesaj

# ── Oba yükseltme ─────────────────────────────────────────────────────────────
func oba_yukseltilebilir_mi(oid: String) -> bool:
	var oba := obalar.get(oid, {})
	if oba.is_empty():
		return false
	var sev : int = int(oba["seviye"])
	if sev >= 3:
		return false
	return int(player["altin"]) >= OBA_YUKSELME_MALIYETI[sev]

func oba_yukselт(oid: String) -> String:
	var oba := obalar.get(oid, {})
	if oba.is_empty():
		return ""
	var sev : int = int(oba["seviye"])
	if sev >= 3:
		return "Oba zaten en yüksek seviyede!"
	var maliyet : int = OBA_YUKSELME_MALIYETI[sev]
	if not altin_harca(maliyet):
		return "Altın yetmez! (%d gerek)" % maliyet
	oba["seviye"]      = sev + 1
	oba["gelir"]       = int(oba["gelir"]) + 40
	oba["savascı"]     = int(oba["savascı"]) + 50
	oba["max_saglik"]  = int(oba["max_saglik"]) + 50
	oba["saglik"]      = int(oba["saglik"]) + 50
	exp_kazan(80)
	return "🏕 %s Seviye %d! +40 gelir, +50 asker" % [oba["name"], sev + 1]

# ── Düşman akını (oba'ya saldırı) ─────────────────────────────────────────────
func dusman_akini() -> Dictionary:
	var aktif_dusmanlar := yaratiklar.filter(func(y): return y["hostile"])
	if aktif_dusmanlar.is_empty():
		return {}
	var hedef_oid := obalar.keys()[randi() % obalar.size()]
	var hedef_oba : Dictionary = obalar[hedef_oid]
	var raider     : Dictionary = aktif_dusmanlar[randi() % aktif_dusmanlar.size()]
	var hasar : int = int(float(int(raider["guc"])) * 0.12 * (1.0 + float(gun) * 0.02))
	hasar = mini(hasar, int(hedef_oba["saglik"]))
	hedef_oba["saglik"] = maxi(0, int(hedef_oba["saglik"]) - hasar)
	return {
		"oba_adi":    hedef_oba["name"],
		"raider_adi": raider["name"],
		"hasar":      hasar,
	}

# ── Günlük rastgele olay ─────────────────────────────────────────────────────
func rastgele_olay() -> Dictionary:
	var r := randi() % 10
	match r:
		0, 1:
			var bonus := 80 + randi() % 120
			altin_ekle(bonus)
			return {"tip": "iyi", "mesaj": "🐎 Tüccarlar geçti! +%d altın" % bonus}
		2:
			var bonus := 30 + randi() % 50
			player["yiyecek"] = int(player["yiyecek"]) + bonus
			return {"tip": "iyi", "mesaj": "🌾 Bereketli hasat! +%d yiyecek" % bonus}
		3:
			var bonus := 10 + randi() % 25
			player["savascı"] = int(player["savascı"]) + bonus
			return {"tip": "iyi", "mesaj": "🪖 Gönüllüler katıldı! +%d savaşçı" % bonus}
		4:
			var kayip := 20 + randi() % 40
			player["yiyecek"] = maxi(0, int(player["yiyecek"]) - kayip)
			return {"tip": "kotu", "mesaj": "🌪 Kum fırtınası! -%d yiyecek" % kayip}
		5:
			var kayip := 5 + randi() % 15
			player["savascı"] = maxi(0, int(player["savascı"]) - kayip)
			return {"tip": "kotu", "mesaj": "💨 Askerler firar etti! -%d savaşçı" % kayip}
		_:
			return {}

# ── Savaş sonrası XP ─────────────────────────────────────────────────────────
func savas_exp_kazan(enemy_id: String, kazanildi: bool) -> String:
	var y := yaratik_bul(enemy_id)
	if y.is_empty() or not kazanildi:
		return ""
	return exp_kazan(int(y.get("exp_odul", 50)))

# ── Yardımcı ─────────────────────────────────────────────────────────────────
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
	player_seviye = 1
	player_exp    = 0
	exp_gereken   = 500
	gun           = 1
	gun_timer     = 0.0
	pending_battle = {}
	battle_result  = {}
	bekleyen_olay  = {}
	_yaratiklar_sifirla()
	_obalar_sifirla()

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
			"aciklama": "Bozkırın kahredici ateş ejderi. Ana tehdit.",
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
			"aciklama": "Karanlık kara kurt. Çok hızlı, tehlikeli.",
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
			"aciklama": "Gece çıkan kötü ruh. Zayıf ama çok süratlı.",
		},
		{
			"id": "bozkurt", "tur": "bozkurt", "name": "Bozkurt",
			"pos": Vector2(285, 245), "guc": 0, "speed": 0.0, "hostile": false,
			"patrol": [Vector2(285,245)], "patrol_idx": 0, "exp_odul": 60,
			"aciklama": "Türk'ün kutsal rehberi. Yaklaş ve güç al.",
			"bereket": {"savascı": 50, "moral": 15},
		},
		{
			"id": "umay_ana", "tur": "umay", "name": "Umay Ana",
			"pos": Vector2(455, 355), "guc": 0, "speed": 0.0, "hostile": false,
			"patrol": [Vector2(455,355)], "patrol_idx": 0, "exp_odul": 120,
			"aciklama": "Tanrıça ve koruyucu ana. İyileştirir, çoğaltır.",
			"bereket": {"savascı": 80, "altin": 200, "moral": 20},
		},
		{
			"id": "ak_sakalli", "tur": "bilge", "name": "Ak Sakallı İhtiyar",
			"pos": Vector2(375, 455), "guc": 0, "speed": 0.0, "hostile": false,
			"patrol": [Vector2(375,455)], "patrol_idx": 0, "exp_odul": 100,
			"aciklama": "Ülgen'in elçisi. Bilgeliği ve altını boldur.",
			"bereket": {"altin": 600, "yiyecek": 150},
		},
	]

func _obalar_sifirla() -> void:
	for oid in obalar:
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
