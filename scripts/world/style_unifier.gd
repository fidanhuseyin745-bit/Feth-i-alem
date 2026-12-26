extends Node
class_name StyleUnifier

## Acilista yalnizca 1 kez calisip uyumsuz eski objeleri, sert isik konilerini,
## neon nane/somon malzemeleri ve gereksiz golgeleri tek bir stilize bozkir diline ceker.
## Calistiktan sonra kendini durdurur (surekli FPS maliyeti = 0).

var _visited_mat_ids: Dictionary = {}

const EXCLUDE_WORDS: Array[String] = [
	"player", "hero", "alp", "enemy", "npc", "horse", "tulpar", "wolf", "bozkurt",
	"camera", "hud", "canvas", "banner", "sancak", "flag", "campfire", "flame",
	"fire", "ember", "spark", "dust", "sword", "kilic", "shield", "kalkan",
	"weapon", "dynamicgrass", "dynamictree", "ui"
]

func _ready() -> void:
	name = "StyleUnifier"
	call_deferred("_schedule_run")

func _schedule_run() -> void:
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree():
		return
	_run_once()
	set_process(false)

func _is_excluded(node: Node) -> bool:
	var cur: Node = node
	for _depth: int in range(5):
		if cur == null:
			break
		var low: String = cur.name.to_lower()
		for w: String in EXCLUDE_WORDS:
			if low.contains(w):
				return true
		cur = cur.get_parent()
	return false

func _pick_material_mi(mi: MeshInstance3D) -> Material:
	if mi.material_override != null:
		return mi.material_override
	if mi.mesh != null and mi.mesh.get_surface_count() > 0:
		var ov: Material = mi.get_surface_override_material(0)
		if ov != null:
			return ov
		return mi.mesh.surface_get_material(0)
	return null

func _pick_material_mmi(mmi: MultiMeshInstance3D) -> Material:
	if mmi.material_override != null:
		return mmi.material_override
	if mmi.multimesh != null and mmi.multimesh.mesh != null and mmi.multimesh.mesh.get_surface_count() > 0:
		return mmi.multimesh.mesh.surface_get_material(0)
	return null

func _harmonize_material(mat: Material) -> void:
	if not (mat is StandardMaterial3D):
		return
	var sm := mat as StandardMaterial3D
	var mid: int = sm.get_instance_id()
	if _visited_mat_ids.has(mid):
		return
	_visited_mat_ids[mid] = true

	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return
	if sm.metallic >= 0.35:
		return

	var c: Color = sm.albedo_color
	# Neon nane / fosforlu yesil cam agaclarini temiz stilize cam yesiline cek
	if c.g > 0.62 and c.g > c.r * 1.28 and c.b > 0.32:
		sm.albedo_color = Color(0.32, 0.46, 0.22)
		sm.albedo_texture = null
		sm.normal_enabled = false
		sm.emission_enabled = false
		sm.roughness = 0.92
		return

	# Asiri parlak somon / seftali / turuncu eski agac, cit ve kutulari sicak ahsaba yumusat
	if c.r > 0.72 and c.g > 0.34 and c.g < 0.78 and c.b < 0.50 and c.r > c.b * 1.65:
		sm.albedo_color = c.lerp(Color(0.44, 0.30, 0.19), 0.72)
		sm.emission_enabled = false
		sm.normal_enabled = false
		sm.roughness = 0.90
		return

	# Kucuk dusuk poligonlu mat yuzeylerde gereksiz normal map maliyetini kapat
	if sm.normal_enabled and sm.roughness >= 0.85:
		sm.normal_enabled = false

func _walk_node(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _is_excluded(mi):
			var mat: Material = _pick_material_mi(mi)
			if mi.mesh is CylinderMesh and mat is StandardMaterial3D:
				var sm_ray := mat as StandardMaterial3D
				if sm_ray.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and sm_ray.blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
					mi.visible = false
					return
			if mat != null:
				_harmonize_material(mat)
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _is_excluded(mmi):
			if mmi.multimesh != null and mmi.multimesh.mesh is PrismMesh:
				mmi.visible = false
				return
			var mmat: Material = _pick_material_mmi(mmi)
			if mmat != null:
				_harmonize_material(mmat)
	elif node is OmniLight3D:
		var ol := node as OmniLight3D
		ol.shadow_enabled = false
		if ol.light_energy > 2.2:
			ol.light_energy = 1.8

	for ch: Node in node.get_children():
		_walk_node(ch)

func _run_once() -> void:
	var root: Node = get_tree().root
	_walk_node(root)

	# Guvenlik agi: bloom kapali, dengeli renk, golgeler kapali, makul kamera menzili
	var envs: Array[Node] = root.find_children("*", "WorldEnvironment", true, false)
	if not envs.is_empty():
		var we := envs[0] as WorldEnvironment
		if we != null and we.environment != null:
			var env: Environment = we.environment
			env.glow_enabled = false
			env.adjustment_enabled = true
			env.adjustment_brightness = 0.96
			env.adjustment_contrast = 1.05
			env.adjustment_saturation = 0.96
			if env.tonemap_exposure > 1.0:
				env.tonemap_exposure = 0.95

	var suns: Array[Node] = root.find_children("*", "DirectionalLight3D", true, false)
	if not suns.is_empty():
		var sun := suns[0] as DirectionalLight3D
		if sun != null:
			sun.shadow_enabled = false
			if sun.light_energy > 1.25:
				sun.light_energy = 1.15

	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and cam.far > 280.0:
		cam.far = 260.0
