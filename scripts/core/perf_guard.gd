extends Node

## FPS dengeleyici: kare süresini izler; yetişemezse çözünürlüğü, sonra görüş mesafesini kısar,
## o da yetmezse 30 FPS'e sabitler (düzensiz 40'tansa düzgün 30). Rahatlayınca geri yükseltir.

const WINDOW: float = 1.0
const SCALE_STEP: float = 0.05
const MIN_SCALE: float = 0.5
const MIN_DISTANCE: float = 0.55
const MAX_SCALE_BY_PRESET: Array[float] = [0.7, 0.85, 1.0]

var target_fps: int = 60
var distance_factor: float = 1.0
var _preset: int = 1
var _scale: float = 0.85
var _frames: int = 0
var _time: float = 0.0
var _slow: int = 0
var _fast: int = 0
var _calm: int = 0
var _retry_after: int = 30
var _warmup: float = 4.0


func _ready() -> void:
	Engine.max_fps = target_fps


func set_preset(preset: int) -> void:
	_preset = clampi(preset, 0, 2)
	_scale = MAX_SCALE_BY_PRESET[_preset]
	distance_factor = 1.0
	target_fps = 60
	Engine.max_fps = target_fps
	_slow = 0
	_fast = 0
	_warmup = 2.0
	_apply()


func _apply() -> void:
	var vp: Viewport = get_viewport()
	vp.scaling_3d_scale = _scale
	vp.msaa_3d = Viewport.MSAA_2X if _preset == 2 else Viewport.MSAA_DISABLED
	get_tree().call_group("world_bootstrap", "set_distance_factor", distance_factor)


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
	elif fps > target_fps * 0.97:
		_fast += 1
		_slow = 0
	else:
		_slow = 0
		_fast = 0

	if _slow >= 2:
		_slow = 0
		if _scale > MIN_SCALE + 0.001:
			_scale = maxf(MIN_SCALE, _scale - SCALE_STEP * 2.0)
		elif distance_factor > MIN_DISTANCE + 0.001:
			distance_factor = maxf(MIN_DISTANCE, distance_factor - 0.15)
		elif target_fps > 30:
			target_fps = 30
			Engine.max_fps = 30
			# Her düşüşte 60'ı yeniden denemeden önce daha uzun bekle
			_retry_after *= 2
			_calm = 0
		_apply()
	elif _fast >= 8:
		_fast = 0
		if distance_factor < 0.999:
			distance_factor = minf(1.0, distance_factor + 0.15)
			_apply()
		elif _scale < MAX_SCALE_BY_PRESET[_preset] - 0.001:
			_scale = minf(MAX_SCALE_BY_PRESET[_preset], _scale + SCALE_STEP)
			_apply()

	# 30'da her şey uzun süre rahat gittiyse 60'ı tekrar dene (ısınma geçmiş olabilir)
	if target_fps == 30 and distance_factor > 0.999 and _scale >= MAX_SCALE_BY_PRESET[_preset] - 0.001 and fps > 29.0:
		_calm += 1
		if _calm >= _retry_after:
			_calm = 0
			target_fps = 60
			Engine.max_fps = 60
