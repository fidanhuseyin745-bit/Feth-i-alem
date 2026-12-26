extends Node
class_name PerformanceGuard

## Hafif ve cakismayan optimizasyon katmani (Godot 4 mobil dostu)
## Düğumleri yalnizca 1 kez onbellege alir ve golgeyi her ayarda kapali tutar.

@export var enabled: bool = true
@export var target_fps: float = 32.0
@export var check_interval: float = 2.5

var _timer: float = 0.0
var _initialized: bool = false
var _quality_level: int = 1 # 2=Yuksek, 1=Orta, 0=Hizli
var _sun: DirectionalLight3D = null
var _cached_mms: Array[MultiMeshInstance3D] = []
var _base_ranges: Array[float] = []

func _ready() -> void:
	name = "PerformanceGuard"
	set_process(enabled)

func _cache_nodes() -> void:
	_initialized = true
	var root := get_tree().root
	var suns := root.find_children("*", "DirectionalLight3D", true, false)
	if not suns.is_empty():
		_sun = suns[0] as DirectionalLight3D
	_cached_mms.clear()
	_base_ranges.clear()
	var mms := root.find_children("*", "MultiMeshInstance3D", true, false)
	for node in mms:
		var mm := node as MultiMeshInstance3D
		if mm != null and mm.visibility_range_end > 0.0:
			_cached_mms.append(mm)
			_base_ranges.append(mm.visibility_range_end)
	_apply_tier(_quality_level)

func _process(delta: float) -> void:
	if not enabled:
		return
	_timer += delta
	if not _initialized:
		if _timer >= 1.5:
			_timer = 0.0
			_cache_nodes()
		return

	if _timer < check_interval:
		return
	_timer = 0.0

	var fps: float = Engine.get_frames_per_second()
	if fps <= 0.0:
		return

	if fps < target_fps - 6.0 and _quality_level > 0:
		_quality_level -= 1
		_apply_tier(_quality_level)
	elif fps > target_fps + 12.0 and _quality_level < 2:
		_quality_level += 1
		_apply_tier(_quality_level)

func _apply_tier(tier: int) -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		if tier == 2:
			vp.scaling_3d_scale = 0.85
		elif tier == 1:
			vp.scaling_3d_scale = 0.72
		else:
			vp.scaling_3d_scale = 0.60

	if is_instance_valid(_sun):
		_sun.shadow_enabled = false

	var mult: float = 1.0 if tier == 2 else (0.80 if tier == 1 else 0.62)
	for i in range(_cached_mms.size()):
		var mm := _cached_mms[i]
		if is_instance_valid(mm):
			mm.visibility_range_end = _base_ranges[i] * mult
