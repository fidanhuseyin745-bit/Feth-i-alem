extends Node3D
class_name DynamicTreeStreamer

## Agaclari oyuncunun gorus acisi ve cevresinde dinamik olarak tutar.
## Tek cift MultiMesh (govde + 3 katmanli yaprak = 2 draw call) ile calisir.

@export var tree_count: int = 56
@export var view_radius: float = 95.0
@export var min_radius: float = 16.0
@export var update_distance: float = 4.0

var world: Node = null
var _rng := RandomNumberGenerator.new()
var _last_pos: Vector3 = Vector3(9999, 0, 9999)
var _positions: PackedVector3Array = PackedVector3Array()
var _trunk_mm: MultiMesh = null
var _leaf_mm: MultiMesh = null

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res as Texture2D
	return null

func _ready() -> void:
	name = "DynamicTreeStreamer"
	_rng.seed = 2027

	# Govde mesh & dokusu
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.24
	trunk_mesh.bottom_radius = 0.44
	trunk_mesh.height = 4.6
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.58, 0.42, 0.30)
	wood_mat.roughness = 0.92
	var wood_col := _load_tex("res://assets/textures/wood_color.jpg")
	if wood_col != null:
		wood_mat.albedo_texture = wood_col
		wood_mat.uv1_scale = Vector3(1.5, 2.0, 1.0)
	var wood_nrm := _load_tex("res://assets/textures/wood_normal.png")
	if wood_nrm != null:
		wood_mat.normal_enabled = true
		wood_mat.normal_texture = wood_nrm
		wood_mat.normal_scale = 0.9

	# 3 katmanli cam/bozkir taci (Godot 4'te ConeMesh yerine CylinderMesh kullanilir)
	var t1 := CylinderMesh.new()
	t1.top_radius = 0.55
	t1.bottom_radius = 2.45
	t1.height = 2.3
	t1.radial_segments = 8
	t1.rings = 1

	var t2 := CylinderMesh.new()
	t2.top_radius = 0.42
	t2.bottom_radius = 1.92
	t2.height = 2.1
	t2.radial_segments = 8
	t2.rings = 1

	var t3 := CylinderMesh.new()
	t3.top_radius = 0.08
	t3.bottom_radius = 1.32
	t3.height = 2.0
	t3.radial_segments = 8
	t3.rings = 1

	var st_leaf := SurfaceTool.new()
	st_leaf.create_from(t1, 0)
	st_leaf.append_from(t2, 0, Transform3D(Basis(Vector3.UP, 0.39), Vector3(0.0, 1.65, 0.0)))
	st_leaf.append_from(t3, 0, Transform3D(Basis(Vector3.UP, 0.78), Vector3(0.0, 3.20, 0.0)))
	var leaf_mesh: ArrayMesh = st_leaf.commit()

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.46, 0.72, 0.36)
	leaf_mat.roughness = 0.88
	leaf_mat.vertex_color_use_as_albedo = true
	var leaf_col := _load_tex("res://assets/textures/grass_color.jpg")
	if leaf_col != null:
		leaf_mat.albedo_texture = leaf_col
		leaf_mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	var leaf_nrm := _load_tex("res://assets/textures/grass_normal.png")
	if leaf_nrm != null:
		leaf_mat.normal_enabled = true
		leaf_mat.normal_texture = leaf_nrm
		leaf_mat.normal_scale = 0.65

	_trunk_mm = MultiMesh.new()
	_trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	_trunk_mm.mesh = trunk_mesh
	_trunk_mm.instance_count = tree_count

	_leaf_mm = MultiMesh.new()
	_leaf_mm.transform_format = MultiMesh.TRANSFORM_3D
	_leaf_mm.use_colors = true
	_leaf_mm.mesh = leaf_mesh
	_leaf_mm.instance_count = tree_count

	var t_inst := MultiMeshInstance3D.new()
	t_inst.multimesh = _trunk_mm
	t_inst.material_override = wood_mat
	t_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t_inst.visibility_range_end = view_radius + 18.0
	add_child(t_inst)

	var l_inst := MultiMeshInstance3D.new()
	l_inst.multimesh = _leaf_mm
	l_inst.material_override = leaf_mat
	l_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l_inst.visibility_range_end = view_radius + 18.0
	add_child(l_inst)

	_positions.resize(tree_count)
	for i in range(tree_count):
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

	var max_dist_sq: float = (view_radius + 10.0) * (view_radius + 10.0)
	for i in range(tree_count):
		var p: Vector3 = _positions[i]
		var dx: float = p.x - cam_pos.x
		var dz: float = p.z - cam_pos.z
		var dist_sq: float = dx * dx + dz * dz
		var behind: bool = (dx * fwd.x + dz * fwd.z) < -18.0

		if dist_sq > max_dist_sq or behind:
			_place_tree_in_view(i, cam_pos, fwd)

func _place_tree_in_view(idx: int, origin: Vector3, fwd: Vector3) -> void:
	var base_angle: float = atan2(fwd.z, fwd.x)
	var tx: float = origin.x
	var tz: float = origin.z
	for _try in range(6):
		var ang: float = base_angle + _rng.randf_range(-1.35, 1.35)
		var rad: float = _rng.randf_range(min_radius, view_radius)
		tx = origin.x + cos(ang) * rad
		tz = origin.z + sin(ang) * rad
		if world != null:
			if world.has_method("get_road_distance") and world.call("get_road_distance", tx, tz) < 6.0:
				continue
			if world.has_method("is_river_zone") and world.call("is_river_zone", tx, tz):
				continue
		if Vector2(tx, tz).length() < 22.0:
			continue
		break

	var ty: float = 0.0
	if world != null and world.has_method("get_terrain_height"):
		ty = world.call("get_terrain_height", tx, tz)

	var sc: float = _rng.randf_range(0.85, 1.60)
	var yaw: float = _rng.randf_range(0.0, TAU)
	var t_basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
	var l_basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))

	_positions[idx] = Vector3(tx, ty, tz)
	_trunk_mm.set_instance_transform(idx, Transform3D(t_basis, Vector3(tx, ty + 2.1 * sc, tz)))
	_leaf_mm.set_instance_transform(idx, Transform3D(l_basis, Vector3(tx, ty + 3.0 * sc, tz)))
	_leaf_mm.set_instance_color(idx, Color(
		_rng.randf_range(0.76, 1.06),
		_rng.randf_range(0.84, 1.12),
		_rng.randf_range(0.70, 0.94)
	))
