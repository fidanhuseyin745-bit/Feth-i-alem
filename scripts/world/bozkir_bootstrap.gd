extends Node3D

## ÖTÜKEN: Kök Börü — 5 Bölgeli, Yüksek FPS'li Bozkır Dünyası
## Godot 4.3+ / GLES3 (Compatibility) / Vertex Color + Paylaşılan Materyal Cache
## Harici .glb/.png olmadan çalışır; res://assets/models/otag.glb varsa otomatik yükler.

const WORLD_SIZE: float = 320.0
const HALF_WORLD: float = 160.0
const GRID_RES: int = 56
const CHUNK_COUNT: int = 4
const MOUNTAIN_COUNT: int = 22
const MOUNTAIN_RING_RADIUS: float = 148.0
const BALBAL_COUNT: int = 8

@export var auto_build_on_ready: bool = true
@export var create_preview_camera: bool = true
@export var initial_graphics_preset: int = 0 # 0: Hızlı, 1: Dengeli, 2: Güzel

var _world_root: Node3D
var _material_cache: Dictionary = {}
var _terrain_noise: FastNoiseLite
var _sun: DirectionalLight3D
var _env: Environment
var _grass_chunks: Array[MultiMeshInstance3D] = []
var _rock_chunks: Array[MultiMeshInstance3D] = []
var _tree_chunks: Array[MultiMeshInstance3D] = []
var _campfire_sparks: CPUParticles3D
var _campfire_light: OmniLight3D
var _fire_flicker_time: float = 0.0
var _current_preset: int = 0


func _ready() -> void:
	add_to_group("world_bootstrap")
	_current_preset = initial_graphics_preset
	if auto_build_on_ready:
		build_world()


func _process(delta: float) -> void:
	if _campfire_light != null:
		_fire_flicker_time += delta * 7.5
		_campfire_light.light_energy = 1.9 + sin(_fire_flicker_time) * 0.25


func build_world() -> void:
	if _world_root != null:
		_world_root.queue_free()
	_grass_chunks.clear()
	_rock_chunks.clear()
	_tree_chunks.clear()

	_world_root = Node3D.new()
	_world_root.name = "BozkirWorld"
	add_child(_world_root)

	_init_noise()
	_build_environment_and_sun()
	_build_terrain()
	_build_distant_mountains()
	_build_center_han_otagi_village()
	_build_north_ulukayin_and_balbal()
	_build_east_forest()
	_build_west_red_canyon()
	_build_south_gok_nehir()
	_build_chunked_multimeshes()
	apply_graphics_preset(_current_preset)

	if create_preview_camera:
		_build_camera()


func _init_noise() -> void:
	_terrain_noise = FastNoiseLite.new()
	_terrain_noise.seed = 4242
	_terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_terrain_noise.frequency = 0.014
	_terrain_noise.fractal_octaves = 3


func _get_mat(key: String, albedo: Color, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0, use_vertex_color: bool = false) -> StandardMaterial3D:
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = 0.92
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.vertex_color_use_as_albedo = use_vertex_color
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_material_cache[key] = mat
	return mat


func _try_load_optional_glb(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
	return null


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_disable_shadows_recursive(child)


func get_terrain_height(x: float, z: float) -> float:
	var dist_center: float = Vector2(x, z).length()
	var n: float = _terrain_noise.get_noise_2d(x, z)
	var h: float = n * 4.2 + 0.5

	# Merkez köy düzlüğü (Han Otağı)
	if dist_center < 28.0:
		var t: float = clampf((dist_center - 16.0) / 12.0, 0.0, 1.0)
		h = lerpf(0.0, h, t)

	# Güney nehir/göl çanağı
	if z > 42.0:
		var river_t: float = clampf((z - 42.0) / 26.0, 0.0, 1.0)
		h -= river_t * 3.8

	# Batı Kızıl Kanyon yükseltisi
	if x < -45.0:
		var west_t: float = clampf((-x - 45.0) / 48.0, 0.0, 1.0)
		h += west_t * 7.5 + absf(n) * 3.0 * west_t

	# Kuzey Ulukayın kutsal tümseği
	var north_dist: float = Vector2(x, z + 68.0).length()
	if north_dist < 32.0:
		h += (1.0 - north_dist / 32.0) * 3.2

	# Dış kenar dağ eteği
	var edge_dist: float = maxf(absf(x), absf(z))
	if edge_dist > 115.0:
		var e: float = clampf((edge_dist - 115.0) / 45.0, 0.0, 1.0)
		h += e * e * 18.0

	return h


func _get_terrain_color(x: float, z: float, h: float) -> Color:
	if h > 11.5:
		return Color(0.90, 0.91, 0.94) # Kar
	if x < -48.0 and h > 3.5:
		return Color(0.58, 0.28, 0.20) # Kızıl Kanyon
	if z > 46.0 and h < -0.5:
		return Color(0.68, 0.60, 0.42) # Kumlu/çakıllı kıyı
	if x > 42.0:
		return Color(0.24, 0.36, 0.18) # Koyu orman tabanı
	if h > 5.0:
		return Color(0.46, 0.44, 0.42) # Gri kayalık
	if h > 1.8:
		return Color(0.62, 0.54, 0.28) # Altın sarısı bozkır otu
	return Color(0.38, 0.48, 0.22) # Yeşil bozkır


func get_region_name(pos: Vector3) -> String:
	if pos.z > 40.0:
		return "Gök Nehir"
	if pos.x < -40.0:
		return "Kızıl Kanyon"
	if pos.x > 40.0:
		return "Doğu Ormanı"
	if pos.z < -40.0:
		return "Ulukayın Kutsal Alanı"
	return "Han Otağı"


func _build_environment_and_sun() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.42, 0.64)
	sky_mat.sky_horizon_color = Color(0.92, 0.68, 0.42)
	sky_mat.ground_bottom_color = Color(0.26, 0.22, 0.16)
	sky_mat.ground_horizon_color = Color(0.76, 0.58, 0.38)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.7
	_env.ambient_light_energy = 0.9
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.84, 0.69, 0.50)
	_env.fog_depth_begin = 90.0
	_env.fog_depth_end = 220.0
	_env.fog_density = 0.0045

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = _env
	_world_root.add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "Gunes"
	_sun.light_color = Color(1.0, 0.88, 0.68)
	_sun.light_energy = 1.35
	_sun.shadow_enabled = false
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 30.0
	_sun.rotation_degrees = Vector3(-34.0, 36.0, 0.0)
	_world_root.add_child(_sun)


func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step: float = WORLD_SIZE / float(GRID_RES)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize((GRID_RES + 1) * (GRID_RES + 1))
	colors.resize((GRID_RES + 1) * (GRID_RES + 1))

	for iz: int in range(GRID_RES + 1):
		for ix: int in range(GRID_RES + 1):
			var idx: int = iz * (GRID_RES + 1) + ix
			var wx: float = -HALF_WORLD + float(ix) * step
			var wz: float = -HALF_WORLD + float(iz) * step
			var wy: float = get_terrain_height(wx, wz)
			verts[idx] = Vector3(wx, wy, wz)
			colors[idx] = _get_terrain_color(wx, wz, wy)

	for iz: int in range(GRID_RES):
		for ix: int in range(GRID_RES):
			var i0: int = iz * (GRID_RES + 1) + ix
			var i1: int = i0 + 1
			var i2: int = i0 + (GRID_RES + 1)
			var i3: int = i2 + 1

			st.set_color(colors[i0])
			st.add_vertex(verts[i0])
			st.set_color(colors[i1])
			st.add_vertex(verts[i1])
			st.set_color(colors[i2])
			st.add_vertex(verts[i2])

			st.set_color(colors[i1])
			st.add_vertex(verts[i1])
			st.set_color(colors[i3])
			st.add_vertex(verts[i3])
			st.set_color(colors[i2])
			st.add_vertex(verts[i2])

	st.generate_normals()
	var terrain_mesh: ArrayMesh = st.commit()

	var body := StaticBody3D.new()
	body.name = "BozkirArazi"

	var mi := MeshInstance3D.new()
	mi.mesh = terrain_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _get_mat("terrain_vc", Color.WHITE, Color(0, 0, 0), 0.0, true)
	body.add_child(mi)

	var col := CollisionShape3D.new()
	col.shape = terrain_mesh.create_trimesh_shape()
	body.add_child(col)

	_world_root.add_child(body)


func _build_distant_mountains() -> void:
	var root := Node3D.new()
	root.name = "UzakDaglar"
	var rock_mat := _get_mat("mtn_rock", Color(0.36, 0.34, 0.38))
	var snow_mat := _get_mat("mtn_snow", Color(0.92, 0.91, 0.94))

	for i: int in range(MOUNTAIN_COUNT):
		var a: float = (TAU / float(MOUNTAIN_COUNT)) * float(i)
		var r: float = MOUNTAIN_RING_RADIUS + float((i % 3) * 8)
		var h: float = 28.0 + float((i * 7) % 18)
		var rad: float = 20.0 + float((i * 5) % 10)

		var peak := Node3D.new()
		peak.position = Vector3(cos(a) * r, 0.0, sin(a) * r)

		var cone := CylinderMesh.new()
		cone.top_radius = 1.6
		cone.bottom_radius = rad
		cone.height = h
		cone.radial_segments = 6
		var m := MeshInstance3D.new()
		m.mesh = cone
		m.position = Vector3(0.0, h * 0.5, 0.0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.material_override = rock_mat
		peak.add_child(m)

		var cap := CylinderMesh.new()
		cap.top_radius = 0.8
		cap.bottom_radius = rad * 0.36
		cap.height = h * 0.28
		cap.radial_segments = 6
		var cm := MeshInstance3D.new()
		cm.mesh = cap
		cm.position = Vector3(0.0, h * 0.86, 0.0)
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cm.material_override = snow_mat
		peak.add_child(cm)

		root.add_child(peak)

	_world_root.add_child(root)


func _build_otag_unit(pos: Vector3, scale_f: float, name_str: String, is_main: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = name_str
	root.position = Vector3(pos.x, get_terrain_height(pos.x, pos.z), pos.z)
	root.scale = Vector3.ONE * scale_f

	if is_main:
		var custom_glb: Node3D = _try_load_optional_glb("res://assets/models/otag.glb")
		if custom_glb != null:
			_disable_shadows_recursive(custom_glb)
			root.add_child(custom_glb)
			return root

	var wall_mat := _get_mat("otag_wall", Color(0.86, 0.80, 0.68))
	var roof_mat := _get_mat("otag_roof", Color(0.62, 0.18, 0.14) if is_main else Color(0.52, 0.28, 0.18))
	var wood_mat := _get_mat("wood_dark", Color(0.30, 0.19, 0.10))

	var wall_m := CylinderMesh.new()
	wall_m.top_radius = 3.8
	wall_m.bottom_radius = 4.0
	wall_m.height = 2.4
	wall_m.radial_segments = 10
	var wall := MeshInstance3D.new()
	wall.mesh = wall_m
	wall.position = Vector3(0.0, 1.2, 0.0)
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.material_override = wall_mat
	root.add_child(wall)

	var roof_m := CylinderMesh.new()
	roof_m.top_radius = 0.65
	roof_m.bottom_radius = 4.35
	roof_m.height = 2.0
	roof_m.radial_segments = 10
	var roof := MeshInstance3D.new()
	roof.mesh = roof_m
	roof.position = Vector3(0.0, 3.4, 0.0)
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof.material_override = roof_mat
	root.add_child(roof)

	var door_m := BoxMesh.new()
	door_m.size = Vector3(1.2, 1.8, 0.4)
	var door := MeshInstance3D.new()
	door.mesh = door_m
	door.position = Vector3(0.0, 0.9, 3.9)
	door.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	door.material_override = wood_mat
	root.add_child(door)

	return root


func _build_center_han_otagi_village() -> void:
	var village := Node3D.new()
	village.name = "HanOtagiKoyu"

	# Büyük Han Otağı
	village.add_child(_build_otag_unit(Vector3(0.0, 0.0, 0.0), 1.25, "HanOtagi", true))

	# 5 küçük çadır
	var tent_positions: Array[Vector3] = [
		Vector3(-12.0, 0.0, -4.0),
		Vector3(12.0, 0.0, -5.0),
		Vector3(-14.0, 0.0, 9.0),
		Vector3(13.0, 0.0, 10.0),
		Vector3(0.0, 0.0, -15.0)
	]
	for i: int in range(tent_positions.size()):
		village.add_child(_build_otag_unit(tent_positions[i], 0.65, "Cadir_%d" % (i + 1), false))

	# Büyük kamp ateşi
	var fire_pos := Vector3(0.0, get_terrain_height(0.0, 9.0), 9.0)
	var fire_m := SphereMesh.new()
	fire_m.radius = 0.55
	fire_m.height = 0.9
	fire_m.radial_segments = 6
	fire_m.rings = 4
	var fire := MeshInstance3D.new()
	fire.mesh = fire_m
	fire.position = fire_pos + Vector3(0.0, 0.4, 0.0)
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.material_override = _get_mat("fire_glow", Color(1.0, 0.56, 0.14), Color(1.0, 0.48, 0.08), 2.2)
	village.add_child(fire)

	_campfire_light = OmniLight3D.new()
	_campfire_light.position = fire_pos + Vector3(0.0, 1.3, 0.0)
	_campfire_light.light_color = Color(1.0, 0.62, 0.25)
	_campfire_light.light_energy = 1.9
	_campfire_light.omni_range = 13.0
	village.add_child(_campfire_light)

	_campfire_sparks = CPUParticles3D.new()
	_campfire_sparks.position = fire_pos + Vector3(0.0, 0.7, 0.0)
	_campfire_sparks.amount = 10
	_campfire_sparks.lifetime = 1.2
	_campfire_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_campfire_sparks.emission_sphere_radius = 0.25
	_campfire_sparks.direction = Vector3(0.0, 1.0, 0.0)
	_campfire_sparks.spread = 20.0
	_campfire_sparks.initial_velocity_min = 1.0
	_campfire_sparks.initial_velocity_max = 2.2
	_campfire_sparks.gravity = Vector3(0.0, 0.3, 0.0)
	_campfire_sparks.scale_amount_min = 0.07
	_campfire_sparks.scale_amount_max = 0.14
	var sp := BoxMesh.new()
	sp.size = Vector3(0.1, 0.1, 0.1)
	_campfire_sparks.mesh = sp
	_campfire_sparks.material_override = _get_mat("spark_mat", Color(1.0, 0.75, 0.24), Color(1.0, 0.55, 0.12), 2.2)
	village.add_child(_campfire_sparks)

	# Tuğ / sancaklar
	var pole_mat := _get_mat("wood_dark", Color(0.30, 0.19, 0.10))
	var flag_mat := _get_mat("banner_turq", Color(0.18, 0.62, 0.80), Color(0.12, 0.45, 0.62), 0.4)
	for side: float in [-1.0, 1.0]:
		var bp := Vector3(side * 6.5, get_terrain_height(side * 6.5, 6.0), 6.0)
		var pole_m := CylinderMesh.new()
		pole_m.top_radius = 0.08
		pole_m.bottom_radius = 0.11
		pole_m.height = 5.4
		pole_m.radial_segments = 6
		var pole := MeshInstance3D.new()
		pole.mesh = pole_m
		pole.position = bp + Vector3(0.0, 2.7, 0.0)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pole.material_override = pole_mat
		village.add_child(pole)

		var flag_m := BoxMesh.new()
		flag_m.size = Vector3(1.1, 2.1, 0.06)
		var flag := MeshInstance3D.new()
		flag.mesh = flag_m
		flag.position = bp + Vector3(0.6 * side, 4.1, 0.0)
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flag.material_override = flag_mat
		village.add_child(flag)

	# Erzak arabası
	var cart_pos := Vector3(8.5, get_terrain_height(8.5, 2.0), 2.0)
	var cart_m := BoxMesh.new()
	cart_m.size = Vector3(1.8, 0.8, 3.0)
	var cart := MeshInstance3D.new()
	cart.mesh = cart_m
	cart.position = cart_pos + Vector3(0.0, 0.8, 0.0)
	cart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cart.material_override = pole_mat
	village.add_child(cart)

	_world_root.add_child(village)


func _build_north_ulukayin_and_balbal() -> void:
	var north := Node3D.new()
	north.name = "UlukayinVeBalbal"
	var center := Vector3(0.0, get_terrain_height(0.0, -68.0), -68.0)

	# Dev Ulukayın ağacı
	var trunk_m := CylinderMesh.new()
	trunk_m.top_radius = 0.8
	trunk_m.bottom_radius = 1.6
	trunk_m.height = 11.0
	trunk_m.radial_segments = 8
	var trunk := MeshInstance3D.new()
	trunk.mesh = trunk_m
	trunk.position = center + Vector3(0.0, 5.5, 0.0)
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trunk.material_override = _get_mat("ulukayin_bark", Color(0.28, 0.21, 0.14))
	north.add_child(trunk)

	var leaf_mat := _get_mat("ulukayin_leaf", Color(0.22, 0.46, 0.24))
	var offsets: Array[Vector3] = [Vector3(0, 12, 0), Vector3(2.8, 10.2, 1.4), Vector3(-2.6, 10.5, -1.2)]
	var radii: Array[float] = [4.8, 3.1, 3.3]
	for i: int in range(offsets.size()):
		var sph := SphereMesh.new()
		sph.radius = radii[i]
		sph.height = radii[i] * 1.5
		sph.radial_segments = 7
		sph.rings = 4
		var crown := MeshInstance3D.new()
		crown.mesh = sph
		crown.position = center + offsets[i]
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crown.material_override = leaf_mat
		north.add_child(crown)

	# Balbal çemberi
	var stone_mat := _get_mat("balbal_stone", Color(0.45, 0.44, 0.42))
	var rune_mat := _get_mat("balbal_rune", Color(0.22, 0.78, 0.96), Color(0.20, 0.70, 0.92), 1.1)
	for i: int in range(BALBAL_COUNT):
		var a: float = (TAU / float(BALBAL_COUNT)) * float(i)
		var bx: float = cos(a) * 16.0
		var bz: float = -68.0 + sin(a) * 16.0
		var by: float = get_terrain_height(bx, bz)

		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 2.9, 0.55)
		var b := MeshInstance3D.new()
		b.mesh = bm
		b.position = Vector3(bx, by + 1.45, bz)
		b.rotation.y = -a + PI * 0.5
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.material_override = stone_mat
		north.add_child(b)

		var rm := BoxMesh.new()
		rm.size = Vector3(0.18, 0.95, 0.08)
		var r := MeshInstance3D.new()
		r.mesh = rm
		r.position = Vector3(0.0, 0.15, 0.28)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.material_override = rune_mat
		b.add_child(r)

	_world_root.add_child(north)


func _build_east_forest() -> void:
	var forest := Node3D.new()
	forest.name = "DoguOrmani"
	var bark := _get_mat("tree_bark", Color(0.28, 0.19, 0.11))
	var pine_mat := _get_mat("pine_leaf", Color(0.16, 0.34, 0.18))
	var birch_mat := _get_mat("birch_leaf", Color(0.46, 0.54, 0.20))

	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i: int in range(28):
		var tx: float = rng.randf_range(46.0, 108.0)
		var tz: float = rng.randf_range(-52.0, 32.0)
		var ty: float = get_terrain_height(tx, tz)

		var trunk_m := CylinderMesh.new()
		trunk_m.top_radius = 0.22
		trunk_m.bottom_radius = 0.36
		trunk_m.height = 4.2
		trunk_m.radial_segments = 6
		var tr := MeshInstance3D.new()
		tr.mesh = trunk_m
		tr.position = Vector3(tx, ty + 2.1, tz)
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tr.material_override = bark
		forest.add_child(tr)

		if i % 2 == 0:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.15
			cone.bottom_radius = 1.9
			cone.height = 5.4
			cone.radial_segments = 6
			var c := MeshInstance3D.new()
			c.mesh = cone
			c.position = Vector3(tx, ty + 5.6, tz)
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.material_override = pine_mat
			forest.add_child(c)
		else:
			var sph := SphereMesh.new()
			sph.radius = 2.0
			sph.height = 3.2
			sph.radial_segments = 6
			sph.rings = 4
			var s := MeshInstance3D.new()
			s.mesh = sph
			s.position = Vector3(tx, ty + 5.2, tz)
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s.material_override = birch_mat
			forest.add_child(s)

	_world_root.add_child(forest)


func _build_west_red_canyon() -> void:
	var canyon := Node3D.new()
	canyon.name = "KizilKanyon"
	var red_rock := _get_mat("red_rock", Color(0.56, 0.27, 0.19))
	var dark_cave := _get_mat("dark_cave", Color(0.10, 0.09, 0.11))

	var base := Vector3(-76.0, get_terrain_height(-76.0, -10.0), -10.0)
	# Taş kemer / mağara girişi
	for side: float in [-1.0, 1.0]:
		var pm := BoxMesh.new()
		pm.size = Vector3(3.2, 8.5, 4.0)
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.position = base + Vector3(0.0, 4.2, side * 4.5)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.material_override = red_rock
		canyon.add_child(p)

	var arch_m := BoxMesh.new()
	arch_m.size = Vector3(3.6, 2.8, 12.6)
	var arch := MeshInstance3D.new()
	arch.mesh = arch_m
	arch.position = base + Vector3(0.0, 8.8, 0.0)
	arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arch.material_override = red_rock
	canyon.add_child(arch)

	var cave_m := BoxMesh.new()
	cave_m.size = Vector3(1.2, 6.2, 5.8)
	var cave := MeshInstance3D.new()
	cave.mesh = cave_m
	cave.position = base + Vector3(-1.2, 3.1, 0.0)
	cave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cave.material_override = dark_cave
	canyon.add_child(cave)

	_world_root.add_child(canyon)


func _build_south_gok_nehir() -> void:
	var river := Node3D.new()
	river.name = "GokNehir"

	var water_m := PlaneMesh.new()
	water_m.size = Vector2(220.0, 62.0)
	var water := MeshInstance3D.new()
	water.mesh = water_m
	water.position = Vector3(0.0, -0.8, 76.0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.material_override = _get_mat("gok_water", Color(0.16, 0.48, 0.72), Color(0.08, 0.28, 0.46), 0.25)
	river.add_child(water)

	# Üzerinden geçilebilen ahşap köprü
	var bridge_body := StaticBody3D.new()
	bridge_body.name = "AhsapKopru"
	var plank_m := BoxMesh.new()
	plank_m.size = Vector3(5.6, 0.45, 28.0)
	var plank := MeshInstance3D.new()
	plank.mesh = plank_m
	plank.position = Vector3(0.0, 0.2, 58.0)
	plank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plank.material_override = _get_mat("wood_dark", Color(0.30, 0.19, 0.10))
	bridge_body.add_child(plank)

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(5.6, 0.5, 28.0)
	col.shape = bs
	col.position = Vector3(0.0, 0.2, 58.0)
	bridge_body.add_child(col)
	river.add_child(bridge_body)

	_world_root.add_child(river)


func _build_chunked_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	var grass_mesh := PrismMesh.new()
	grass_mesh.size = Vector3(0.34, 0.65, 0.22)
	var grass_mat := _get_mat("grass_tuft", Color(0.42, 0.52, 0.22))

	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.55
	rock_mesh.height = 0.65
	rock_mesh.radial_segments = 5
	rock_mesh.rings = 3
	var rock_mat := _get_mat("small_rock", Color(0.46, 0.44, 0.40))

	var chunk_size: float = WORLD_SIZE / float(CHUNK_COUNT)
	for cz: int in range(CHUNK_COUNT):
		for cx: int in range(CHUNK_COUNT):
			var min_x: float = -HALF_WORLD + float(cx) * chunk_size
			var min_z: float = -HALF_WORLD + float(cz) * chunk_size

			var g_mm := MultiMesh.new()
			g_mm.transform_format = MultiMesh.TRANSFORM_3D
			g_mm.mesh = grass_mesh
			g_mm.instance_count = 14
			for i: int in range(14):
				var gx: float = rng.randf_range(min_x, min_x + chunk_size)
				var gz: float = rng.randf_range(min_z, min_z + chunk_size)
				var gy: float = get_terrain_height(gx, gz)
				var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0))
				g_mm.set_instance_transform(i, Transform3D(basis, Vector3(gx, gy + 0.28, gz)))
			var g_inst := MultiMeshInstance3D.new()
			g_inst.multimesh = g_mm
			g_inst.material_override = grass_mat
			g_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_inst.visibility_range_end = 45.0
			_world_root.add_child(g_inst)
			_grass_chunks.append(g_inst)

			var r_mm := MultiMesh.new()
			r_mm.transform_format = MultiMesh.TRANSFORM_3D
			r_mm.mesh = rock_mesh
			r_mm.instance_count = 4
			for i: int in range(4):
				var rx: float = rng.randf_range(min_x, min_x + chunk_size)
				var rz: float = rng.randf_range(min_z, min_z + chunk_size)
				var ry: float = get_terrain_height(rx, rz)
				var s: float = rng.randf_range(0.7, 1.5)
				var basis := Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(s, s * 0.7, s))
				r_mm.set_instance_transform(i, Transform3D(basis, Vector3(rx, ry + 0.15, rz)))
			var r_inst := MultiMeshInstance3D.new()
			r_inst.multimesh = r_mm
			r_inst.material_override = rock_mat
			r_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			r_inst.visibility_range_end = 80.0
			_world_root.add_child(r_inst)
			_rock_chunks.append(r_inst)


func apply_graphics_preset(preset_index: int) -> void:
	_current_preset = clampi(preset_index, 0, 2)
	var grass_dist: float = 32.0
	var rock_dist: float = 60.0
	var enable_shadows: bool = false
	var fog_enabled: bool = true

	if _current_preset == 1: # Dengeli
		grass_dist = 45.0
		rock_dist = 80.0
		enable_shadows = false
		fog_enabled = true
	elif _current_preset == 2: # Güzel
		grass_dist = 65.0
		rock_dist = 110.0
		enable_shadows = true
		fog_enabled = true

	for g: MultiMeshInstance3D in _grass_chunks:
		if is_instance_valid(g):
			g.visibility_range_end = grass_dist
	for r: MultiMeshInstance3D in _rock_chunks:
		if is_instance_valid(r):
			r.visibility_range_end = rock_dist
	if _sun != null:
		_sun.shadow_enabled = enable_shadows
	if _env != null:
		_env.fog_enabled = fog_enabled
	if _campfire_sparks != null:
		_campfire_sparks.emitting = (_current_preset >= 1)


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "BozkirCamera"
	cam.position = Vector3(18.0, 12.0, 26.0)
	cam.fov = 58.0
	cam.far = 260.0
	cam.look_at(Vector3(0.0, 2.0, 0.0), Vector3.UP)
	cam.current = true
	_world_root.add_child(cam)
