extends Node3D

## ÖTÜKEN: Kök Börü — Bozkır Başlangıç Sahnesi Oluşturucu
## Harici .glb/.png kullanmadan prosedürel NoiseTexture2D, MultiMeshInstance3D,
## CPUParticles3D ve StandardMaterial3D ile GLES3/Compatibility uyumlu bozkır dünyasını kurar.

const GROUND_SIZE: float = 240.0
const MOUNTAIN_COUNT: int = 20
const MOUNTAIN_RING_RADIUS: float = 95.0
const BALBAL_RADIUS: float = 24.0
const BALBAL_COUNT: int = 6
const GRASS_TUFT_COUNT: int = 260
const ROCK_COUNT: int = 65
const DISTANT_TREE_COUNT: int = 28

@export var auto_build_on_ready: bool = true
@export var create_preview_camera: bool = true

var _world_root: Node3D


func _ready() -> void:
	if auto_build_on_ready:
		build_world()


func build_world() -> void:
	if _world_root != null:
		_world_root.queue_free()

	_world_root = Node3D.new()
	_world_root.name = "BozkirWorld"
	add_child(_world_root)

	_build_environment_and_sun()
	_build_ground()
	_build_distant_mountains()
	_build_multimesh_foliage_and_rocks()
	_build_otag(Vector3(0.0, 0.0, 6.0))
	_build_ulukayin(Vector3(-12.0, 0.0, -10.0))
	_build_balbal_points()
	_build_ambient_dust_particles()

	if create_preview_camera:
		_build_camera()


func _make_noise_texture(seed_val: int, frequency: float, color_a: Color, color_b: Color, size: int = 128, as_bump: bool = false) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = 3

	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.noise = noise
	tex.as_normal_map = as_bump
	if as_bump:
		tex.bump_strength = 4.0
	else:
		var ramp := Gradient.new()
		ramp.set_color(0, color_a)
		ramp.set_color(1, color_b)
		tex.color_ramp = ramp
	return tex


func _make_material(albedo: Color, roughness: float = 0.9, metallic: float = 0.0, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


func _make_procedural_material(seed_val: int, freq: float, color_a: Color, color_b: Color, roughness: float = 0.92, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _make_noise_texture(seed_val, freq, color_a, color_b, 128, false)
	mat.normal_enabled = true
	mat.normal_texture = _make_noise_texture(seed_val + 17, freq * 1.4, Color.BLACK, Color.WHITE, 128, true)
	mat.normal_scale = 0.65
	mat.roughness = roughness
	mat.uv1_scale = uv_scale
	return mat


func _build_environment_and_sun() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.36, 0.56)
	sky_mat.sky_horizon_color = Color(0.92, 0.64, 0.40)
	sky_mat.sky_curve = 0.16
	sky_mat.ground_bottom_color = Color(0.24, 0.19, 0.13)
	sky_mat.ground_horizon_color = Color(0.76, 0.54, 0.34)
	sky_mat.sun_angle_max = 28.0
	sky_mat.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.84, 0.66, 0.46)
	env.fog_light_energy = 0.9
	env.fog_density = 0.0075
	env.fog_sky_affect = 0.35

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	_world_root.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Gunes"
	sun.light_color = Color(1.0, 0.84, 0.60)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 75.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.rotation_degrees = Vector3(-26.0, 38.0, 0.0)
	_world_root.add_child(sun)


func _build_ground() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "BozkirZemini"

	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	plane_mesh.subdivide_width = 20
	plane_mesh.subdivide_depth = 20

	var ground_mat := _make_procedural_material(
		101,
		0.08,
		Color(0.42, 0.37, 0.21),
		Color(0.62, 0.52, 0.30),
		0.96,
		Vector3(18.0, 18.0, 1.0)
	)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = plane_mesh
	mesh_instance.material_override = ground_mat
	ground_body.add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(GROUND_SIZE, 0.5, GROUND_SIZE)
	collision.shape = box_shape
	collision.position = Vector3(0.0, -0.25, 0.0)
	ground_body.add_child(collision)

	_world_root.add_child(ground_body)


func _build_distant_mountains() -> void:
	var mountains := Node3D.new()
	mountains.name = "UzakDaglar"

	var rock_mat := _make_procedural_material(
		202,
		0.09,
		Color(0.28, 0.27, 0.31),
		Color(0.46, 0.41, 0.39),
		0.95,
		Vector3(3.0, 3.0, 1.0)
	)
	var snow_mat := _make_material(Color(0.92, 0.89, 0.86), 0.82, 0.0)

	for i: int in range(MOUNTAIN_COUNT):
		var angle: float = (TAU / float(MOUNTAIN_COUNT)) * float(i)
		var radial_offset: float = float((i % 3) * 9)
		var dist: float = MOUNTAIN_RING_RADIUS + radial_offset
		var height: float = 19.0 + float((i * 7) % 18)
		var radius: float = 15.0 + float((i * 5) % 9)

		var peak_root := Node3D.new()
		peak_root.name = "Dag_%d" % i
		peak_root.position = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)

		var cone := CylinderMesh.new()
		cone.top_radius = 1.1
		cone.bottom_radius = radius
		cone.height = height
		cone.radial_segments = 7

		var peak := MeshInstance3D.new()
		peak.mesh = cone
		peak.position = Vector3(0.0, height * 0.5, 0.0)
		peak.material_override = rock_mat
		peak_root.add_child(peak)

		if height > 24.0:
			var cap_height: float = height * 0.28
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = 0.6
			cap_mesh.bottom_radius = radius * 0.34
			cap_mesh.height = cap_height
			cap_mesh.radial_segments = 7

			var cap := MeshInstance3D.new()
			cap.mesh = cap_mesh
			cap.position = Vector3(0.0, height - cap_height * 0.5 + 0.1, 0.0)
			cap.material_override = snow_mat
			peak_root.add_child(cap)

		mountains.add_child(peak_root)

	_world_root.add_child(mountains)


func _build_multimesh_foliage_and_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	# Çimen öbekleri
	var grass_mesh := PrismMesh.new()
	grass_mesh.size = Vector3(0.32, 0.68, 0.24)
	var grass_mat := _make_material(Color(0.34, 0.45, 0.20), 0.92, 0.0)

	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.mesh = grass_mesh
	grass_mm.instance_count = GRASS_TUFT_COUNT
	for i: int in range(GRASS_TUFT_COUNT):
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(8.0, 56.0)
		var pos := Vector3(cos(angle) * radius, 0.28, sin(angle) * radius)
		var scale_f: float = rng.randf_range(0.75, 1.45)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, rng.randf_range(-0.12, 0.12))).scaled(Vector3(scale_f, scale_f, scale_f))
		grass_mm.set_instance_transform(i, Transform3D(basis, pos))

	var grass_inst := MultiMeshInstance3D.new()
	grass_inst.name = "CimenObekleri"
	grass_inst.multimesh = grass_mm
	grass_inst.material_override = grass_mat
	_world_root.add_child(grass_inst)

	# Bozkır taşları
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.55
	rock_mesh.height = 0.65
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 4
	var rock_mat := _make_procedural_material(303, 0.14, Color(0.38, 0.36, 0.33), Color(0.54, 0.50, 0.44), 0.95)

	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.mesh = rock_mesh
	rock_mm.instance_count = ROCK_COUNT
	for i: int in range(ROCK_COUNT):
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(10.0, 62.0)
		var pos := Vector3(cos(angle) * radius, 0.18, sin(angle) * radius)
		var sx: float = rng.randf_range(0.7, 1.9)
		var sy: float = rng.randf_range(0.5, 1.1)
		var sz: float = rng.randf_range(0.7, 1.8)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(sx, sy, sz))
		rock_mm.set_instance_transform(i, Transform3D(basis, pos))

	var rock_inst := MultiMeshInstance3D.new()
	rock_inst.name = "BozkirTaslari"
	rock_inst.multimesh = rock_mm
	rock_inst.material_override = rock_mat
	_world_root.add_child(rock_inst)

	# Uzak ağaçlar
	var tree_mesh := CylinderMesh.new()
	tree_mesh.top_radius = 0.15
	tree_mesh.bottom_radius = 1.9
	tree_mesh.height = 6.2
	tree_mesh.radial_segments = 6
	var tree_mat := _make_material(Color(0.20, 0.36, 0.20), 0.92, 0.0)

	var tree_mm := MultiMesh.new()
	tree_mm.transform_format = MultiMesh.TRANSFORM_3D
	tree_mm.mesh = tree_mesh
	tree_mm.instance_count = DISTANT_TREE_COUNT
	for i: int in range(DISTANT_TREE_COUNT):
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(42.0, 74.0)
		var s: float = rng.randf_range(0.85, 1.5)
		var pos := Vector3(cos(angle) * radius, 3.0 * s, sin(angle) * radius)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(s, s, s))
		tree_mm.set_instance_transform(i, Transform3D(basis, pos))

	var tree_inst := MultiMeshInstance3D.new()
	tree_inst.name = "UzakAgaclar"
	tree_inst.multimesh = tree_mm
	tree_inst.material_override = tree_mat
	_world_root.add_child(tree_inst)


func _build_otag(pos: Vector3) -> void:
	var otag := Node3D.new()
	otag.name = "Otag"
	otag.position = pos

	var wall_mat := _make_procedural_material(404, 0.12, Color(0.82, 0.75, 0.62), Color(0.92, 0.86, 0.74), 0.94, Vector3(2.0, 1.0, 1.0))
	var roof_mat := _make_procedural_material(405, 0.10, Color(0.54, 0.16, 0.13), Color(0.72, 0.24, 0.18), 0.88, Vector3(2.0, 2.0, 1.0))
	var wood_mat := _make_procedural_material(406, 0.18, Color(0.24, 0.15, 0.08), Color(0.38, 0.24, 0.14), 0.92)
	var fire_mat := _make_material(Color(1.0, 0.58, 0.16), 0.35, 0.0, Color(1.0, 0.48, 0.10), 2.4)

	var wall_mesh := CylinderMesh.new()
	wall_mesh.top_radius = 3.8
	wall_mesh.bottom_radius = 4.0
	wall_mesh.height = 2.4
	wall_mesh.radial_segments = 14
	var wall := MeshInstance3D.new()
	wall.mesh = wall_mesh
	wall.position = Vector3(0.0, 1.2, 0.0)
	wall.material_override = wall_mat
	otag.add_child(wall)

	var roof_mesh := CylinderMesh.new()
	roof_mesh.top_radius = 0.7
	roof_mesh.bottom_radius = 4.35
	roof_mesh.height = 2.1
	roof_mesh.radial_segments = 14
	var roof := MeshInstance3D.new()
	roof.mesh = roof_mesh
	roof.position = Vector3(0.0, 3.45, 0.0)
	roof.material_override = roof_mat
	otag.add_child(roof)

	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.85
	crown_mesh.bottom_radius = 0.85
	crown_mesh.height = 0.3
	crown_mesh.radial_segments = 10
	var crown := MeshInstance3D.new()
	crown.mesh = crown_mesh
	crown.position = Vector3(0.0, 4.55, 0.0)
	crown.material_override = wood_mat
	otag.add_child(crown)

	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(1.3, 1.85, 0.45)
	var door := MeshInstance3D.new()
	door.mesh = door_mesh
	door.position = Vector3(0.0, 0.92, 3.9)
	door.material_override = wood_mat
	otag.add_child(door)

	var fire_mesh := SphereMesh.new()
	fire_mesh.radius = 0.42
	fire_mesh.height = 0.72
	fire_mesh.radial_segments = 8
	fire_mesh.rings = 4
	var fire := MeshInstance3D.new()
	fire.name = "OcakAtesi"
	fire.mesh = fire_mesh
	fire.position = Vector3(0.0, 0.35, 6.4)
	fire.material_override = fire_mat
	otag.add_child(fire)

	var fire_light := OmniLight3D.new()
	fire_light.position = Vector3(0.0, 1.15, 6.4)
	fire_light.light_color = Color(1.0, 0.62, 0.25)
	fire_light.light_energy = 2.4
	fire_light.omni_range = 12.0
	otag.add_child(fire_light)

	# Ateş başı kıvılcım parçacıkları
	var sparks := CPUParticles3D.new()
	sparks.name = "OcakKivilcim"
	sparks.position = Vector3(0.0, 0.6, 6.4)
	sparks.amount = 18
	sparks.lifetime = 1.4
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.3
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 22.0
	sparks.initial_velocity_min = 1.2
	sparks.initial_velocity_max = 2.8
	sparks.gravity = Vector3(0.0, 0.4, 0.0)
	sparks.scale_amount_min = 0.06
	sparks.scale_amount_max = 0.14
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.5
	spark_mesh.height = 1.0
	sparks.mesh = spark_mesh
	sparks.material_override = _make_material(Color(1.0, 0.72, 0.22), 0.3, 0.0, Color(1.0, 0.55, 0.12), 2.5)
	otag.add_child(sparks)

	_world_root.add_child(otag)


func _build_ulukayin(pos: Vector3) -> void:
	var tree := Node3D.new()
	tree.name = "Ulukayin"
	tree.position = pos

	var bark_mat := _make_procedural_material(505, 0.20, Color(0.24, 0.18, 0.12), Color(0.38, 0.29, 0.20), 0.96, Vector3(1.0, 3.0, 1.0))
	var leaf_mat := _make_procedural_material(506, 0.15, Color(0.18, 0.38, 0.20), Color(0.30, 0.56, 0.26), 0.88)
	var ribbon_mat := _make_material(Color(0.20, 0.68, 0.96), 0.55, 0.0, Color(0.18, 0.58, 0.90), 0.85)

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.55
	trunk_mesh.bottom_radius = 1.05
	trunk_mesh.height = 7.5
	trunk_mesh.radial_segments = 8
	var trunk := MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.position = Vector3(0.0, 3.75, 0.0)
	trunk.material_override = bark_mat
	tree.add_child(trunk)

	var crown_offsets: Array[Vector3] = [
		Vector3(0.0, 8.2, 0.0),
		Vector3(1.8, 7.2, 1.1),
		Vector3(-1.9, 7.4, -0.9),
		Vector3(0.2, 10.1, -0.4)
	]
	var crown_radii: Array[float] = [3.4, 2.3, 2.5, 2.1]

	for i: int in range(crown_offsets.size()):
		var sphere := SphereMesh.new()
		sphere.radius = crown_radii[i]
		sphere.height = crown_radii[i] * 1.65
		sphere.radial_segments = 8
		sphere.rings = 5
		var foliage := MeshInstance3D.new()
		foliage.mesh = sphere
		foliage.position = crown_offsets[i]
		foliage.material_override = leaf_mat
		tree.add_child(foliage)

	for r: int in range(4):
		var a: float = (TAU / 4.0) * float(r)
		var ribbon_mesh := BoxMesh.new()
		ribbon_mesh.size = Vector3(0.18, 1.25, 0.05)
		var ribbon := MeshInstance3D.new()
		ribbon.mesh = ribbon_mesh
		ribbon.position = Vector3(cos(a) * 1.3, 5.2, sin(a) * 1.3)
		ribbon.rotation_degrees = Vector3(0.0, -rad_to_deg(a), 8.0)
		ribbon.material_override = ribbon_mat
		tree.add_child(ribbon)

	_world_root.add_child(tree)


func _build_balbal_points() -> void:
	var balbal_root := Node3D.new()
	balbal_root.name = "BalbalNoktalari"

	var stone_mat := _make_procedural_material(606, 0.16, Color(0.36, 0.35, 0.33), Color(0.54, 0.52, 0.48), 0.94)
	var rune_mat := _make_material(Color(0.22, 0.78, 0.96), 0.4, 0.0, Color(0.20, 0.70, 0.95), 1.35)

	for i: int in range(BALBAL_COUNT):
		var angle: float = (TAU / float(BALBAL_COUNT)) * float(i) + 0.35
		var pos := Vector3(cos(angle) * BALBAL_RADIUS, 0.0, sin(angle) * BALBAL_RADIUS)

		var marker := Node3D.new()
		marker.name = "Balbal_%d" % (i + 1)
		marker.position = pos
		marker.rotation.y = -angle + PI * 0.5

		var pillar_mesh := BoxMesh.new()
		var pillar_h: float = 2.6 + float(i % 3) * 0.55
		pillar_mesh.size = Vector3(0.75, pillar_h, 0.55)
		var pillar := MeshInstance3D.new()
		pillar.mesh = pillar_mesh
		pillar.position = Vector3(0.0, pillar_h * 0.5, 0.0)
		pillar.material_override = stone_mat
		marker.add_child(pillar)

		var head_mesh := SphereMesh.new()
		head_mesh.radius = 0.36
		head_mesh.height = 0.72
		head_mesh.radial_segments = 6
		head_mesh.rings = 4
		var head := MeshInstance3D.new()
		head.mesh = head_mesh
		head.position = Vector3(0.0, pillar_h + 0.32, 0.0)
		head.material_override = stone_mat
		marker.add_child(head)

		var rune_mesh := BoxMesh.new()
		rune_mesh.size = Vector3(0.18, 0.9, 0.08)
		var rune := MeshInstance3D.new()
		rune.mesh = rune_mesh
		rune.position = Vector3(0.0, pillar_h * 0.55, 0.28)
		rune.material_override = rune_mat
		marker.add_child(rune)

		balbal_root.add_child(marker)

	_world_root.add_child(balbal_root)


func _build_ambient_dust_particles() -> void:
	var dust := CPUParticles3D.new()
	dust.name = "BozkirTozParcaciklari"
	dust.position = Vector3(0.0, 2.5, 0.0)
	dust.amount = 36
	dust.lifetime = 5.5
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(26.0, 4.0, 26.0)
	dust.direction = Vector3(1.0, 0.12, 0.35)
	dust.spread = 35.0
	dust.initial_velocity_min = 0.35
	dust.initial_velocity_max = 0.95
	dust.gravity = Vector3.ZERO
	dust.scale_amount_min = 0.05
	dust.scale_amount_max = 0.11

	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dust.mesh = dot
	dust.material_override = _make_material(Color(0.98, 0.88, 0.62), 0.5, 0.0, Color(0.96, 0.82, 0.48), 0.9)
	_world_root.add_child(dust)


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "BozkirCamera"
	cam.position = Vector3(16.0, 9.5, 24.0)
	cam.fov = 58.0
	cam.far = 320.0
	cam.look_at(Vector3(-3.0, 2.5, -2.0), Vector3.UP)
	cam.current = true
	_world_root.add_child(cam)
