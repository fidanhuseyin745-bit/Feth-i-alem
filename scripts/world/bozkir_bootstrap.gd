extends Node3D

## ÖTÜKEN: Kök Börü — 640x640m Tarihi Gerçekçi Low-Poly Bozkır Dünyası
## Godot 4.3+ / GLES3 (Compatibility) / Zero-Texture GLSL Shader + 8 Bölge + Yol Ağı
## Harici .glb/.png/.wav olmadan çalışır; res://assets/models/otag.glb varsa otomatik yükler.

const WORLD_SIZE: float = 640.0
const HALF_WORLD: float = 320.0
const GRID_RES: int = 96
const CHUNK_COUNT: int = 6
const MOUNTAIN_COUNT: int = 26
const MOUNTAIN_RING_RADIUS: float = 298.0

@export var auto_build_on_ready: bool = true
@export var create_preview_camera: bool = true
@export var initial_graphics_preset: int = 1 # 0: Hızlı, 1: Dengeli, 2: Güzel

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
var _current_preset: int = 1
var _waypoint_beacon: MeshInstance3D

# 8 Bölge ve oba tanımları (Harita, Hızlı Git ve Yol Ağı aynı veriyi kullanır)
const OBA_DATA: Array[Dictionary] = [
	{
		"id": "han_otagi",
		"name": "Han Otağı",
		"faction": "Dost Başkent",
		"features": "Demirci, Ahır, Erzak, Sancak",
		"pos": Vector2(0.0, 0.0),
		"fast_travel": true,
		"color": Color(0.55, 0.72, 0.68)
	},
	{
		"id": "bozkurt_obasi",
		"name": "Bozkurt Obası",
		"faction": "Dost Savaşçı",
		"features": "Okçuluk, Silah Rafları, Alpler",
		"pos": Vector2(-135.0, -125.0),
		"fast_travel": true,
		"color": Color(0.76, 0.62, 0.34)
	},
	{
		"id": "akca_kervan",
		"name": "Akça Kervan Obası",
		"faction": "Tarafsız Tüccar",
		"features": "Pazar, İpek, Kuyu, Şifacı",
		"pos": Vector2(128.0, 122.0),
		"fast_travel": true,
		"color": Color(0.84, 0.78, 0.62)
	},
	{
		"id": "kizilkir_haydut",
		"name": "Kızılkır Haydut Obası",
		"faction": "Düşman Yağmacı",
		"features": "Tahkimat, Yağma, Haydutlar",
		"pos": Vector2(-145.0, 138.0),
		"fast_travel": false,
		"color": Color(0.68, 0.22, 0.18)
	},
	{
		"id": "ulukayin_kam",
		"name": "Ulukayın & Kam Obası",
		"faction": "Kutsal Alan",
		"features": "Balbal, Kurgan, Ayin Ateşi",
		"pos": Vector2(0.0, -165.0),
		"fast_travel": true,
		"color": Color(0.42, 0.68, 0.72)
	},
	{
		"id": "kizil_kanyon",
		"name": "Kızıl Kanyon & Tepegöz İni",
		"faction": "Tehlikeli Bölge",
		"features": "Mağara, Sütunlar, Tepegöz",
		"pos": Vector2(-188.0, -12.0),
		"fast_travel": false,
		"color": Color(0.64, 0.32, 0.24)
	},
	{
		"id": "dogu_ormani",
		"name": "Doğu Kara Ormanı",
		"faction": "Vahşi Orman",
		"features": "Gözetleme Kulesi, Pusu Kampı",
		"pos": Vector2(172.0, -42.0),
		"fast_travel": false,
		"color": Color(0.32, 0.42, 0.26)
	},
	{
		"id": "gok_nehir",
		"name": "Gök Nehir Geçidi",
		"faction": "Geçiş Bölgesi",
		"features": "Ana Köprü, Batı Sığ Geçit",
		"pos": Vector2(12.0, 165.0),
		"fast_travel": true,
		"color": Color(0.24, 0.44, 0.50)
	}
]

const ROAD_SEGMENTS: Array[Array] = [
	[Vector2(0, 0), Vector2(-135, -125)],
	[Vector2(0, 0), Vector2(0, -165)],
	[Vector2(0, 0), Vector2(12, 145)],
	[Vector2(12, 145), Vector2(128, 122)],
	[Vector2(0, 0), Vector2(-145, 138)],
	[Vector2(0, 0), Vector2(-188, -12)],
	[Vector2(0, 0), Vector2(172, -42)]
]


func _ready() -> void:
	add_to_group("world_bootstrap")
	_current_preset = initial_graphics_preset
	if auto_build_on_ready:
		build_world()


func _process(delta: float) -> void:
	if _campfire_light != null:
		_fire_flicker_time += delta * 6.8
		_campfire_light.light_energy = 1.65 + sin(_fire_flicker_time) * 0.22


func get_oba_list() -> Array[Dictionary]:
	return OBA_DATA


func get_road_segments() -> Array[Array]:
	return ROAD_SEGMENTS


func get_road_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var min_d: float = 9999.0
	for seg: Array in ROAD_SEGMENTS:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab: Vector2 = b - a
		var denom: float = maxf(0.001, ab.length_squared())
		var t: float = clampf((p - a).dot(ab) / denom, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		var d: float = p.distance_to(closest)
		if d < min_d:
			min_d = d
	return min_d


func is_river_zone(x: float, z: float) -> bool:
	var river_center_z: float = 158.0 + sin(x * 0.015) * 14.0
	return absf(z - river_center_z) < 22.0


func get_terrain_height(x: float, z: float) -> float:
	if _terrain_noise == null:
		_init_noise()
	var dist_center: float = Vector2(x, z).length()
	var n: float = _terrain_noise.get_noise_2d(x, z)
	var h: float = n * 6.5 + 0.6

	# Oba merkezlerini hafif düzleştir
	for oba: Dictionary in OBA_DATA:
		var op: Vector2 = oba["pos"]
		var od: float = Vector2(x, z).distance_to(op)
		if od < 26.0:
			var t: float = clampf((od - 14.0) / 12.0, 0.0, 1.0)
			h = lerpf(0.2, h, t)

	if dist_center < 32.0:
		var ct: float = clampf((dist_center - 18.0) / 14.0, 0.0, 1.0)
		h = lerpf(0.0, h, ct)

	# Güney Gök Nehir yatağı
	var river_center_z: float = 158.0 + sin(x * 0.015) * 14.0
	var river_d: float = absf(z - river_center_z)
	if river_d < 34.0:
		var rt: float = 1.0 - clampf(river_d / 34.0, 0.0, 1.0)
		h -= rt * 5.0

	# Batı Kızıl Kanyon yükseltisi
	if x < -115.0:
		var wt: float = clampf((-x - 115.0) / 95.0, 0.0, 1.0)
		h += wt * 11.0 + absf(n) * 4.5 * wt

	# Dış ufuk dağ eteği
	var edge: float = maxf(absf(x), absf(z))
	if edge > 225.0:
		var et: float = clampf((edge - 225.0) / 95.0, 0.0, 1.0)
		h += et * et * 28.0

	return h


func _get_terrain_color(x: float, z: float, h: float) -> Color:
	var road_d: float = get_road_distance(x, z)
	if road_d < 4.5:
		return Color(0.37, 0.31, 0.22) # Çiğnenmiş toprak kervan yolu
	if is_river_zone(x, z) and h < -0.6:
		return Color(0.39, 0.35, 0.26) # Çakıllı/kumlu kıyı
	if h > 16.5:
		return Color(0.80, 0.80, 0.82) # Soğuk kar
	if x < -110.0 and h > 3.2:
		return Color(0.42, 0.27, 0.21) # #6b4636 koyu kızıl-kahve
	if x > 95.0:
		return Color(0.24, 0.28, 0.17) # Koyu orman tabanı
	if h > 6.5:
		return Color(0.29, 0.29, 0.28) # #4b4a48 arduvaz gri
	if h > 2.2:
		return Color(0.45, 0.41, 0.25) # #73683f kuru saman sarısı
	return Color(0.31, 0.35, 0.20) # #4e5a33 soluk zeytin yeşili


func get_region_name(pos: Vector3) -> String:
	var best_name: String = "Han Otağı"
	var best_dist: float = 9999.0
	var p2 := Vector2(pos.x, pos.z)
	for oba: Dictionary in OBA_DATA:
		var d: float = p2.distance_to(oba["pos"])
		if d < best_dist:
			best_dist = d
			best_name = str(oba["name"])
	return best_name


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
	_build_all_obas_and_landmarks()
	_build_south_river_and_crossings()
	_build_chunked_multimeshes()
	_build_waypoint_beacon()
	apply_graphics_preset(_current_preset)

	if create_preview_camera:
		_build_camera()


func _init_noise() -> void:
	_terrain_noise = FastNoiseLite.new()
	_terrain_noise.seed = 4242
	_terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_terrain_noise.frequency = 0.0085
	_terrain_noise.fractal_octaves = 3


func _get_mat(key: String, albedo: Color, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0, tex_path: String = "") -> StandardMaterial3D:
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = 0.96
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if not tex_path.is_empty() and ResourceLoader.exists(tex_path):
		var tex: Resource = load(tex_path)
		if tex is Texture2D:
			mat.albedo_texture = tex as Texture2D
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_material_cache[key] = mat
	return mat


func _make_terrain_shader_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = world_pos.xz * 0.09;
	vec3 g = texture(grass_tex, uv).rgb;
	vec3 d = texture(dirt_tex, uv * 1.1).rgb;
	vec3 r = texture(rock_tex, uv * 0.65).rgb;
	vec3 base_col = mix(g, COLOR.rgb, 0.45);
	float slope = clamp(1.0 - world_normal.y, 0.0, 1.0);
	vec3 col = mix(base_col, r, smoothstep(0.20, 0.52, slope));
	float low_mask = 1.0 - smoothstep(-2.0, 1.4, world_pos.y);
	col = mix(col, d, low_mask * 0.35);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if ResourceLoader.exists("res://assets/textures/grass_color.jpg"):
		mat.set_shader_parameter("grass_tex", load("res://assets/textures/grass_color.jpg"))
	if ResourceLoader.exists("res://assets/textures/dirt_color.jpg"):
		mat.set_shader_parameter("dirt_tex", load("res://assets/textures/dirt_color.jpg"))
	if ResourceLoader.exists("res://assets/textures/rock_color.jpg"):
		mat.set_shader_parameter("rock_tex", load("res://assets/textures/rock_color.jpg"))
	return mat


func _make_water_shader_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float wave = sin(world_pos.x * 0.25 + TIME * 1.4) * 0.5 + cos(world_pos.z * 0.32 - TIME * 1.1) * 0.5;
	vec3 deep = vec3(0.12, 0.26, 0.29);
	vec3 crest = vec3(0.19, 0.36, 0.39);
	ALBEDO = mix(deep, crest, smoothstep(0.2, 0.85, wave * 0.5 + 0.5));
	ROUGHNESS = 0.88;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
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


func _build_environment_and_sun() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.33, 0.42)
	sky_mat.sky_horizon_color = Color(0.72, 0.58, 0.44)
	sky_mat.ground_bottom_color = Color(0.20, 0.18, 0.15)
	sky_mat.ground_horizon_color = Color(0.58, 0.48, 0.38)
	sky_mat.sun_angle_max = 20.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.48, 0.52, 0.58)
	_env.ambient_light_energy = 0.72
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.0
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.68, 0.58, 0.46)
	_env.fog_depth_begin = 140.0
	_env.fog_depth_end = 420.0
	_env.fog_density = 0.0028

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = _env
	_world_root.add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "Gunes"
	_sun.light_color = Color(0.95, 0.78, 0.56)
	_sun.light_energy = 1.25
	_sun.shadow_enabled = false
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 32.0
	_sun.rotation_degrees = Vector3(-28.0, 42.0, 0.0)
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
			st.set_color(colors[i0]); st.add_vertex(verts[i0])
			st.set_color(colors[i1]); st.add_vertex(verts[i1])
			st.set_color(colors[i2]); st.add_vertex(verts[i2])
			st.set_color(colors[i1]); st.add_vertex(verts[i1])
			st.set_color(colors[i3]); st.add_vertex(verts[i3])
			st.set_color(colors[i2]); st.add_vertex(verts[i2])

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()

	var body := StaticBody3D.new()
	body.name = "BozkirArazi"
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _make_terrain_shader_material()
	body.add_child(mi)

	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	_world_root.add_child(body)


func _build_distant_mountains() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs: int = 64
	var inner_r: float = MOUNTAIN_RING_RADIUS - 28.0
	var peak_r: float = MOUNTAIN_RING_RADIUS + 20.0
	var outer_r: float = MOUNTAIN_RING_RADIUS + 95.0
	var base_y: float = -25.0

	var rock_low := Color(0.27, 0.25, 0.23)
	var rock_mid := Color(0.35, 0.32, 0.29)
	var snow_col := Color(0.74, 0.74, 0.76)

	for i: int in range(segs):
		var a0: float = (TAU / float(segs)) * float(i)
		var a1: float = (TAU / float(segs)) * float(i + 1)

		var h0: float = 34.0 + absf(sin(a0 * 5.0)) * 32.0 + absf(cos(a0 * 11.0)) * 18.0
		var h1: float = 34.0 + absf(sin(a1 * 5.0)) * 32.0 + absf(cos(a1 * 11.0)) * 18.0

		var in0 := Vector3(cos(a0) * inner_r, base_y, sin(a0) * inner_r)
		var in1 := Vector3(cos(a1) * inner_r, base_y, sin(a1) * inner_r)
		var pk0 := Vector3(cos(a0) * peak_r, h0, sin(a0) * peak_r)
		var pk1 := Vector3(cos(a1) * peak_r, h1, sin(a1) * peak_r)
		var out0 := Vector3(cos(a0) * outer_r, base_y, sin(a0) * outer_r)
		var out1 := Vector3(cos(a1) * outer_r, base_y, sin(a1) * outer_r)

		var c_pk0: Color = rock_mid.lerp(snow_col, clampf((h0 - 48.0) / 30.0, 0.0, 0.85))
		var c_pk1: Color = rock_mid.lerp(snow_col, clampf((h1 - 48.0) / 30.0, 0.0, 0.85))

		st.set_color(rock_low); st.add_vertex(in0)
		st.set_color(c_pk0); st.add_vertex(pk0)
		st.set_color(rock_low); st.add_vertex(in1)

		st.set_color(rock_low); st.add_vertex(in1)
		st.set_color(c_pk0); st.add_vertex(pk0)
		st.set_color(c_pk1); st.add_vertex(pk1)

		st.set_color(c_pk0); st.add_vertex(pk0)
		st.set_color(rock_low); st.add_vertex(out0)
		st.set_color(c_pk1); st.add_vertex(pk1)

		st.set_color(c_pk1); st.add_vertex(pk1)
		st.set_color(rock_low); st.add_vertex(out0)
		st.set_color(rock_low); st.add_vertex(out1)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "UzakDagSirasi"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.98
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mi.material_override = mat
	_world_root.add_child(mi)


func _normalize_glb_to_height(root: Node3D, target_height: float) -> void:
	var combined := AABB()
	var has_any: bool = false
	var stack: Array[Array] = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var node: Node = pair[0]
		var xform: Transform3D = pair[1]
		if node is Node3D and node != root:
			xform = xform * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mi := node as MeshInstance3D
			var local_aabb: AABB = xform * mi.get_aabb()
			if not has_any:
				combined = local_aabb
				has_any = true
			else:
				combined = combined.merge(local_aabb)
		for child: Node in node.get_children():
			stack.append([child, xform])
	if has_any and combined.size.y > 0.001:
		var s: float = target_height / combined.size.y
		root.scale = Vector3.ONE * s
		root.position.y = -combined.position.y * s


func _build_yurt(pos: Vector3, scale_f: float, roof_color_key: String, roof_col: Color, _is_main: bool = false) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(pos.x, get_terrain_height(pos.x, pos.z), pos.z)
	root.scale = Vector3.ONE * scale_f

	var wall_mat := _get_mat("felt_wall", Color(0.90, 0.86, 0.78), Color(0, 0, 0), 0.0, "res://assets/textures/felt_color.jpg")
	var wood_mat := _get_mat("dark_oak", Color(0.52, 0.36, 0.24), Color(0, 0, 0), 0.0, "res://assets/textures/wood_color.jpg")
	var trim_red_mat := _get_mat("yurt_trim_red", Color(0.68, 0.14, 0.12))
	var trim_gold_mat := _get_mat("yurt_trim_gold", Color(0.84, 0.66, 0.24))
	var roof_mat := _get_mat(roof_color_key, roof_col)

	# Ana keçe duvar
	var wall_m := CylinderMesh.new()
	wall_m.top_radius = 3.6
	wall_m.bottom_radius = 3.9
	wall_m.height = 2.3
	wall_m.radial_segments = 16
	var wall := MeshInstance3D.new()
	wall.mesh = wall_m
	wall.position = Vector3(0.0, 1.15, 0.0)
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.material_override = wall_mat
	root.add_child(wall)

	# Kızıl-altın işlemeli orta kuşak
	var red_band_m := CylinderMesh.new()
	red_band_m.top_radius = 3.74
	red_band_m.bottom_radius = 3.78
	red_band_m.height = 0.42
	red_band_m.radial_segments = 16
	var red_band := MeshInstance3D.new()
	red_band.mesh = red_band_m
	red_band.position = Vector3(0.0, 1.55, 0.0)
	red_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	red_band.material_override = trim_red_mat if _is_main else wood_mat
	root.add_child(red_band)

	for gy_off: float in [1.33, 1.77]:
		var gold_m := CylinderMesh.new()
		gold_m.top_radius = 3.77
		gold_m.bottom_radius = 3.77
		gold_m.height = 0.06
		gold_m.radial_segments = 16
		var gold_b := MeshInstance3D.new()
		gold_b.mesh = gold_m
		gold_b.position = Vector3(0.0, gy_off, 0.0)
		gold_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gold_b.material_override = trim_gold_mat
		root.add_child(gold_b)

	# Üst ahşap kemer
	var top_band_m := CylinderMesh.new()
	top_band_m.top_radius = 3.68
	top_band_m.bottom_radius = 3.68
	top_band_m.height = 0.18
	top_band_m.radial_segments = 16
	var top_band := MeshInstance3D.new()
	top_band.mesh = top_band_m
	top_band.position = Vector3(0.0, 2.24, 0.0)
	top_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_band.material_override = wood_mat
	root.add_child(top_band)

	# Koni keçe çatı
	var roof_m := CylinderMesh.new()
	roof_m.top_radius = 0.88
	roof_m.bottom_radius = 4.18
	roof_m.height = 1.95
	roof_m.radial_segments = 16
	var roof := MeshInstance3D.new()
	roof.mesh = roof_m
	roof.position = Vector3(0.0, 3.25, 0.0)
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof.material_override = roof_mat
	root.add_child(roof)

	# Tepe tündük halkası (ahşap taç)
	var tunduk_m := CylinderMesh.new()
	tunduk_m.top_radius = 0.96
	tunduk_m.bottom_radius = 1.02
	tunduk_m.height = 0.28
	tunduk_m.radial_segments = 12
	var tunduk := MeshInstance3D.new()
	tunduk.mesh = tunduk_m
	tunduk.position = Vector3(0.0, 4.26, 0.0)
	tunduk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tunduk.material_override = wood_mat
	root.add_child(tunduk)

	var tunduk_in_m := CylinderMesh.new()
	tunduk_in_m.top_radius = 0.72
	tunduk_in_m.bottom_radius = 0.72
	tunduk_in_m.height = 0.30
	tunduk_in_m.radial_segments = 10
	var tunduk_in := MeshInstance3D.new()
	tunduk_in.mesh = tunduk_in_m
	tunduk_in.position = Vector3(0.0, 4.28, 0.0)
	tunduk_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tunduk_in.material_override = trim_gold_mat if _is_main else wood_mat
	root.add_child(tunduk_in)

	# Ana otağ için ahşap çatı kirişleri + duvar direkleri
	if _is_main:
		for rib_i: int in range(8):
			var ang: float = (TAU / 8.0) * float(rib_i)
			var rib_m := BoxMesh.new()
			rib_m.size = Vector3(0.10, 0.10, 3.85)
			var rib := MeshInstance3D.new()
			rib.mesh = rib_m
			rib.position = Vector3(sin(ang) * 2.48, 3.25, cos(ang) * 2.48)
			rib.rotation = Vector3(0.54, ang, 0.0)
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rib.material_override = wood_mat
			root.add_child(rib)

			var post_m := BoxMesh.new()
			post_m.size = Vector3(0.18, 2.32, 0.18)
			var post := MeshInstance3D.new()
			post.mesh = post_m
			post.position = Vector3(sin(ang) * 3.82, 1.16, cos(ang) * 3.82)
			post.rotation.y = ang
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			post.material_override = wood_mat
			root.add_child(post)

	# Oymalı ahşap kapı + söve + üst rulo keçe + altın kapı halkaları
	var door_m := BoxMesh.new()
	door_m.size = Vector3(1.22, 1.78, 0.34)
	var door := MeshInstance3D.new()
	door.mesh = door_m
	door.position = Vector3(0.0, 0.89, 3.80)
	door.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	door.material_override = wood_mat
	root.add_child(door)

	for side: float in [-0.68, 0.68]:
		var jamb_m := BoxMesh.new()
		jamb_m.size = Vector3(0.20, 2.04, 0.44)
		var jamb := MeshInstance3D.new()
		jamb.mesh = jamb_m
		jamb.position = Vector3(side, 1.02, 3.84)
		jamb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jamb.material_override = wood_mat
		root.add_child(jamb)

	var lintel_m := BoxMesh.new()
	lintel_m.size = Vector3(1.66, 0.24, 0.48)
	var lintel := MeshInstance3D.new()
	lintel.mesh = lintel_m
	lintel.position = Vector3(0.0, 1.98, 3.86)
	lintel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lintel.material_override = wood_mat
	root.add_child(lintel)

	var roll_m := CylinderMesh.new()
	roll_m.top_radius = 0.16
	roll_m.bottom_radius = 0.16
	roll_m.height = 1.48
	roll_m.radial_segments = 10
	var roll := MeshInstance3D.new()
	roll.mesh = roll_m
	roll.position = Vector3(0.0, 2.16, 3.92)
	roll.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	roll.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roll.material_override = wall_mat
	root.add_child(roll)

	for ring_x: float in [-0.22, 0.22]:
		var ring_m := SphereMesh.new()
		ring_m.radius = 0.07
		ring_m.height = 0.14
		var ring := MeshInstance3D.new()
		ring.mesh = ring_m
		ring.position = Vector3(ring_x, 0.92, 4.00)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = trim_gold_mat
		root.add_child(ring)

	return root

func _build_all_obas_and_landmarks() -> void:
	# 1. Han Otağı (Merkez)
	var han := Node3D.new()
	han.name = "HanOtagi"
	han.add_child(_build_yurt(Vector3(0, 0, 0), 1.18, "roof_crimson", Color(0.43, 0.14, 0.12), true))
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i) + 0.65
		han.add_child(_build_yurt(Vector3(cos(a) * 16.0, 0, sin(a) * 16.0), 0.72, "roof_beige", Color(0.55, 0.48, 0.38)))

	# Tozlu toprak meydan yaması
	var plaza_m := CylinderMesh.new()
	plaza_m.top_radius = 20.0
	plaza_m.bottom_radius = 20.5
	plaza_m.height = 0.08
	plaza_m.radial_segments = 18
	var plaza := MeshInstance3D.new()
	plaza.mesh = plaza_m
	plaza.position = Vector3(0.0, 0.05, 2.0)
	plaza.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plaza.material_override = _get_mat("plaza_dirt", Color(0.82, 0.74, 0.62), Color(0, 0, 0), 0.0, "res://assets/textures/dirt_color.jpg")
	han.add_child(plaza)

	# Taşlı kamp ateşi (odun + alev)
	var fire_base := Vector3(0.0, get_terrain_height(0.0, 9.5), 9.5)
	var stone_mat_f := _get_mat("slate_stone", Color(0.88, 0.88, 0.86), Color(0, 0, 0), 0.0, "res://assets/textures/rock_color.jpg")
	for si: int in range(6):
		var sa: float = (TAU / 6.0) * float(si)
		var sm := SphereMesh.new()
		sm.radius = 0.24; sm.height = 0.32; sm.radial_segments = 6; sm.rings = 3
		var st_m := MeshInstance3D.new()
		st_m.mesh = sm
		st_m.position = fire_base + Vector3(cos(sa) * 0.72, 0.12, sin(sa) * 0.72)
		st_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		st_m.material_override = stone_mat_f
		han.add_child(st_m)

	var flame_m := SphereMesh.new()
	flame_m.radius = 0.36; flame_m.height = 0.72; flame_m.radial_segments = 6; flame_m.rings = 4
	var flame := MeshInstance3D.new()
	flame.mesh = flame_m
	flame.position = fire_base + Vector3(0.0, 0.42, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.material_override = _get_mat("campfire_flame", Color(0.98, 0.56, 0.18), Color(0.95, 0.48, 0.12), 2.0)
	han.add_child(flame)

	# 2 Tuğ / sancak direği
	var wood_m := _get_mat("dark_oak", Color(0.82, 0.76, 0.70), Color(0, 0, 0), 0.0, "res://assets/textures/wood_color.jpg")
	var banner_m := _get_mat("banner_crimson", Color(0.48, 0.16, 0.14))
	for side: float in [-1.0, 1.0]:
		var pm := CylinderMesh.new()
		pm.top_radius = 0.07; pm.bottom_radius = 0.09; pm.height = 4.6; pm.radial_segments = 6
		var pole := MeshInstance3D.new()
		pole.mesh = pm
		pole.position = Vector3(side * 5.8, get_terrain_height(side * 5.8, 7.0) + 2.3, 7.0)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pole.material_override = wood_m
		han.add_child(pole)
		var fm := BoxMesh.new()
		fm.size = Vector3(0.9, 1.6, 0.05)
		var flag := MeshInstance3D.new()
		flag.mesh = fm
		flag.position = Vector3(0.48 * side, 1.2, 0.0)
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flag.material_override = banner_m
		pole.add_child(flag)

	_campfire_light = OmniLight3D.new()
	_campfire_light.position = Vector3(0, 1.4, 9.5)
	_campfire_light.light_color = Color(0.95, 0.58, 0.25)
	_campfire_light.light_energy = 1.65
	_campfire_light.omni_range = 14.0
	han.add_child(_campfire_light)
	_world_root.add_child(han)

	# 2. Bozkurt Obası (Kuzeybatı)
	var bozkurt := Node3D.new()
	bozkurt.name = "BozkurtObasi"
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i)
		bozkurt.add_child(_build_yurt(Vector3(-135 + cos(a) * 11, 0, -125 + sin(a) * 11), 0.8, "roof_iron", Color(0.26, 0.28, 0.31)))
	_world_root.add_child(bozkurt)

	# 3. Akça Kervan Obası (Güneydoğu)
	var akca := Node3D.new()
	akca.name = "AkcaKervanObasi"
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i)
		akca.add_child(_build_yurt(Vector3(128 + cos(a) * 12, 0, 122 + sin(a) * 12), 0.78, "roof_cream", Color(0.68, 0.62, 0.50)))
	_world_root.add_child(akca)

	# 4. Kızılkır Haydut Obası (Güneybatı)
	var kizilkir := Node3D.new()
	kizilkir.name = "KizilkirHaydutObasi"
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i)
		kizilkir.add_child(_build_yurt(Vector3(-145 + cos(a) * 12, 0, 138 + sin(a) * 12), 0.75, "roof_raider", Color(0.32, 0.16, 0.14)))
	_world_root.add_child(kizilkir)

	# 5. Ulukayın & Kam Obası (Kuzey)
	var ulu := Node3D.new()
	ulu.name = "UlukayinKam"
	var uc := Vector3(0, get_terrain_height(0, -165), -165)
	var tm := CylinderMesh.new()
	tm.top_radius = 0.9; tm.bottom_radius = 1.9; tm.height = 14.0; tm.radial_segments = 8
	var trunk := MeshInstance3D.new()
	trunk.mesh = tm
	trunk.position = uc + Vector3(0, 7.0, 0)
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trunk.material_override = _get_mat("dark_oak", Color(0.21, 0.15, 0.11))
	ulu.add_child(trunk)
	var stone_mat := _get_mat("slate_stone", Color(0.88, 0.88, 0.86), Color(0, 0, 0), 0.0, "res://assets/textures/rock_color.jpg")
	for i: int in range(8):
		var a: float = (TAU / 8.0) * float(i)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 3.2, 0.6)
		var b := MeshInstance3D.new()
		b.mesh = bm
		b.position = Vector3(cos(a) * 18, get_terrain_height(cos(a) * 18, -165 + sin(a) * 18) + 1.6, -165 + sin(a) * 18)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.material_override = stone_mat
		ulu.add_child(b)
	_world_root.add_child(ulu)

	# 6. Kızıl Kanyon & Tepegöz İni (Batı)
	var kanyon := Node3D.new()
	kanyon.name = "KizilKanyon"
	var base := Vector3(-188, get_terrain_height(-188, -12), -12)
	var red_mat := _get_mat("canyon_red", Color(0.92, 0.68, 0.58), Color(0, 0, 0), 0.0, "res://assets/textures/rock_color.jpg")
	for s: float in [-1.0, 1.0]:
		var pm := BoxMesh.new()
		pm.size = Vector3(5.0, 12.0, 6.0)
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.position = base + Vector3(0, 6.0, s * 6.5)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.material_override = red_mat
		kanyon.add_child(p)
	_world_root.add_child(kanyon)


func _build_south_river_and_crossings() -> void:
	var river := Node3D.new()
	river.name = "GokNehir"
	var wm := PlaneMesh.new()
	wm.size = Vector2(640.0, 56.0)
	var w := MeshInstance3D.new()
	w.mesh = wm
	w.position = Vector3(0.0, -1.6, 158.0)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.material_override = _make_water_shader_material()
	river.add_child(w)

	# Ana köprü (Akça Oba yolu)
	var bridge := StaticBody3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6.5, 0.5, 48.0)
	var b := MeshInstance3D.new()
	b.mesh = bm
	b.position = Vector3(12.0, 0.1, 158.0)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.material_override = _get_mat("dark_oak", Color(0.21, 0.15, 0.11))
	bridge.add_child(b)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(6.5, 0.6, 48.0)
	col.shape = bs
	col.position = Vector3(12.0, 0.1, 158.0)
	bridge.add_child(col)
	river.add_child(bridge)
	_world_root.add_child(river)


func _build_chunked_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var chunk_size: float = WORLD_SIZE / float(CHUNK_COUNT)

	var grass_mesh := PrismMesh.new()
	grass_mesh.size = Vector3(0.32, 0.62, 0.22)
	var grass_mat := _get_mat("grass_olive", Color(0.31, 0.35, 0.20))

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.38
	trunk_mesh.height = 3.6
	trunk_mesh.radial_segments = 5
	trunk_mesh.rings = 1
	var trunk_mat := _get_mat("dark_oak", Color(0.82, 0.76, 0.70), Color(0, 0, 0), 0.0, "res://assets/textures/wood_color.jpg")

	var foliage_mesh := CylinderMesh.new()
	foliage_mesh.top_radius = 0.12
	foliage_mesh.bottom_radius = 2.1
	foliage_mesh.height = 2.6
	foliage_mesh.radial_segments = 6
	foliage_mesh.rings = 1
	var tree_mat := _get_mat("pine_dark", Color(0.20, 0.27, 0.15))

	for cz: int in range(CHUNK_COUNT):
		for cx: int in range(CHUNK_COUNT):
			var min_x: float = -HALF_WORLD + float(cx) * chunk_size
			var min_z: float = -HALF_WORLD + float(cz) * chunk_size

			var g_mm := MultiMesh.new()
			g_mm.transform_format = MultiMesh.TRANSFORM_3D
			g_mm.mesh = grass_mesh
			g_mm.instance_count = 16
			for i: int in range(16):
				var gx: float = rng.randf_range(min_x, min_x + chunk_size)
				var gz: float = rng.randf_range(min_z, min_z + chunk_size)
				var gy: float = get_terrain_height(gx, gz)
				g_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(gx, gy + 0.28, gz)))
			var g_inst := MultiMeshInstance3D.new()
			g_inst.multimesh = g_mm
			g_inst.material_override = grass_mat
			g_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_inst.visibility_range_end = 65.0
			_world_root.add_child(g_inst)
			_grass_chunks.append(g_inst)

			if min_x > 40.0 or min_z < -100.0:
				var tr_mm := MultiMesh.new()
				tr_mm.transform_format = MultiMesh.TRANSFORM_3D
				tr_mm.mesh = trunk_mesh
				tr_mm.instance_count = 6
				var fl_mm := MultiMesh.new()
				fl_mm.transform_format = MultiMesh.TRANSFORM_3D
				fl_mm.mesh = foliage_mesh
				fl_mm.instance_count = 18
				for i: int in range(6):
					var tx: float = rng.randf_range(min_x, min_x + chunk_size)
					var tz: float = rng.randf_range(min_z, min_z + chunk_size)
					var ty: float = get_terrain_height(tx, tz)
					tr_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(tx, ty + 1.9, tz)))
					fl_mm.set_instance_transform(i * 3, Transform3D(Basis.IDENTITY.scaled(Vector3(1.15, 0.9, 1.1)), Vector3(tx, ty + 4.1, tz)))
					fl_mm.set_instance_transform(i * 3 + 1, Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 0.85, 0.85)), Vector3(tx + 0.45, ty + 5.3, tz - 0.3)))
					fl_mm.set_instance_transform(i * 3 + 2, Transform3D(Basis.IDENTITY.scaled(Vector3(0.62, 0.78, 0.62)), Vector3(tx - 0.3, ty + 6.4, tz + 0.25)))
				var tr_inst := MultiMeshInstance3D.new()
				tr_inst.multimesh = tr_mm
				tr_inst.material_override = trunk_mat
				tr_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				tr_inst.visibility_range_end = 200.0
				_world_root.add_child(tr_inst)
				_tree_chunks.append(tr_inst)

				var t_inst := MultiMeshInstance3D.new()
				t_inst.multimesh = fl_mm
				t_inst.material_override = tree_mat
				t_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				t_inst.visibility_range_end = 200.0
				_world_root.add_child(t_inst)
				_tree_chunks.append(t_inst)


func _build_waypoint_beacon() -> void:
	var bm := CylinderMesh.new()
	bm.top_radius = 0.25
	bm.bottom_radius = 0.65
	bm.height = 42.0
	bm.radial_segments = 6
	_waypoint_beacon = MeshInstance3D.new()
	_waypoint_beacon.name = "WaypointBeacon"
	_waypoint_beacon.mesh = bm
	_waypoint_beacon.visible = false
	_waypoint_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_waypoint_beacon.material_override = _get_mat("beacon_gold", Color(0.85, 0.72, 0.36), Color(0.85, 0.68, 0.28), 1.6)
	_world_root.add_child(_waypoint_beacon)


func set_waypoint(world_pos: Vector3) -> void:
	if _waypoint_beacon == null:
		return
	var y: float = get_terrain_height(world_pos.x, world_pos.z)
	_waypoint_beacon.position = Vector3(world_pos.x, y + 21.0, world_pos.z)
	_waypoint_beacon.visible = true


func clear_waypoint() -> void:
	if _waypoint_beacon != null:
		_waypoint_beacon.visible = false


func apply_graphics_preset(preset_index: int) -> void:
	_current_preset = clampi(preset_index, 0, 2)
	var grass_dist: float = 35.0
	var tree_dist: float = 130.0
	var shadows: bool = false
	if _current_preset == 1:
		grass_dist = 45.0
		tree_dist = 190.0
	elif _current_preset == 2:
		grass_dist = 65.0
		tree_dist = 240.0
		shadows = true

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_scale = 0.65 if _current_preset == 0 else (0.78 if _current_preset == 1 else 0.95)

	for g: MultiMeshInstance3D in _grass_chunks:
		if is_instance_valid(g):
			g.visibility_range_end = grass_dist
	for t: MultiMeshInstance3D in _tree_chunks:
		if is_instance_valid(t):
			t.visibility_range_end = tree_dist
	if _sun != null:
		_sun.shadow_enabled = shadows


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(22, 16, 30)
	cam.fov = 58.0
	cam.far = 420.0
	cam.look_at(Vector3(0, 2, 0), Vector3.UP)
	cam.current = true
	_world_root.add_child(cam)
