extends Node
class_name PerformanceGuard

## BAGIMSIZ VE DOKUNULMAZ OPTIMIZASYON KATMANI
## Ana grafik kodlarina (bozkir_bootstrap.gd) hic dokunmadan sadece
## FPS hedefine gore mesafe, golge ve dinamik cozunurlugu yonetir.

@export var enabled: bool = true
@export var target_fps: float = 40.0
@export var check_interval: float = 1.5

var _timer: float = 0.0
var _quality_level: int = 2 # 2=Yuksek, 1=Orta, 0=Hizli

func _ready() -> void:
	name = "PerformanceGuard"
	set_process(enabled)

func _process(delta: float) -> void:
	if not enabled:
		return
	_timer += delta
	if _timer < check_interval:
		return
	_timer = 0.0

	var fps: float = Engine.get_frames_per_second()
	if fps <= 0.0:
		return

	if fps < target_fps - 8.0 and _quality_level > 0:
		_quality_level -= 1
		_apply_tier(_quality_level)
	elif fps > target_fps + 12.0 and _quality_level < 2:
		_quality_level += 1
		_apply_tier(_quality_level)

func _apply_tier(tier: int) -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		if tier == 2:
			vp.scaling_3d_scale = 1.0
		elif tier == 1:
			vp.scaling_3d_scale = 0.85
		else:
			vp.scaling_3d_scale = 0.72

	var suns := get_tree().root.find_children("*", "DirectionalLight3D", true, false)
	if not suns.is_empty():
		var sun := suns[0] as DirectionalLight3D
		if sun != null:
			if tier == 2:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 140.0
			elif tier == 1:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 75.0
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 45.0

	var mms := get_tree().root.find_children("*", "MultiMeshInstance3D", true, false)
	for node in mms:
		var mm := node as MultiMeshInstance3D
		if mm != null and mm.visibility_range_end > 0.0:
			if tier == 2:
				mm.visibility_range_end = 150.0
			elif tier == 1:
				mm.visibility_range_end = 90.0
			else:
				mm.visibility_range_end = 55.0
