extends Node3D
class_name DynamicTreeStreamer

## Temiz stilize 3 katmanli bozkir cam agaclari (2 draw call, gurultusuz mat renkler).
## Han Otagi meydanini, yollari ve nehri bos birakir. custom_aabb ile kaybolmaz.

@export var tree_count: int = 64
@export var view_radius: float = 95.0
@export var min_radius: float = 18.0
@export var update_distance: float = 4.5

var world: Node = null
var _rng := RandomNumberGenerator.new()
var _last_pos: Vector3 = Vector3(9999, 0, 9999)
var _positions: PackedVector3Array = PackedVector3Array()
var _trunk_mm: MultiMesh = null
var _leaf_mm: MultiMesh = null

func _ready() -> void:
	name = "DynamicTreeStreamer"
	_rng.seed = 2027

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.42
	trunk_mesh.height = 4.8
	trunk_mesh.radial_segments = 7
	trunk_mesh.rings = 1

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.36, 0.24, 0.15)
	wood_mat.roughness = 0.94

	var t1 := CylinderMesh.new()
	t1.top_radius = 0.60
	t1.bottom_radius = 2.65
	t1.height = 2.35
	t1.radial_segments = 8
	t1.rings = 1

	var t2 := CylinderMesh.new()
	t2.top_radius = 0.44
	t2.bottom_radius = 2.08
	t2.height = 2.15
	t2.radial_segments = 8
	t2.rings = 1

	var t3 := CylinderMesh.new()
	t3.top_radius = 0.06
	t3.bottom_radius = 1.42
	t3.height = 2.15
	t3.radial_segments = 8
	t3.rings = 1

	var st_leaf := SurfaceTool.new()
	st_leaf.create_from(t1, 0)
	st_leaf.append_from(t2, 0, Transform3D(Basis(Vector3.UP, 0.39), Vector3(0.0, 1.65, 0.0)))
	st_leaf.append_from(t3, 0, Transform3D(Basis(Vector3.UP, 0.78), Vector3(0.0, 3.25, 0.0)))
	var leaf_mesh: ArrayMesh = st_leaf.commit()

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.32, 0.46, 0.22)
	leaf_mat.roughness = 0.92
	leaf_mat.vertex_color_use_as_albedo = true

	_trunk_mm = MultiMesh.new()
	_trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	_trunk_mm.mesh = trunk_mesh
	_trunk_mm.instance_count = tree_count

	_leaf_mm = MultiMesh.new()
	_leaf_mm.transform_format = MultiMesh.TRANSFORM_3D
	_leaf_mm.use_colors = true
	_leaf_mm.mesh = leaf_mesh
	_leaf_mm.instance_count = tree_count

	var big_aabb := AABB(Vector3(-600.0, -100.0, -600.0), Vector3(1200.0, 200.0, 1200.0))

	var t_inst := MultiMeshInstance3D.new()
	t_inst.multimesh = _trunk_mm
	t_inst.material_override = wood_mat
	t_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t_inst.custom_aabb = big_aabb
	add_child(t_inst)

	var l_inst := MultiMeshInstance3D.new()
	l_inst.multimesh = _leaf_mm
	l_inst.material_override = leaf_mat
	l_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l_inst.custom_aabb = big_aabb
	add_child(l_inst)

	_positions.resize(tree_count)
	for i: int in range(tree_count):
		_positions[i] = Vector3(99999.0, 0.0, 99999.0)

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
	for i: int in range(tree_count):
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
	for _try: int in range(8):
		var ang: float = base_angle + _rng.randf_range(-1.35, 1.35)
		var rad: float = _rng.randf_range(min_radius, view_radius)
		tx = origin.x + cos(ang) * rad
		tz = origin.z + sin(ang) * rad
		if world != null:
			if world.has_method("get_road_distance"):
				var rd: float = float(world.call("get_road_distance", tx, tz))
				if rd < 6.0:
					continue
			if world.has_method("is_river_zone"):
				var in_river: bool = bool(world.call("is_river_zone", tx, tz))
				if in_river:
					continue
		if Vector2(tx, tz - 2.0).length() < 27.0:
			continue
		break

	var ty: float = 0.0
	if world != null and world.has_method("get_terrain_height"):
		ty = float(world.call("get_terrain_height", tx, tz))

	var sc: float = _rng.randf_range(0.85, 1.55)
	var yaw: float = _rng.randf_range(0.0, TAU)
	var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))

	_positions[idx] = Vector3(tx, ty, tz)
	_trunk_mm.set_instance_transform(idx, Transform3D(b, Vector3(tx, ty + 2.0 * sc, tz)))
	_leaf_mm.set_instance_transform(idx, Transform3D(b, Vector3(tx, ty + 2.85 * sc, tz)))
	_leaf_mm.set_instance_color(idx, Color(
		_rng.randf_range(0.82, 1.12),
		_rng.randf_range(0.86, 1.12),
		_rng.randf_range(0.74, 0.96)
	))
