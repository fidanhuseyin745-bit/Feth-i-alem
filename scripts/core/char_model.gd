extends Node3D

## Animasyonlu karakter modeli (KayKit, CC0): yükleme, ölçekleme, animasyon ve ucuz yuvarlak gölge.

const LOOPS: Array[String] = ["Idle", "Running_A", "Walking_A", "Blocking"]
const SOURCE_HEIGHT: float = 2.15
const Toon = preload("res://scripts/core/toon.gd")
# VRoid tabanlı anime modellerin kaynak boyları (CC0)
const ANIME_HEIGHTS: Dictionary = {"mete": 1.807, "umay": 1.65, "asena": 1.713, "satici": 1.737, "ciftci": 1.66, "haydut": 1.803, "akinci": 1.881, "komutan": 1.881, "tepegoz": 1.803}

# Kıyafet boyaları: her karakter kendi rengiyle ayırt edilir
const DYES: Dictionary = {"umay": Color(0.66, 0.12, 0.08), "asena": Color(0.12, 0.46, 0.26), "satici": Color(0.12, 0.42, 0.55), "ciftci": Color(0.56, 0.38, 0.18)}

static var _shadow_mesh: QuadMesh

var anim: AnimationPlayer
var mesh_node: MeshInstance3D
var skeleton: Skeleton3D
var _locomotion: String = "Idle"
var _action_time: float = 0.0
var _flash_material: StandardMaterial3D
var _flash_time: float = 0.0
var _lined: Array[int] = []


# Uzakta fark edilmeyen yükler: dış çizgi ve gölge düşürme yalnız yakında
const OUTLINE_RANGE: float = 16.0
const CAST_RANGE: float = 22.0

var _outline_on: bool = true
var _lod_time: float = 0.0


func set_outline(on: bool) -> void:
	_outline_on = on
	for i: int in range(mesh_node.mesh.get_surface_count()):
		var mat := mesh_node.get_surface_override_material(i) as ShaderMaterial
		if mat != null and _lined.has(i):
			mat.next_pass = Toon.outline() if on else null


func setup(model: String, height: float, tint: Color = Color.WHITE, with_shadow: bool = true) -> void:
	var anime: bool = ANIME_HEIGHTS.has(model)
	var path: String = ("res://assets/anime/%s.glb" if anime else "res://assets/kk/%s.glb") % model
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	inst.scale = Vector3.ONE * (height / float(ANIME_HEIGHTS.get(model, SOURCE_HEIGHT)))
	inst.rotation.y = PI  # oyunda ileri yön -Z
	add_child(inst)
	anim = inst.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	skeleton = inst.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	mesh_node = inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	for i: int in range(mesh_node.mesh.get_surface_count()):
		var source := mesh_node.mesh.surface_get_material(i) as BaseMaterial3D
		if source == null:
			continue
		var label: String = source.resource_name
		# Göz, kaş ve ağız katmanlarına dış çizgi çizilmez
		var line: bool = not (label.contains("_FACE") or label.contains("_EYE"))
		var tone: Color = tint
		if anime:
			# VRoid tenleri çok soluk: hafif sıcak ton ver
			tone = Color(0.96, 0.82, 0.72) if label.contains("_SKIN") else Color(0.9, 0.9, 0.92)
			# Saç ve kaş rengi dosyada çarpan olarak duruyor
			tone *= source.albedo_color
			# Silahlar güneşte bembeyaz parlamasın
			if label.ends_with("_texture"):
				tone = Color(0.55, 0.6, 0.7)
		var dye := Color(0, 0, 0, 0)
		if label.contains("_CLOTH") and DYES.has(model):
			dye = DYES[model]
		mesh_node.set_surface_override_material(i, Toon.material(source.albedo_texture, tone, line, dye))
		if line:
			_lined.append(i)
	for clip: String in LOOPS:
		if anim.has_animation(clip):
			anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if with_shadow:
		add_child(make_shadow(height * 0.55))
	# Ekranda görünmeyen karakterin animasyonu durur
	var notifier := VisibleOnScreenNotifier3D.new()
	notifier.aabb = AABB(Vector3(-height, 0.0, -height), Vector3(height * 2.0, height * 1.5, height * 2.0))
	add_child(notifier)
	notifier.screen_entered.connect(func() -> void: anim.active = true)
	notifier.screen_exited.connect(func() -> void: anim.active = false)
	anim.play("Idle")


static func make_shadow(size: float) -> MeshInstance3D:
	if _shadow_mesh == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(0, 0, 0, 0.5))
		gradient.set_color(1, Color(0, 0, 0, 0.0))
		var tex := GradientTexture2D.new()
		tex.gradient = gradient
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = tex
		_shadow_mesh = QuadMesh.new()
		_shadow_mesh.orientation = PlaneMesh.FACE_Y
		_shadow_mesh.size = Vector2.ONE
		_shadow_mesh.material = mat
	var shadow := MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.scale = Vector3(size * 1.6, 1.0, size * 1.6)
	shadow.position.y = 0.12
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shadow


func set_locomotion(clip: String) -> void:
	_locomotion = clip
	if _action_time <= 0.0 and anim.current_animation != clip:
		anim.play(clip, 0.15)


# Tek seferlik hareket (vuruş, isabet...), bitince yürüyüş/bekleme geri gelir
func act(clip: String, duration: float) -> void:
	if not anim.has_animation(clip):
		return
	_action_time = duration
	anim.stop()
	anim.play(clip, 0.05, anim.get_animation(clip).length / duration)


func hold(clip: String) -> void:
	_action_time = 1.0e9
	anim.play(clip, 0.1)


func release() -> void:
	_action_time = 0.0
	anim.play(_locomotion, 0.15)


func flash(color: Color = Color(1.0, 0.92, 0.8, 0.65)) -> void:
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = color
	_flash_time = 0.12
	mesh_node.material_overlay = _flash_material


func _process(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time = maxf(0.0, _flash_time - delta)
		if _flash_time == 0.0 and is_instance_valid(mesh_node):
			mesh_node.material_overlay = null
	_lod_time -= delta
	if _lod_time <= 0.0:
		_lod_time = 0.4
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			var dist: float = cam.global_position.distance_to(global_position)
			if (dist < OUTLINE_RANGE) != _outline_on:
				set_outline(dist < OUTLINE_RANGE)
			mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if dist < CAST_RANGE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _action_time > 0.0:
		_action_time -= delta
		if _action_time <= 0.0:
			anim.play(_locomotion, 0.15)
