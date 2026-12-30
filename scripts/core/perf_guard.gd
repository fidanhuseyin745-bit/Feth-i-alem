extends Node

## FPS booster: kare süresini izler. Yetişemezse önce kaybı az fark edilen yükü atar
## (ot, görüş mesafesi, gölge mesafesi, MSAA), çözünürlüğü en son ve yalnız netlik tabanına
## kadar indirir; o da yetmezse 30 FPS'e sabitler. Uzun süre rahat giderse geri çıkar.

const WINDOW: float = 1.0
# 3B görüntünün inebileceği en az satır sayısı (ekranın kısa kenarı): 1080p'de 0.75 ölçek.
# Oran yerine satır: 720p telefon hiç küçültülmez, 1440p telefon boşuna yorulmaz.
const SHARP_LINES: float = 810.0
const MIN_SCALE: float = 0.6
# [ot oranı, yakın ağaç oranı, görüş oranı, gölge mesafesi oranı, MSAA, düşük çözünürlük]
# Sıra: önce gözün az fark ettiği yük (MSAA, gölge), çevre (ot, ağaç, görüş) en son.
const LEVELS: Array[Array] = [
	[1.0, 1.0, 1.0, 1.0, true, false],
	[1.0, 1.0, 1.0, 1.0, false, false],
	[1.0, 1.0, 1.0, 0.6, false, false],
	[0.85, 1.0, 1.0, 0.0, false, false],
	[0.75, 1.0, 1.0, 0.0, false, true],
	[0.6, 0.85, 0.85, 0.0, false, true],
	# Son çare: yalnız 30 FPS bile tutmuyorsa
	[0.45, 0.75, 0.75, 0.0, false, true],
]
const MAX_LEVEL_60: int = 5
const SAVE_PATH: String = "user://grafik.json"
# Akıcı, Dengeli, Güzel
const PRESETS: Array[Dictionary] = [
	{"lines": 810.0, "tufts": 1800, "grass_area": 40.0, "shadow": 0.0, "near": 30.0, "far": 140.0, "msaa": false, "glow": false},
	{"lines": 918.0, "tufts": 3200, "grass_area": 52.0, "shadow": 34.0, "near": 50.0, "far": 190.0, "msaa": true, "glow": false},
	{"lines": 1080.0, "tufts": 5000, "grass_area": 64.0, "shadow": 55.0, "near": 75.0, "far": 260.0, "msaa": true, "glow": true},
]
# Basamak çıkmadan önce beklenen rahat saniye; çıkıp hemen geri düşerse ikiye katlanır
const UP_WAIT: int = 8
const UP_WAIT_MAX: int = 128
# Bu süre içinde geri düşüş, çıkışın erken olduğunu gösterir
const BOUNCE_WINDOW: int = 20

var target_fps: int = 60
var level: int = 0
var preset: int = 1
var _frames: int = 0
var _time: float = 0.0
var _slow: int = 0
var _fast: int = 0
var _calm: int = 0
var _retry_after: int = 30
var _up_wait: int = UP_WAIT
var _since_up: int = BOUNCE_WINDOW
var _warmup: float = 4.0


func _ready() -> void:
	Engine.max_fps = target_fps
	get_window().size_changed.connect(_apply_scale)
	_load()
	_apply.call_deferred()


# Seçilen ayar ve telefonun kaldırdığı basamak hatırlanır: her açılışta baştan denenmez
func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		preset = clampi(int(data.get("preset", 1)), 0, PRESETS.size() - 1)
		level = clampi(int(data.get("level", 0)), 0, MAX_LEVEL_60)


func _save() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"preset": preset, "level": mini(level, MAX_LEVEL_60)}))


func set_preset(index: int) -> void:
	preset = clampi(index, 0, PRESETS.size() - 1)
	level = 0
	_retry_after = 30
	_up_wait = UP_WAIT
	_since_up = BOUNCE_WINDOW
	_set_target(60)
	_warmup = 2.0
	_apply()
	_save()


# Ekran kaç piksel olursa olsun 3B en az `lines` satır çizilir (ekran yetiyorsa)
func render_scale(lines: float, short_side: float) -> float:
	return clampf(lines / maxf(1.0, short_side), MIN_SCALE, 1.0)


func settings() -> Dictionary:
	var base: Dictionary = PRESETS[preset]
	var step: Array = LEVELS[level]
	var size: Vector2i = get_window().size
	var short_side: float = float(mini(size.x, size.y))
	# Düşük basamakta 720p telefon da biraz (0.85) küçültülür
	var lines: float = minf(SHARP_LINES, short_side * 0.85) if step[5] else float(base["lines"])
	return {
		"scale": render_scale(lines, short_side),
		"tufts": int(int(base["tufts"]) * float(step[0])),
		"grass_area": base["grass_area"],
		"shadow": float(base["shadow"]) * float(step[3]),
		"near": float(base["near"]) * float(step[1]),
		"far": float(base["far"]) * float(step[2]),
		"aa": base["msaa"] and step[4],
		# Dünya "msaa" anahtarını parıltıyı açmak için okuyor
		"msaa": base["glow"] and step[4],
	}


func _set_target(fps: int) -> void:
	target_fps = fps
	Engine.max_fps = fps
	_slow = 0
	_fast = 0
	_calm = 0


func _apply_scale() -> void:
	get_viewport().scaling_3d_scale = settings()["scale"]


func _apply() -> void:
	var now: Dictionary = settings()
	var vp: Viewport = get_viewport()
	vp.scaling_3d_scale = now["scale"]
	vp.msaa_3d = Viewport.MSAA_2X if now["aa"] else Viewport.MSAA_DISABLED
	get_tree().call_group("world_bootstrap", "apply_quality", now)


func _process(delta: float) -> void:
	# Yükleme ve arka plandan dönüş gibi tek seferlik takılmalar sayılmaz
	if _warmup > 0.0 or delta > 0.5:
		_warmup = maxf(0.0, _warmup - delta)
		return
	_frames += 1
	_time += delta
	if _time < WINDOW:
		return
	sample(float(_frames) / _time)
	_frames = 0
	_time = 0.0


func sample(fps: float) -> void:
	var before: int = level
	_since_up += 1
	if fps < target_fps * 0.9:
		_slow += 1
		_fast = 0
		_calm = 0
	elif fps > target_fps * 0.96:
		_fast += 1
		_slow = 0
	else:
		_slow = 0
		_fast = 0

	if _slow >= 3:
		_slow = 0
		# Az önce çıkılan basamak tutmadıysa bir dahaki denemeyi geciktir
		if _since_up < BOUNCE_WINDOW:
			_up_wait = mini(_up_wait * 2, UP_WAIT_MAX)
			_since_up = BOUNCE_WINDOW
		var max_level: int = MAX_LEVEL_60 if target_fps > 30 else LEVELS.size() - 1
		if level < max_level:
			level += 1
			_apply()
		elif target_fps > 30:
			# Her düşüşte 60'ı yeniden denemeden önce daha uzun bekle
			_retry_after *= 2
			_set_target(30)
			level = 2
			_apply()
	elif _fast >= _up_wait:
		if level > 0:
			_fast = 0
			_since_up = 0
			level -= 1
			_apply()
		elif target_fps == 30:
			_calm += 1
			if _calm >= _retry_after:
				_set_target(60)
				level = 2
				_apply()
	if level != before:
		_save()
