extends Node3D

## Animasyonlu karakter modeli (KayKit, CC0): yükleme, ölçekleme, animasyon ve ucuz yuvarlak gölge.

const LOOPS: Array[String] = ["Idle", "Running_A", "Walking_A", "Blocking"]
const SOURCE_HEIGHT: float = 2.15

static var _shadow_mesh: QuadMesh

var anim: AnimationPlayer
var mesh_node: MeshInstance3D
var skeleton: Skeleton3D
var _locomotion: String = "Idle"
var _action_time: float = 0.0
var _flash_material: StandardMaterial3D


func setup(model: String, height: float, tint: Color = Color.WHITE, with_shadow: bool = true) -> void:
	var inst: Node3D = (load("res://assets/kk/%s.glb" % model) as PackedScene).instantiate()
	inst.scale = Vector3.ONE * (height / SOURCE_HEIGHT)
	inst.rotation.y = PI  # oyunda ileri yön -Z
	add_child(inst)
	anim = inst.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	skeleton = inst.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	mesh_node = inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var source := mesh_node.get_active_material(0) as BaseMaterial3D
	if source != null:
		var mat := source.duplicate() as BaseMaterial3D
		mat.albedo_color = tint
		mat.roughness = 1.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.rim_enabled = false
		mesh_node.material_override = mat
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


func flash() -> void:
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.albedo_color = Color(1.0, 0.92, 0.8, 0.65)
	mesh_node.material_overlay = _flash_material
	get_tree().create_timer(0.12).timeout.connect(func() -> void:
		if is_instance_valid(mesh_node):
			mesh_node.material_overlay = null)


func _process(delta: float) -> void:
	if _action_time > 0.0:
		_action_time -= delta
		if _action_time <= 0.0:
			anim.play(_locomotion, 0.15)
