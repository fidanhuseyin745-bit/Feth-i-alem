extends Node3D
class_name DynamicGrassStreamer

## Sadece gorus acisi ve cevresindeki dogal ot demetlerini tutar.
## Han Otagi meydanini, yollari ve nehri bos birakir.
## 4 ince egimli yaprakli hafif ArrayMesh = tek draw call, yuksek FPS.

@export var grass_count: int = 240
@export var view_radius: float = 32.0
@export var update_distance: float = 1.6

var world: Node = null
var _mm_inst: MultiMeshInstance3D = null
var _mm: MultiMesh = null
var _rng := RandomNumberGenerator.new()
var _last_pos: Vector3 = Vector3(9999, 0, 9999)
var _positions: PackedVector3Array = PackedVector3Array()

func _make_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var base_col := Color(0.24, 0.30, 0.12)
	var tip_col := Color(0.56, 0.62, 0.24)
	var up_nrm := Vector3(0.0, 1.0, 0.0)

	# 4 farkli acida, hafif disa egilen ince ot yapragi (toplam 4 ucgen!)
	var blades := [
		[0.0, 0.11, 0.56, 0.14],
		[1.55, 0.10, 0.44, 0.12],
		[3.10, 0.12, 0.62, 0.16],
		[4.65, 0.09, 0.40, 0.11],
	]
	for b in blades:
		var ang: float = b[0]
		var half_w: float = b[1]
		var h: float = b[2]
		var lean: float = b[3]

		var right := Vector3(cos(ang), 0.0, sin(ang))
		var fwd := Vector3(-sin(ang), 0.0, cos(ang))
		var offset := fwd * 0.06

		var p_l: Vector3 = offset - right * half_w
		var p_r: Vector3 = offset + right * half_w
		var p_t: Vector3 = offset + fwd * lean + Vector3(0.0, h, 0.0)

		st.set_normal(up_nrm)
		st.set_color(base_col)
		st.add_vertex(p_l)

		st.set_normal(up_nrm)
		st.set_color(base_col)
		st.add_vertex(p_r)

		st.set_normal(up_nrm)
		st.set_color(tip_col)
		st.add_vertex(p_t)

	return st.commit()

func _ready() -> void:
	name = "DynamicGrassStreamer"
	_rng.seed = 4242

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.96, 0.88)
	mat.roughness = 0.96
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = _make_grass_tuft_mesh()
	_mm.instance_count = grass_count

	_mm_inst = MultiMeshInstance3D.new()
	_mm_inst.multimesh = _mm
	_mm_inst.material_override = mat
	_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm_inst.visibility_range_end = view_radius + 10.0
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

	var max_dist_sq: float = (view_radius + 5.0) * (view_radius + 5.0)
	for i in range(grass_count):
		var p: Vector3 = _positions[i]
		var dx: float = p.x - cam_pos.x
		var dz: float = p.z - cam_pos.z
		var dist_sq: float = dx * dx + dz * dz
		var behind: bool = (dx * fwd.x + dz * fwd.z) < -9.0

		if dist_sq > max_dist_sq or behind:
			_place_random_in_view(i, cam_pos, fwd)

func _is_blocked(gx: float, gz: float) -> bool:
	# Han Otagi toprak meydanini temiz birak
	if Vector2(gx, gz - 2.0).length() < 23.0:
		return true
	if world != null:
		if world.has_method("get_road_distance") and world.call("get_road_distance", gx, gz) < 4.5:
			return true
		if world.has_method("is_river_zone") and world.call("is_river_zone", gx, gz):
			return true
	return false

func _place_random_in_view(idx: int, origin: Vector3, fwd: Vector3) -> void:
	var base_angle: float = atan2(fwd.z, fwd.x)
	var gx: float = origin.x
	var gz: float = origin.z
	var placed: bool = false

	for _try in range(8):
		var ang: float = base_angle + _rng.randf_range(-1.18, 1.18)
		var rad: float = _rng.randf_range(3.2, view_radius)
		gx = origin.x + cos(ang) * rad
		gz = origin.z + sin(ang) * rad
		if not _is_blocked(gx, gz):
			placed = true
			break

	if not placed:
		# Oyuncu meydanin tam ortasindaysa otlari meydan kenarina diz
		var ring_ang: float = _rng.randf_range(0.0, TAU)
		var ring_rad: float = _rng.randf_range(23.2, 34.0)
		gx = cos(ring_ang) * ring_rad
		gz = 2.0 + sin(ring_ang) * ring_rad

	var gy: float = 0.0
	if world != null and world.has_method("get_terrain_height"):
		gy = world.call("get_terrain_height", gx, gz)

	var sc: float = _rng.randf_range(0.80, 1.45)
	var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(sc * 1.15, sc * _rng.randf_range(0.75, 1.15), sc * 1.15))
	var pos := Vector3(gx, gy - 0.02, gz)

	_positions[idx] = pos
	_mm.set_instance_transform(idx, Transform3D(b, pos))
	_mm.set_instance_color(idx, Color(
		_rng.randf_range(0.86, 1.12),
		_rng.randf_range(0.88, 1.10),
		_rng.randf_range(0.72, 0.94)
	))
