extends Node

## FPS booster: kare süresini izler. Yetişemezse kalite basamaklarını sırayla iner
## (çözünürlük, ot yoğunluğu, görüş mesafesi, gölge), en sonda 30 FPS'e sabitler.
## Uzun süre rahat giderse basamakları geri çıkar.

const WINDOW: float = 1.0
# [çözünürlük farkı, ot oranı, gölge açık mı, görüş mesafesi oranı]
const LEVELS: Array[Array] = [
	[0.0, 1.0, true, 1.0],
	[-0.1, 0.85, true, 1.0],
	[-0.15, 0.65, true, 0.85],
	[-0.2, 0.6, false, 0.85],
	[-0.3, 0.45, false, 0.7],
	[-0.35, 0.3, false, 0.55],
]
# Akıcı, Dengeli, Güzel
const PRESETS: Array[Dictionary] = [
	{"scale": 0.75, "tufts": 1800, "grass_area": 40.0, "shadow": 0.0, "near": 30.0, "far": 140.0, "msaa": false},
	{"scale": 0.85, "tufts": 3200, "grass_area": 52.0, "shadow": 34.0, "near": 50.0, "far": 190.0, "msaa": false},
	{"scale": 1.0, "tufts": 5000, "grass_area": 64.0, "shadow": 55.0, "near": 75.0, "far": 260.0, "msaa": true},
]

var target_fps: int = 60
var level: int = 0
var preset: int = 1
var _frames: int = 0
var _time: float = 0.0
var _slow: int = 0
var _fast: int = 0
var _calm: int = 0
var _retry_after: int = 30
var _warmup: float = 4.0


func _ready() -> void:
	Engine.max_fps = target_fps


func set_preset(index: int) -> void:
	preset = clampi(index, 0, PRESETS.size() - 1)
	level = 0
	_retry_after = 30
	_set_target(60)
	_warmup = 2.0
	_apply()


func settings() -> Dictionary:
	var base: Dictionary = PRESETS[preset]
	var step: Array = LEVELS[level]
	return {
		"scale": maxf(0.5, float(base["scale"]) + float(step[0])),
		"tufts": int(int(base["tufts"]) * float(step[1])),
		"grass_area": base["grass_area"],
		"shadow": float(base["shadow"]) if step[2] else 0.0,
		"near": float(base["near"]) * float(step[3]),
		"far": float(base["far"]) * float(step[3]),
		"msaa": base["msaa"] and level == 0,
	}


func _set_target(fps: int) -> void:
	target_fps = fps
	Engine.max_fps = fps
	_slow = 0
	_fast = 0
	_calm = 0


func _apply() -> void:
	var now: Dictionary = settings()
	var vp: Viewport = get_viewport()
	vp.scaling_3d_scale = now["scale"]
	vp.msaa_3d = Viewport.MSAA_2X if now["msaa"] else Viewport.MSAA_DISABLED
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

	if _slow >= 2:
		_slow = 0
		if level < LEVELS.size() - 1:
			level += 1
			_apply()
		elif target_fps > 30:
			# Her düşüşte 60'ı yeniden denemeden önce daha uzun bekle
			_retry_after *= 2
			_set_target(30)
			level = 2
			_apply()
	elif _fast >= 8:
		if level > 0:
			_fast = 0
			level -= 1
			_apply()
		elif target_fps == 30:
			_calm += 1
			if _calm >= _retry_after:
				_set_target(60)
				level = 2
				_apply()
