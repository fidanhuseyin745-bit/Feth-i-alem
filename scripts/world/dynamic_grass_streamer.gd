extends Node3D
class_name DynamicGrassStreamer

## Sadece oyuncunun gorus acisi ve yakin cevresindeki otlari tutar.
## Oyuncu hareket ettikce arkada kalan otlari random olarak onune tasir.
## Tek MultiMesh (1 draw call) ile calistigi icin mobilde kasma yapmaz.

@export var grass_count: int = 180
@export var view_radius: float = 28.0
@export var update_distance: float = 1.8

var world: Node = null
var _mm_inst: MultiMeshInstance3D = null
var _mm: MultiMesh = null
var _rng := RandomNumberGenerator.new()
var _last_pos: Vector3 = Vector3(9999, 0, 9999)
var _positions: PackedVector3Array = PackedVector3Array()

func _ready() -> void:
	name = "DynamicGrassStreamer"
	_rng.seed = 4242

	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.42, 0.56, 0.22)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.62, 0.28)
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	if ResourceLoader.exists("res://assets/textures/grass_color.jpg"):
		mat.albedo_texture = load("res://assets/textures/grass_color.jpg") as Texture2D
	if ResourceLoader.exists("res://assets/textures/grass_normal.png"):
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/grass_normal.png") as Texture2D

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = mesh
	_mm.instance_count = grass_count

	_mm_inst = MultiMeshInstance3D.new()
	_mm_inst.multimesh = _mm
	_mm_inst.material_override = mat
	_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm_inst.visibility_range_end = view_radius + 8.0
	add_child(_mm_inst)

	_positions.resize(grass_count)
	for i in range(grass_count):
		_positions[i] = Vector3(99999, 0, 99999)

func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return

	var cam_pos: Vector3 = cam.global_position
	if cam_pos.distance_squared_to(_last_pos) < update_distance * update_distance:
		return
	_last_pos = cam_pos

	var fwd: Vector3 = -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	var max_dist_sq: float = (view_radius + 4.0) * (view_radius + 4.0)
	for i in range(grass_count):
		var p: Vector3 = _positions[i]
		var dx: float = p.x - cam_pos.x
		var dz: float = p.z - cam_pos.z
		var dist_sq: float = dx * dx + dz * dz
		var behind: bool = (dx * fwd.x + dz * fwd.z) < -8.0

		if dist_sq > max_dist_sq or behind:
			_place_random_in_view(i, cam_pos, fwd)

func _place_random_in_view(idx: int, origin: Vector3, fwd: Vector3) -> void:
	var base_angle: float = atan2(fwd.z, fwd.x)
	var ang: float = base_angle + _rng.randf_range(-1.15, 1.15)
	var rad: float = _rng.randf_range(3.5, view_radius)
	var gx: float = origin.x + cos(ang) * rad
	var gz: float = origin.z + sin(ang) * rad

	var gy: float = 0.0
	if world != null and world.has_method("get_terrain_height"):
		gy = world.call("get_terrain_height", gx, gz)

	var sc: float = _rng.randf_range(0.65, 1.35)
	var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * _rng.randf_range(0.7, 1.2), sc))
	var pos := Vector3(gx, gy + 0.30 * sc, gz)

	_positions[idx] = pos
	_mm.set_instance_transform(idx, Transform3D(b, pos))
	_mm.set_instance_color(idx, Color(
		_rng.randf_range(0.78, 1.15),
		_rng.randf_range(0.84, 1.18),
		_rng.randf_range(0.70, 0.96)
	))
