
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
var _flame_layers: Array[MeshInstance3D] = []
var _flame_base_y: float = 0.0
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
	add_child.call_deferred(load("res://scripts/world/dunya.gd").new())
	add_child.call_deferred(load("res://scripts/world/devlet.gd").new())
	add_child.call_deferred(load("res://scripts/world/sefer.gd").new())
	add_child.call_deferred(load("res://scripts/world/kale.gd").new())
	add_to_group("world_bootstrap")
	_current_preset = initial_graphics_preset
	if auto_build_on_ready:
		build_world()


func _process(delta: float) -> void:
	_fire_flicker_time += delta * 6.8
	if is_instance_valid(_campfire_light):
		_campfire_light.light_energy = 1.9 + sin(_fire_flicker_time) * 0.2 + sin(_fire_flicker_time * 2.3) * 0.1
	for li: int in range(_flame_layers.size()):
		var layer: MeshInstance3D = _flame_layers[li]
		if not is_instance_valid(layer):
			continue
		var pulse: float = sin(_fire_flicker_time * (1.3 + float(li) * 0.45) + float(li) * 2.1) * 0.11
		var cone: CylinderMesh = layer.mesh as CylinderMesh
		layer.scale = Vector3(1.0 - pulse * 0.5, 1.0 + pulse, 1.0 - pulse * 0.5)
		layer.position.y = _flame_base_y + cone.height * (1.0 + pulse) * 0.5
		layer.rotation.y += delta * (0.8 + float(li) * 0.5)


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
	_flame_layers.clear()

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
		mat.roughness = 0.86
		mat.metallic = 0.04
		mat.metallic_specular = 0.45
		var n_path: String = tex_path.replace("_color.", "_normal.").get_basename() + ".png"
		if ResourceLoader.exists(n_path):
			var ntex: Resource = load(n_path)
			if ntex is Texture2D:
				mat.normal_enabled = true
				mat.normal_texture = ntex as Texture2D
				mat.normal_scale = 1.2
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_material_cache[key] = mat
	return mat


func _make_flame_material(color: Color, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority = priority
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

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += vnoise(p) * 0.5;
	v += vnoise(p * 2.13) * 0.28;
	v += vnoise(p * 4.27) * 0.22;
	return v;
}

float terrain_height_sample(vec2 p) {
	return vnoise(p * 0.32);
}

vec2 pom_uv(vec2 base_uv, vec2 wp_xz, vec3 view_dir_ts, float scale) {
	const float num_layers = 2.0;
	float layer_depth = 1.0 / num_layers;
	float cur_depth = 0.0;
	vec2 P = view_dir_ts.xy / max(view_dir_ts.z, 0.25) * scale;
	vec2 delta_uv = P / num_layers;
	vec2 cur_uv = base_uv;
	vec2 cur_wp = wp_xz;
	float cur_h = 1.0 - terrain_height_sample(cur_wp);
	for (int i = 0; i < 2; i++) {
		if (cur_depth >= cur_h) break;
		cur_uv -= delta_uv;
		cur_wp -= delta_uv * 16.0;
		cur_h = 1.0 - terrain_height_sample(cur_wp);
		cur_depth += layer_depth;
	}
	return cur_uv;
}

void vertex() {
	vec3 _wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float disp = (sin(_wp.x * 0.12) * cos(_wp.z * 0.11) + sin((_wp.x + _wp.z) * 0.06) * 0.6) * 0.18;
	VERTEX.y += (sin(_wp.x * 0.35 + _wp.z * 0.25) * 0.06 + disp * 0.35);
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
	float macro_n = fbm(world_pos.xz * 0.045);
	float micro_n = vnoise(world_pos.xz * 0.55);
	col *= mix(0.84, 1.16, macro_n);
	col = mix(col, d * 0.92, smoothstep(0.58, 0.85, macro_n) * (1.0 - slope) * 0.42);
	col += (micro_n - 0.5) * 0.06;
	float low_mask = 1.0 - smoothstep(-2.0, 1.4, world_pos.y);
	col = mix(col, d, low_mask * 0.35);
	float cam_dist = length(CAMERA_POSITION_WORLD - world_pos);
	float pom_fade = 1.0 - smoothstep(6.0, 18.0, cam_dist);
	if (false && pom_fade > 0.01) {
		vec3 v_world = normalize(CAMERA_POSITION_WORLD - world_pos);
		vec3 v_ts = normalize(vec3(v_world.x, v_world.z, max(abs(v_world.y), 0.18)));
		vec2 p_uv = pom_uv(uv, world_pos.xz, v_ts, 0.028 * pom_fade);
		vec3 p_grass = texture(grass_tex, p_uv).rgb;
		vec3 p_rock = texture(rock_tex, p_uv * 0.65).rgb;
		col = mix(col, mix(p_grass, p_rock, smoothstep(0.20, 0.52, slope)), pom_fade * 0.65);
	}
	float h_c = dot(col, vec3(0.299, 0.587, 0.114));
	float h_x = dot(mix(texture(grass_tex, uv + vec2(0.015, 0.0)).rgb, texture(rock_tex, (uv + vec2(0.015, 0.0)) * 0.65).rgb, smoothstep(0.20, 0.52, slope)), vec3(0.299, 0.587, 0.114));
	float h_y = dot(mix(texture(grass_tex, uv + vec2(0.0, 0.015)).rgb, texture(rock_tex, (uv + vec2(0.0, 0.015)) * 0.65).rgb, smoothstep(0.20, 0.52, slope)), vec3(0.299, 0.587, 0.114));
	NORMAL_MAP = normalize(vec3((h_c - h_x) * 3.5, (h_c - h_y) * 3.5, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.15;
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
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
	# Gün batımına yakın sıcak bozkır göğü
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.27, 0.44)
	sky_mat.sky_horizon_color = Color(0.84, 0.54, 0.34)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.11)
	sky_mat.ground_horizon_color = Color(0.72, 0.47, 0.31)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.58, 0.48, 0.48)
	_env.ambient_light_energy = 0.54
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.05
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.70, 0.50, 0.37)
	_env.fog_light_energy = 0.56
	_env.fog_density = 0.0015
	_env.fog_sky_affect = 0.15
	_env.fog_sun_scatter = 0.18

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = _env
	_world_root.add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "Gunes"
	_sun.light_color = Color(1.0, 0.68, 0.40)
	_sun.light_energy = 1.45
	_sun.shadow_enabled = false
	_sun.rotation_degrees = Vector3(-17.0, 42.0, 0.0)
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

	for qz: int in range(GRID_RES):
		for qx: int in range(GRID_RES):
			var i0: int = qz * (GRID_RES + 1) + qx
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

	var wall_mat := _get_mat("felt_wall_clean", Color(0.88, 0.82, 0.70))
	var _wm := wall_mat as StandardMaterial3D
	if _wm != null:
		_wm.uv1_scale = Vector3(5.0, 1.2, 1.0)
		_wm.roughness = 0.94
	var wood_mat := _get_mat("dark_oak_clean", Color(0.36, 0.24, 0.15))
	var _wood_m := wood_mat as StandardMaterial3D
	if _wood_m != null:
		_wood_m.uv1_scale = Vector3(2.5, 1.2, 1.0)
	var trim_red_mat := _get_mat("yurt_trim_red", Color(0.68, 0.14, 0.12))
	var trim_gold_mat := _get_mat("yurt_trim_gold", Color(0.84, 0.66, 0.24))
	var _gm := trim_gold_mat as StandardMaterial3D
	if _gm != null:
		_gm.metallic = 0.65
		_gm.roughness = 0.36
	var roof_mat := _get_mat(roof_color_key + "_clean", roof_col)
	var _rm := roof_mat as StandardMaterial3D
	if _rm != null:
		_rm.uv1_scale = Vector3(4.0, 2.0, 1.0)
		_rm.roughness = 0.92

	# Ana keçe duvar
	var wall_m := CylinderMesh.new()
	wall_m.top_radius = 3.6
	wall_m.bottom_radius = 3.9
	wall_m.height = 2.3
	wall_m.radial_segments = 20
	var wall := MeshInstance3D.new()
	wall.mesh = wall_m
	wall.position = Vector3(0.0, 1.15, 0.0)
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.material_override = wall_mat
	root.add_child(wall)

	# Tas temel kaidesi (egimli zeminde havada kalmayi onler)
	var plinth_m := CylinderMesh.new()
	plinth_m.top_radius = 4.02
	plinth_m.bottom_radius = 4.48
	plinth_m.height = 0.86
	plinth_m.radial_segments = 20
	var plinth := MeshInstance3D.new()
	plinth.mesh = plinth_m
	plinth.position = Vector3(0.0, -0.32, 0.0)
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plinth_mat := _get_mat("yurt_plinth_clean", Color(0.49, 0.44, 0.36))
	var _pm := plinth_mat as StandardMaterial3D
	if _pm != null:
		_pm.uv1_scale = Vector3(6.0, 1.0, 1.0)
		_pm.roughness = 0.95
	plinth.material_override = plinth_mat
	root.add_child(plinth)

	# Kızıl-altın işlemeli orta kuşak
	var red_band_m := CylinderMesh.new()
	red_band_m.top_radius = 3.74
	red_band_m.bottom_radius = 3.78
	red_band_m.height = 0.42
	red_band_m.radial_segments = 20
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
		gold_m.radial_segments = 20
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
	top_band_m.radial_segments = 20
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
	roof_m.radial_segments = 20
	var roof := MeshInstance3D.new()
	roof.mesh = roof_m
	roof.position = Vector3(0.0, 3.25, 0.0)
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof.material_override = roof_mat
	root.add_child(roof)

	# Cati etegi sacak kemeri
	var eave_m := CylinderMesh.new()
	eave_m.top_radius = 4.21
	eave_m.bottom_radius = 4.24
	eave_m.height = 0.14
	eave_m.radial_segments = 20
	var eave := MeshInstance3D.new()
	eave.mesh = eave_m
	eave.position = Vector3(0.0, 2.30, 0.0)
	eave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eave.material_override = trim_red_mat if _is_main else wood_mat
	root.add_child(eave)
	if _is_main:
		var eave_gold_m := CylinderMesh.new()
		eave_gold_m.top_radius = 4.26
		eave_gold_m.bottom_radius = 4.26
		eave_gold_m.height = 0.05
		eave_gold_m.radial_segments = 20
		var eave_gold := MeshInstance3D.new()
		eave_gold.mesh = eave_gold_m
		eave_gold.position = Vector3(0.0, 2.24, 0.0)
		eave_gold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eave_gold.material_override = trim_gold_mat
		root.add_child(eave_gold)

	# Tepe tündük halkası (ahşap taç)
	var tunduk_m := CylinderMesh.new()
	tunduk_m.top_radius = 0.96
	tunduk_m.bottom_radius = 1.02
	tunduk_m.height = 0.28
	tunduk_m.radial_segments = 20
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
	tunduk_in_m.radial_segments = 16
	var tunduk_in := MeshInstance3D.new()
	tunduk_in.mesh = tunduk_in_m
	tunduk_in.position = Vector3(0.0, 4.24, 0.0)
	tunduk_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tunduk_in.material_override = _get_mat("yurt_smoke_hole", Color(0.11, 0.08, 0.06))
	root.add_child(tunduk_in)

	# Tunduk ust cemberi ve capraz sangirak citalari
	var tunduk_rim_m := CylinderMesh.new()
	tunduk_rim_m.top_radius = 1.04
	tunduk_rim_m.bottom_radius = 1.06
	tunduk_rim_m.height = 0.08
	tunduk_rim_m.radial_segments = 20
	var tunduk_rim := MeshInstance3D.new()
	tunduk_rim.mesh = tunduk_rim_m
	tunduk_rim.position = Vector3(0.0, 4.40, 0.0)
	tunduk_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tunduk_rim.material_override = trim_gold_mat if _is_main else wood_mat
	root.add_child(tunduk_rim)
	for bar_off: float in [-0.30, 0.0, 0.30]:
		var bar_len: float = 1.80 if is_zero_approx(bar_off) else 1.54
		var bar_x_m := BoxMesh.new()
		bar_x_m.size = Vector3(bar_len, 0.08, 0.07)
		var bar_x := MeshInstance3D.new()
		bar_x.mesh = bar_x_m
		bar_x.position = Vector3(0.0, 4.41, bar_off)
		bar_x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar_x.material_override = trim_gold_mat if _is_main else wood_mat
		root.add_child(bar_x)
		var bar_z_m := BoxMesh.new()
		bar_z_m.size = Vector3(0.07, 0.08, bar_len)
		var bar_z := MeshInstance3D.new()
		bar_z.mesh = bar_z_m
		bar_z.position = Vector3(bar_off, 4.43, 0.0)
		bar_z.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar_z.material_override = trim_gold_mat if _is_main else wood_mat
		root.add_child(bar_z)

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

			if rib_i != 0:
				var post_m := BoxMesh.new()
				post_m.size = Vector3(0.18, 2.32, 0.18)
				var post := MeshInstance3D.new()
				post.mesh = post_m
				post.position = Vector3(sin(ang) * 3.82, 1.16, cos(ang) * 3.82)
				post.rotation.y = ang
				post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				post.material_override = wood_mat
				root.add_child(post)
	else:
		for rib_s_i: int in range(6):
			var s_ang: float = (TAU / 6.0) * float(rib_s_i)
			var s_rib_m := BoxMesh.new()
			s_rib_m.size = Vector3(0.08, 0.08, 3.82)
			var s_rib := MeshInstance3D.new()
			s_rib.mesh = s_rib_m
			s_rib.position = Vector3(sin(s_ang) * 2.48, 3.25, cos(s_ang) * 2.48)
			s_rib.rotation = Vector3(0.54, s_ang, 0.0)
			s_rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s_rib.material_override = wood_mat
			root.add_child(s_rib)
			if rib_s_i != 0:
				var s_post_m := BoxMesh.new()
				s_post_m.size = Vector3(0.14, 2.30, 0.14)
				var s_post := MeshInstance3D.new()
				s_post.mesh = s_post_m
				s_post.position = Vector3(sin(s_ang) * 3.80, 1.15, cos(s_ang) * 3.80)
				s_post.rotation.y = s_ang
				s_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				s_post.material_override = wood_mat
				root.add_child(s_post)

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

	# Kapi esigi (tas kaide uzerinde ahsap basamak)
	var step_m := BoxMesh.new()
	step_m.size = Vector3(1.76, 0.20, 0.56)
	var step := MeshInstance3D.new()
	step.mesh = step_m
	step.position = Vector3(0.0, 0.06, 4.06)
	step.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	step.material_override = wood_mat
	root.add_child(step)

	# Cift kanat kapi yarigi ve yatay kusaklar
	var seam_m := BoxMesh.new()
	seam_m.size = Vector3(0.05, 1.62, 0.04)
	var seam := MeshInstance3D.new()
	seam.mesh = seam_m
	seam.position = Vector3(0.0, 0.97, 3.98)
	seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seam.material_override = _get_mat("yurt_door_seam", Color(0.18, 0.12, 0.08))
	root.add_child(seam)

	var brace_mat: Material = trim_red_mat if _is_main else _get_mat("yurt_door_brace", Color(0.32, 0.22, 0.14))
	for brace_y: float in [0.46, 1.38]:
		var brace_m := BoxMesh.new()
		brace_m.size = Vector3(1.16, 0.09, 0.035)
		var brace := MeshInstance3D.new()
		brace.mesh = brace_m
		brace.position = Vector3(0.0, brace_y, 3.978)
		brace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		brace.material_override = brace_mat
		root.add_child(brace)

	# Rulo kece baglama kayislari
	for strap_x: float in [-0.46, 0.46]:
		var strap_m := CylinderMesh.new()
		strap_m.top_radius = 0.172
		strap_m.bottom_radius = 0.172
		strap_m.height = 0.07
		strap_m.radial_segments = 12
		var strap := MeshInstance3D.new()
		strap.mesh = strap_m
		strap.position = Vector3(strap_x, 2.16, 3.92)
		strap.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strap.material_override = trim_red_mat if _is_main else wood_mat
		root.add_child(strap)

	# Ana Han Otagi kapi ustu altin sus seridi ve tamga kabartmasi
	if _is_main:
		var crest_m := BoxMesh.new()
		crest_m.size = Vector3(1.54, 0.07, 0.04)
		var crest := MeshInstance3D.new()
		crest.mesh = crest_m
		crest.position = Vector3(0.0, 1.98, 4.115)
		crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crest.material_override = trim_gold_mat
		root.add_child(crest)

		var crest_gem_m := SphereMesh.new()
		crest_gem_m.radius = 0.08
		crest_gem_m.height = 0.16
		var crest_gem := MeshInstance3D.new()
		crest_gem.mesh = crest_gem_m
		crest_gem.position = Vector3(0.0, 1.98, 4.135)
		crest_gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crest_gem.material_override = trim_gold_mat
		root.add_child(crest_gem)

	return root


func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, local_pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = local_pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_multimesh(parent: Node3D, mesh: Mesh, mat: Material, xforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k: int in range(xforms.size()):
		mm.set_instance_transform(k, xforms[k])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_end = 140.0
	parent.add_child(inst)
	return inst


func _make_cylinder(top_r: float, bottom_r: float, tall: float, segments: int) -> CylinderMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bottom_r
	cyl.height = tall
	cyl.radial_segments = segments
	cyl.rings = 1
	return cyl


func _camp_ground_y(x: float, z: float) -> float:
	var ground: float = get_terrain_height(x, z)
	if Vector2(x, z).distance_to(Vector2(0.0, 2.0)) < 20.0:
		ground = maxf(ground, 0.09) # Meydan yamasının üstü
	return ground


func _build_all_obas_and_landmarks() -> void:
	_build_han_otagi()
	_build_yurt_camp("BozkurtObasi", Vector2(-135.0, -125.0), 11.0, 0.8, "roof_iron", Color(0.26, 0.28, 0.31))
	_build_yurt_camp("AkcaKervanObasi", Vector2(128.0, 122.0), 12.0, 0.78, "roof_cream", Color(0.68, 0.62, 0.50))
	_build_yurt_camp("KizilkirHaydutObasi", Vector2(-145.0, 138.0), 12.0, 0.75, "roof_raider", Color(0.32, 0.16, 0.14))
	_build_yurt_camp("GokturkUcBeyligi", Vector2(142.0, -118.0), 13.0, 0.82, "roof_gokturk", Color(0.18, 0.34, 0.48))
	_build_yurt_camp("DemirBozkirKralligi", Vector2(-42.0, -172.0), 14.0, 0.85, "roof_steel", Color(0.28, 0.30, 0.34))
	_build_yurt_camp("AlperenYaylaObasi", Vector2(168.0, 18.0), 11.5, 0.78, "roof_emerald", Color(0.20, 0.36, 0.22))
	_build_yurt_camp("TunaKervanBeyligi", Vector2(-168.0, -12.0), 12.0, 0.79, "roof_amber", Color(0.58, 0.42, 0.18))
	_build_ulukayin()
	_build_kanyon()


func _build_yurt_camp(camp_name: String, center: Vector2, radius: float, yurt_scale: float, roof_key: String, roof_col: Color) -> void:
	var camp := Node3D.new()
	camp.name = camp_name
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i)
		camp.add_child(_build_yurt(Vector3(center.x + cos(a) * radius, 0, center.y + sin(a) * radius), yurt_scale, roof_key, roof_col))
	_world_root.add_child(camp)


func _place_survival_prop(parent: Node3D, glb_name: String, xz: Vector2, target_h: float, rot_y_deg: float = 0.0) -> void:
	var prop: Node3D = _try_load_optional_glb("res://assets/models/survival_kit/" + glb_name)
	if prop == null:
		return
	_normalize_glb_to_height(prop, target_h)
	_disable_shadows_recursive(prop)
	prop.position.x = xz.x
	prop.position.z = xz.y
	prop.position.y += _camp_ground_y(xz.x, xz.y)
	prop.rotation_degrees.y = rot_y_deg
	parent.add_child(prop)


func _populate_han_survival_props(han: Node3D) -> void:
	# Kamp atesi cukuru (alev ve kivilcimlarin altinda)
	_place_survival_prop(han, "campfire-pit.glb", Vector2(0.0, 9.5), 0.65, 15.0)
	# Demirci kosesi (sag taraf)
	_place_survival_prop(han, "workbench-anvil.glb", Vector2(9.2, 4.0), 1.05, -120.0)
	_place_survival_prop(han, "workbench-grind.glb", Vector2(10.4, 5.2), 1.15, -135.0)
	_place_survival_prop(han, "barrel.glb", Vector2(8.6, 5.8), 0.95, 25.0)
	# Erzak kosesi (sol taraf)
	_place_survival_prop(han, "chest.glb", Vector2(-8.6, 3.8), 0.85, 45.0)
	_place_survival_prop(han, "barrel.glb", Vector2(-9.5, 4.8), 0.95, -15.0)
	_place_survival_prop(han, "barrel-open.glb", Vector2(-8.9, 5.7), 0.92, 60.0)
	_place_survival_prop(han, "box-large.glb", Vector2(-9.8, 3.0), 1.0, 12.0)
	# Odun ve kutukler
	_place_survival_prop(han, "resource-wood.glb", Vector2(5.4, 11.4), 0.55, 35.0)
	_place_survival_prop(han, "tree-log.glb", Vector2(-4.2, 11.6), 0.62, 68.0)
	# Kamp girisi tahkimat citleri
	_place_survival_prop(han, "fence-fortified.glb", Vector2(-11.5, 14.5), 2.1, 22.0)
	_place_survival_prop(han, "fence-fortified.glb", Vector2(11.5, 14.5), 2.1, -22.0)
	# Cevre kayalari
	_place_survival_prop(han, "rock-a.glb", Vector2(-15.5, 9.0), 1.6, 40.0)
	_place_survival_prop(han, "rock-b.glb", Vector2(16.0, 8.5), 1.4, -30.0)
	_place_survival_prop(han, "rock-c.glb", Vector2(14.5, -12.5), 1.8, 85.0)
	# Kamp cevresine kaliteli hazir agaclar
	_place_survival_prop(han, "tree-tall.glb", Vector2(-21.0, -8.0), 7.5, 10.0)
	_place_survival_prop(han, "tree.glb", Vector2(22.0, -6.5), 6.2, 110.0)
	_place_survival_prop(han, "tree-autumn.glb", Vector2(-19.5, 15.0), 6.0, 210.0)
	_place_survival_prop(han, "tree-tall.glb", Vector2(20.5, 16.0), 7.0, 300.0)


func _build_camp_foliage_ring(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var g_mesh := PrismMesh.new()
	g_mesh.size = Vector3(0.55, 1.05, 0.25)
	var g_mat: Material = _make_foliage_shader_material()
	var g_xforms: Array[Transform3D] = []
	for i: int in range(24):
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(20.5, 72.0)
		var gx: float = cos(ang) * rad
		var gz: float = sin(ang) * rad
		if get_road_distance(gx, gz) < 4.8:
			continue
		var gy: float = get_terrain_height(gx, gz)
		var sc: float = rng.randf_range(0.8, 1.5)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.75, 1.25), sc))
		g_xforms.append(Transform3D(b, Vector3(gx, gy + 0.38 * sc, gz)))
	if not g_xforms.is_empty():
		var inst: MultiMeshInstance3D = _add_multimesh(parent, g_mesh, g_mat, g_xforms)
		inst.visibility_range_end = 62.0
		_grass_chunks.append(inst)

	var s_mesh := SphereMesh.new()
	s_mesh.radius = 0.65
	s_mesh.height = 0.78
	s_mesh.radial_segments = 6
	s_mesh.rings = 3
	var s_mat := _get_mat("steppe_shrub", Color(0.24, 0.31, 0.16))
	var s_xforms: Array[Transform3D] = []
	for j: int in range(42):
		var ang2: float = rng.randf_range(0.0, TAU)
		var rad2: float = rng.randf_range(22.0, 68.0)
		var sx: float = cos(ang2) * rad2
		var sz: float = sin(ang2) * rad2
		if get_road_distance(sx, sz) < 5.5:
			continue
		var sy: float = get_terrain_height(sx, sz)
		var ssc: float = rng.randf_range(0.7, 1.4)
		var sb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ssc * 1.2, ssc * 0.8, ssc))
		s_xforms.append(Transform3D(sb, Vector3(sx, sy + 0.25 * ssc, sz)))
	if not s_xforms.is_empty():
		var sinst: MultiMeshInstance3D = _add_multimesh(parent, s_mesh, s_mat, s_xforms)
		sinst.visibility_range_end = 95.0
		_grass_chunks.append(sinst)

	# Instanced uzun bozkir basaklari (tek draw call)
	var tuft_mesh := PrismMesh.new()
	tuft_mesh.size = Vector3(0.32, 0.58, 0.16)
	var tuft_mm := MultiMesh.new()
	tuft_mm.transform_format = MultiMesh.TRANSFORM_3D
	tuft_mm.use_colors = true
	tuft_mm.mesh = tuft_mesh
	var tuft_xforms: Array[Transform3D] = []
	var tuft_colors: Array[Color] = []
	for k: int in range(24):
		var tang: float = rng.randf_range(0.0, TAU)
		var trad: float = rng.randf_range(19.5, 78.0)
		var tx: float = cos(tang) * trad
		var tz: float = sin(tang) * trad
		if get_road_distance(tx, tz) < 4.5 or is_river_zone(tx, tz):
			continue
		var ty: float = get_terrain_height(tx, tz)
		var tsc: float = rng.randf_range(0.75, 1.45)
		var tb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(tsc, tsc * rng.randf_range(0.85, 1.35), tsc))
		tuft_xforms.append(Transform3D(tb, Vector3(tx, ty + 0.52 * tsc, tz)))
		tuft_colors.append(Color(rng.randf_range(0.82, 1.18), rng.randf_range(0.80, 1.12), rng.randf_range(0.72, 1.05)))
	tuft_mm.instance_count = tuft_xforms.size()
	for ti: int in range(tuft_xforms.size()):
		tuft_mm.set_instance_transform(ti, tuft_xforms[ti])
		tuft_mm.set_instance_color(ti, tuft_colors[ti])
	var tuft_inst := MultiMeshInstance3D.new()
	tuft_inst.multimesh = tuft_mm
	tuft_inst.material_override = g_mat
	tuft_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tuft_inst.visibility_range_end = 56.0
	parent.add_child(tuft_inst)
	_grass_chunks.append(tuft_inst)


func _add_fractal_branch(st_wood: SurfaceTool, st_leaf: SurfaceTool, start: Vector3, dir: Vector3, length: float, radius: float, depth: int, rng: RandomNumberGenerator) -> void:
	var end_pt: Vector3 = start + dir * length
	var up_ref: Vector3 = Vector3.UP if abs(dir.y) < 0.92 else Vector3.RIGHT
	var side_a: Vector3 = dir.cross(up_ref).normalized() * radius
	var side_b: Vector3 = dir.cross(side_a).normalized() * radius
	var tip_scale: float = 0.62
	var p0: Vector3 = start + side_a
	var p1: Vector3 = start - side_a
	var p2: Vector3 = start + side_b
	var q0: Vector3 = end_pt + side_a * tip_scale
	var q1: Vector3 = end_pt - side_a * tip_scale
	var q2: Vector3 = end_pt + side_b * tip_scale
	# Ucgen govde prizmasi (dusuk poligon)
	for tri in [[p0, p1, q0], [p1, q1, q0], [p1, p2, q1], [p2, q2, q1], [p2, p0, q2], [p0, q0, q2]]:
		st_wood.add_vertex(tri[0])
		st_wood.add_vertex(tri[1])
		st_wood.add_vertex(tri[2])
	if depth <= 0:
		# Uc dallara hafif yaprak tutami
		var s: float = length * 0.95
		var l0: Vector3 = end_pt + Vector3(0.0, s * 0.7, 0.0)
		var l1: Vector3 = end_pt + Vector3(s * 0.65, -s * 0.15, s * 0.3)
		var l2: Vector3 = end_pt + Vector3(-s * 0.65, -s * 0.15, s * 0.3)
		var l3: Vector3 = end_pt + Vector3(0.0, -s * 0.1, -s * 0.7)
		for ltri in [[l0, l1, l2], [l0, l2, l3], [l0, l3, l1]]:
			st_leaf.add_vertex(ltri[0])
			st_leaf.add_vertex(ltri[1])
			st_leaf.add_vertex(ltri[2])
		return
	var branches: int = 2
	for b in range(branches):
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt: float = rng.randf_range(0.42, 0.68)
		var rot_axis: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw)).normalized()
		var new_dir: Vector3 = dir.rotated(rot_axis, tilt).normalized()
		new_dir = (new_dir + Vector3(0.0, 0.25, 0.0)).normalized()
		_add_fractal_branch(st_wood, st_leaf, end_pt, new_dir, length * 0.72, radius * 0.64, depth - 1, rng)


func _build_fractal_trees(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leaf := SurfaceTool.new()
	st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_fractal_branch(st_wood, st_leaf, Vector3.ZERO, Vector3.UP, 2.2, 0.28, 3, rng)
	st_wood.generate_normals()
	st_leaf.generate_normals()
	var wood_mesh: ArrayMesh = st_wood.commit()
	var leaf_mesh: ArrayMesh = st_leaf.commit()
	var wood_mat := _get_mat("fractal_bark_clean", Color(0.36, 0.24, 0.15))
	var leaf_mat := _get_mat("fractal_leaf_clean", Color(0.32, 0.46, 0.22))
	var xforms: Array[Transform3D] = []
	for i in range(18):
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(38.0, 98.0)
		var tx: float = cos(ang) * rad
		var tz: float = sin(ang) * rad
		if get_road_distance(tx, tz) < 6.0 or is_river_zone(tx, tz):
			continue
		var ty: float = get_terrain_height(tx, tz)
		var sc: float = rng.randf_range(0.85, 1.35)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc)
		xforms.append(Transform3D(b, Vector3(tx, ty - 0.15, tz)))
	if not xforms.is_empty():
		var w_inst: MultiMeshInstance3D = _add_multimesh(parent, wood_mesh, wood_mat, xforms)
		w_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w_inst.visibility_range_end = 145.0
		var l_inst: MultiMeshInstance3D = _add_multimesh(parent, leaf_mesh, leaf_mat, xforms)
		l_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_inst.visibility_range_end = 145.0


func _make_emissive_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.35
	return m


func _build_procedural_rocks(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_verts: Array[Vector3] = [
		Vector3(0, 1.15, 0),
		Vector3(1.0, 0.15, 0.3), Vector3(0.25, 0.1, 1.05),
		Vector3(-0.95, 0.2, 0.35), Vector3(-0.3, 0.08, -1.0), Vector3(0.8, 0.18, -0.7),
		Vector3(0, -0.65, 0)
	]
	var ring: Array[int] = [1, 2, 3, 4, 5]
	for i: int in range(ring.size()):
		var a: Vector3 = base_verts[ring[i]]
		var b: Vector3 = base_verts[ring[(i + 1) % ring.size()]]
		st.add_vertex(base_verts[0]); st.add_vertex(a); st.add_vertex(b)
		st.add_vertex(base_verts[6]); st.add_vertex(b); st.add_vertex(a)
	st.generate_normals()
	var rock_mesh: ArrayMesh = st.commit()
	var rock_mat := _get_mat("proc_rock_clean", Color(0.48, 0.43, 0.36))
	var xforms: Array[Transform3D] = []
	for j: int in range(28):
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(18.0, 76.0)
		var rx: float = cos(ang) * rad
		var rz: float = sin(ang) * rad
		if get_road_distance(rx, rz) < 5.2:
			continue
		var ry: float = get_terrain_height(rx, rz)
		var sc: float = rng.randf_range(0.7, 2.1)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc * 1.25, sc * 0.72, sc))
		xforms.append(Transform3D(b, Vector3(rx, ry + 0.12 * sc, rz)))
	if not xforms.is_empty():
		var r_inst: MultiMeshInstance3D = _add_multimesh(parent, rock_mesh, rock_mat, xforms)
		r_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r_inst.visibility_range_end = 110.0


func _build_volumetric_rays(parent: Node3D) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.65
	cone.bottom_radius = 4.2
	cone.height = 18.0
	cone.radial_segments = 10
	var ray_mat := StandardMaterial3D.new()
	ray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ray_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ray_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ray_mat.albedo_color = Color(1.0, 0.80, 0.48, 0.010)
	for pos_data in [
		[Vector3(0.0, 9.0, 9.5), Vector3(18.0, 0.0, -24.0)],
		[Vector3(-12.0, 10.5, 4.0), Vector3(18.0, 0.0, -24.0)],
		[Vector3(14.0, 10.0, -6.0), Vector3(18.0, 0.0, -24.0)]
	]:
		var ray := MeshInstance3D.new()
		ray.mesh = cone
		ray.material_override = ray_mat
		ray.position = pos_data[0]
		ray.rotation_degrees = pos_data[1]
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(ray)


func _build_emissive_and_particles(parent: Node3D) -> void:
	# Emissive koz + fenerler
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.22
	ember_mesh.height = 0.32
	var ember_mat := _make_emissive_mat(Color(1.0, 0.48, 0.14), 1.6)
	for ep in [Vector3(0.0, 0.24, 9.5)]:
		var e := MeshInstance3D.new()
		e.mesh = ember_mesh
		e.material_override = ember_mat
		e.position = ep
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(e)

	# Partikul 1: Kamp atesi kivilcimlari
	var sparks := CPUParticles3D.new()
	sparks.position = Vector3(0.0, 0.75, 9.5)
	sparks.amount = 16
	sparks.lifetime = 1.6
	sparks.direction = Vector3(0.15, 1.0, 0.05)
	sparks.spread = 28.0
	sparks.gravity = Vector3(0.0, 0.6, 0.0)
	sparks.initial_velocity_min = 1.4
	sparks.initial_velocity_max = 3.2
	sparks.scale_amount_min = 0.05
	sparks.scale_amount_max = 0.11
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	sm.radial_segments = 4
	sm.rings = 2
	sm.material = _make_emissive_mat(Color(1.0, 0.62, 0.18), 3.0)
	sparks.mesh = sm
	parent.add_child(sparks)

	# Partikul 2: Havada ucusan bozkir toz/altin zerrecikleri
	var dust := CPUParticles3D.new()
	dust.position = Vector3(0.0, 3.2, 10.0)
	dust.amount = 14
	dust.lifetime = 4.2
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(22.0, 3.0, 22.0)
	dust.direction = Vector3(1.0, 0.15, 0.35)
	dust.spread = 25.0
	dust.gravity = Vector3(0.0, 0.05, 0.0)
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.1
	var dm := SphereMesh.new()
	dm.radius = 0.032
	dm.height = 0.064
	dm.radial_segments = 4
	dm.rings = 2
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.albedo_color = Color(1.0, 0.88, 0.64, 0.20)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.material = dmat
	dust.mesh = dm
	parent.add_child(dust)


func _apply_full_graphics_suite(parent: Node3D) -> void:
	# Shadow Mapping (mobil FPS dostu)
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		var found := get_tree().root.find_children("*", "DirectionalLight3D", true, false)
		if not found.is_empty():
			sun = found[0] as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = false
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 48.0
		sun.shadow_blur = 0.6

	# Bloom (Glow) + Color Grading
	var envs := get_tree().root.find_children("*", "WorldEnvironment", true, false)
	if not envs.is_empty():
		var we := envs[0] as WorldEnvironment
		if we != null and we.environment != null:
			var env := we.environment
			env.glow_enabled = false
			env.glow_intensity = 0.45
			env.glow_bloom = 0.14
			env.glow_hdr_threshold = 0.95
			env.adjustment_enabled = true
			env.adjustment_brightness = 0.96
			env.adjustment_contrast = 1.05
			env.adjustment_saturation = 0.96

	_build_procedural_rocks(parent)
	# _build_volumetric_rays(parent) # temiz gokyuzu ve FPS icin kapali
	_build_emissive_and_particles(parent)


func _build_han_otagi() -> void:
	var han := Node3D.new()
	han.name = "HanOtagi"
	han.add_child(_build_yurt(Vector3(0, 0, 0), 1.18, "roof_crimson", Color(0.43, 0.14, 0.12), true))
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i) + 0.65
		han.add_child(_build_yurt(Vector3(cos(a) * 16.0, 0, sin(a) * 16.0), 0.72, "roof_beige", Color(0.55, 0.48, 0.38)))

	# Tozlu toprak meydan yaması
	var plaza_mat := _get_mat("plaza_dirt_clean", Color(0.50, 0.42, 0.30))
	var _plz_m := plaza_mat as StandardMaterial3D
	if _plz_m != null:
		_plz_m.uv1_scale = Vector3(5.0, 5.0, 1.0)
		_plz_m.roughness = 0.96
	_add_mesh(han, _make_cylinder(15.5, 23.2, 0.90, 28), plaza_mat, Vector3(0.0, -0.43, 2.0))

	_build_campfire(han, Vector3(0.0, _camp_ground_y(0.0, 9.5), 9.5))
	for side: float in [-1.0, 1.0]:
		_build_banner(han, Vector3(side * 5.8, _camp_ground_y(side * 5.8, 7.0), 7.0), side)
	_build_log_seats(han, Vector2(0.0, 9.5))
	_build_supply_crates(han)
	_build_rock_clusters(han)
	_build_steppe_period_props(han)
	_populate_han_survival_props(han)
	_build_camp_foliage_ring(han)
	_build_fractal_trees(han)
	_apply_full_graphics_suite(han)
	var dts_res := load("res://scripts/world/dynamic_tree_streamer.gd")
	if dts_res != null:
		var dts: Node = dts_res.new()
		dts.name = "DynamicTreeStreamer"
		dts.set("world", self)
		add_child(dts)

	var dgs_res := load("res://scripts/world/dynamic_grass_streamer.gd")
	if dgs_res != null:
		var dgs: Node = dgs_res.new()
		dgs.name = "DynamicGrassStreamer"
		dgs.set("world", self)
		add_child(dgs)

	var guard_res := load("res://scripts/world/performance_guard.gd")
	if guard_res != null:
		var guard: Node = guard_res.new()
		guard.name = "PerformanceGuard"
		add_child(guard)

	var su_res := load("res://scripts/world/style_unifier.gd")
	if su_res != null:
		var su: Node = su_res.new()
		su.name = "StyleUnifier"
		add_child(su)

	_world_root.add_child(han)


func _build_campfire(parent: Node3D, fire_base: Vector3) -> void:
	# Taş halka
	var stone_mesh := SphereMesh.new()
	stone_mesh.radius = 0.23
	stone_mesh.height = 0.32
	stone_mesh.radial_segments = 6
	stone_mesh.rings = 3
	var stone_xforms: Array[Transform3D] = []
	for si: int in range(9):
		var sa: float = (TAU / 9.0) * float(si)
		stone_xforms.append(Transform3D(Basis(Vector3.UP, sa), fire_base + Vector3(cos(sa) * 0.9, 0.1, sin(sa) * 0.9)))
	var stone_mat := _get_mat("camp_rock", Color(0.46, 0.43, 0.40), Color(0, 0, 0), 0.0, "res://assets/textures/rock_color.jpg")
	_add_multimesh(parent, stone_mesh, stone_mat, stone_xforms)

	# Kor yatağı
	var ember_mat := _get_mat("ember_bed", Color(0.35, 0.10, 0.04), Color(0.95, 0.30, 0.06), 1.4)
	_add_mesh(parent, _make_cylinder(0.52, 0.62, 0.07, 10), ember_mat, fire_base + Vector3(0.0, 0.035, 0.0))

	# Çapraz odunlar: 3 yatık + 4 çatılmış
	var log_xforms: Array[Transform3D] = []
	for flat_i: int in range(3):
		var flat_rot := Basis.from_euler(Vector3(0.0, (PI / 3.0) * float(flat_i), PI * 0.5))
		log_xforms.append(Transform3D(flat_rot, fire_base + Vector3(0.0, 0.11 + 0.06 * float(flat_i), 0.0)))
	for lean_i: int in range(4):
		var yaw: float = (TAU / 4.0) * float(lean_i) + 0.4
		var lean_rot := Basis.from_euler(Vector3(-0.85, yaw, 0.0))
		log_xforms.append(Transform3D(lean_rot, fire_base + Vector3(sin(yaw) * 0.45, 0.45, cos(yaw) * 0.45)))
	var log_mat := _get_mat("fire_log", Color(0.30, 0.18, 0.11), Color(0, 0, 0), 0.0, "res://assets/textures/wood_color.jpg")
	_add_multimesh(parent, _make_cylinder(0.09, 0.11, 1.2, 6), log_mat, log_xforms)

	# Katmanlı alev (dış kızıl, orta turuncu, iç sarı)
	_flame_base_y = fire_base.y + 0.16
	var flame_radii: Array[float] = [0.18, 0.32, 0.47]
	var flame_heights: Array[float] = [0.68, 0.96, 1.22]
	var flame_colors: Array[Color] = [Color(1.0, 0.90, 0.42, 1.0), Color(1.0, 0.54, 0.10, 0.68), Color(0.90, 0.20, 0.05, 0.42)]
	for fi: int in range(3):
		var flame_mesh := _make_cylinder(0.0, flame_radii[fi], flame_heights[fi], 6)
		var flame_pos := Vector3(fire_base.x, _flame_base_y + flame_heights[fi] * 0.5, fire_base.z)
		_flame_layers.append(_add_mesh(parent, flame_mesh, _make_flame_material(flame_colors[fi], fi), flame_pos))

	_build_fire_sparks(parent, fire_base)

	_campfire_light = OmniLight3D.new()
	_campfire_light.position = fire_base + Vector3(0.0, 1.3, 0.0)
	_campfire_light.light_color = Color(1.0, 0.55, 0.22)
	_campfire_light.light_energy = 1.9
	_campfire_light.omni_range = 14.0
	_campfire_light.shadow_enabled = false
	parent.add_child(_campfire_light)


func _build_fire_sparks(parent: Node3D, fire_base: Vector3) -> void:
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.045, 0.045, 0.045)
	spark_mesh.material = spark_mat

	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.88, 0.45, 1.0), Color(1.0, 0.42, 0.08, 0.9), Color(0.7, 0.12, 0.02, 0.0)])

	_campfire_sparks = CPUParticles3D.new()
	_campfire_sparks.name = "AtesKivilcimlari"
	_campfire_sparks.position = fire_base + Vector3(0.0, 0.7, 0.0)
	_campfire_sparks.mesh = spark_mesh
	_campfire_sparks.amount = 24
	_campfire_sparks.lifetime = 1.9
	_campfire_sparks.preprocess = 1.0
	_campfire_sparks.randomness = 0.6
	_campfire_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_campfire_sparks.emission_sphere_radius = 0.24
	_campfire_sparks.direction = Vector3.UP
	_campfire_sparks.spread = 18.0
	_campfire_sparks.gravity = Vector3(0.18, 0.45, 0.06)
	_campfire_sparks.initial_velocity_min = 0.7
	_campfire_sparks.initial_velocity_max = 1.6
	_campfire_sparks.scale_amount_min = 0.5
	_campfire_sparks.scale_amount_max = 1.3
	_campfire_sparks.color_ramp = ramp
	_campfire_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_campfire_sparks.visibility_range_end = 70.0
	parent.add_child(_campfire_sparks)


func _build_banner(parent: Node3D, ground_pos: Vector3, side: float) -> void:
	var banner := Node3D.new()
	banner.position = ground_pos
	parent.add_child(banner)

	var wood_mat := _get_mat("dark_oak_clean", Color(0.36, 0.24, 0.15))
	var cloth_mat := _get_mat("banner_crimson", Color(0.55, 0.12, 0.10))
	var gold_mat := _get_mat("alem_gold", Color(0.95, 0.72, 0.24), Color(0.90, 0.62, 0.16), 0.35)
	var turquoise_mat := _get_mat("banner_turquoise", Color(0.16, 0.55, 0.58))

	# Direk ve bayrak kolu
	_add_mesh(banner, _make_cylinder(0.07, 0.10, 5.2, 6), wood_mat, Vector3(0.0, 2.6, 0.0))
	var arm := _add_mesh(banner, _make_cylinder(0.04, 0.04, 1.25, 5), wood_mat, Vector3(side * 0.58, 4.85, 0.0))
	arm.rotation.z = PI * 0.5

	# Altın alem: bilezik, küre, mızrak ucu ve iki yay
	_add_mesh(banner, _make_cylinder(0.16, 0.11, 0.12, 8), gold_mat, Vector3(0.0, 5.24, 0.0))
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.15
	orb_mesh.height = 0.30
	orb_mesh.radial_segments = 8
	orb_mesh.rings = 4
	_add_mesh(banner, orb_mesh, gold_mat, Vector3(0.0, 5.42, 0.0))
	_add_mesh(banner, _make_cylinder(0.0, 0.08, 0.50, 6), gold_mat, Vector3(0.0, 5.80, 0.0))
	for horn_side: float in [-1.0, 1.0]:
		var horn := _add_mesh(banner, _make_cylinder(0.0, 0.055, 0.44, 5), gold_mat, Vector3(horn_side * 0.20, 5.66, 0.0))
		horn.rotation.z = -horn_side * 0.55

	# Çift katmanlı bayrak: altın zemin + kızıl kumaş
	var border_mesh := BoxMesh.new()
	border_mesh.size = Vector3(1.04, 1.78, 0.04)
	_add_mesh(banner, border_mesh, gold_mat, Vector3(side * 0.62, 3.92, 0.0))
	var cloth_mesh := BoxMesh.new()
	cloth_mesh.size = Vector3(0.86, 1.60, 0.08)
	_add_mesh(banner, cloth_mesh, cloth_mat, Vector3(side * 0.62, 3.92, 0.0))

	# Orta damga (iki yüzden görünür)
	var emblem := _add_mesh(banner, _make_cylinder(0.22, 0.22, 0.11, 8), turquoise_mat, Vector3(side * 0.62, 4.05, 0.0))
	emblem.rotation.x = PI * 0.5

	# Alt flama uçları
	var tail_mesh := PrismMesh.new()
	tail_mesh.size = Vector3(0.50, 0.55, 0.05)
	for tail_off: float in [-0.26, 0.26]:
		var tail := _add_mesh(banner, tail_mesh, cloth_mat, Vector3(side * 0.62 + tail_off, 2.76, 0.0))
		tail.rotation.z = PI


func _build_log_seats(parent: Node3D, fire_xz: Vector2) -> void:
	var seat_xforms: Array[Transform3D] = []
	var cut_xforms: Array[Transform3D] = []
	var seat_angles: Array[float] = [0.0, 52.0, 128.0, 180.0] # Kapı yönü açık kalır
	for deg: float in seat_angles:
		var a: float = deg_to_rad(deg)
		var px: float = fire_xz.x + cos(a) * 2.7
		var pz: float = fire_xz.y + sin(a) * 2.7
		var seat_rot := Basis.from_euler(Vector3(0.0, atan2(-cos(a), -sin(a)), PI * 0.5))
		var center := Vector3(px, _camp_ground_y(px, pz) + 0.25, pz)
		seat_xforms.append(Transform3D(seat_rot, center))
		for end_sign: float in [-1.0, 1.0]:
			cut_xforms.append(Transform3D(seat_rot, center + seat_rot.y * 0.76 * end_sign))

	var bark_mat := _get_mat("seat_bark", Color(0.40, 0.26, 0.16), Color(0, 0, 0), 0.0, "res://assets/textures/wood_color.jpg")
	var cut_mat := _get_mat("seat_cut", Color(0.72, 0.54, 0.33))
	_add_multimesh(parent, _make_cylinder(0.25, 0.25, 1.5, 8), bark_mat, seat_xforms)
	_add_multimesh(parent, _make_cylinder(0.20, 0.20, 0.03, 8), cut_mat, cut_xforms)


func _build_supply_crates(parent: Node3D) -> void:
	# x, z: konum | y: meydandan yükseklik | w: dönüş
	var crate_data: Array[Vector4] = [
		Vector4(7.2, 0.0, -2.4, 0.15), Vector4(8.25, 0.0, -2.1, -0.30), Vector4(7.65, 0.9, -2.3, 0.55),
		Vector4(-7.4, 0.0, 0.4, -0.20), Vector4(-7.7, 0.0, 1.55, 0.35), Vector4(-7.5, 0.9, 0.9, 0.05)
	]
	var crate_xforms: Array[Transform3D] = []
	var band_xforms: Array[Transform3D] = []
	for data: Vector4 in crate_data:
		var crate_rot := Basis(Vector3.UP, data.w)
		var center := Vector3(data.x, _camp_ground_y(data.x, data.z) + data.y + 0.45, data.z)
		crate_xforms.append(Transform3D(crate_rot, center))
		for band_off: float in [-0.26, 0.26]:
			band_xforms.append(Transform3D(crate_rot, center + Vector3(0.0, band_off, 0.0)))

	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.9, 0.9, 0.9)
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.94, 0.10, 0.94)
	var crate_mat := _get_mat("crate_wood", Color(0.62, 0.44, 0.25), Color(0, 0, 0), 0.0, "res://assets/textures/wood_color.jpg")
	var band_mat := _get_mat("crate_band", Color(0.20, 0.15, 0.11))
	_add_multimesh(parent, crate_mesh, crate_mat, crate_xforms)
	_add_multimesh(parent, band_mesh, band_mat, band_xforms)


func _build_rock_clusters(parent: Node3D) -> void:
	var rock_rng := RandomNumberGenerator.new()
	rock_rng.seed = 1071
	var spots: Array[Vector2] = [
		Vector2(18.5, 0.5), Vector2(-18.0, 3.5), Vector2(3.0, 20.0),
		Vector2(-4.0, -18.5), Vector2(15.0, 17.0), Vector2(-17.0, -1.5)
	]
	var rock_xforms: Array[Transform3D] = []
	for spot: Vector2 in spots:
		for ri: int in range(4):
			var rx: float = spot.x + rock_rng.randf_range(-1.1, 1.1)
			var rz: float = spot.y + rock_rng.randf_range(-1.1, 1.1)
			var size_f: float = 1.0 if ri == 0 else rock_rng.randf_range(0.35, 0.7)
			var rock_rot := Basis(Vector3.UP, rock_rng.randf_range(0.0, TAU)).scaled(Vector3(size_f, size_f * 0.8, size_f))
			rock_xforms.append(Transform3D(rock_rot, Vector3(rx, _camp_ground_y(rx, rz) + 0.25 * size_f, rz)))

	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.75
	rock_mesh.height = 1.1
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3
	var rock_mat := _get_mat("camp_rock", Color(0.46, 0.43, 0.40), Color(0, 0, 0), 0.0, "res://assets/textures/rock_color.jpg")
	_rock_chunks.append(_add_multimesh(parent, rock_mesh, rock_mat, rock_xforms))


func _build_ulukayin() -> void:
	var ulu := Node3D.new()
	ulu.name = "UlukayinKam"
	var uc := Vector3(0, get_terrain_height(0, -165), -165)
	var trunk_mat := _get_mat("dark_oak", Color(0.21, 0.15, 0.11))
	_add_mesh(ulu, _make_cylinder(0.9, 1.9, 14.0, 8), trunk_mat, uc + Vector3(0, 7.0, 0))
	var stone_mat := _get_mat("slate_stone", Color(0.88, 0.88, 0.86), Color(0, 0, 0), 0.0, "res://assets/textures/rock_color.jpg")
	var balbal_mesh := BoxMesh.new()
	balbal_mesh.size = Vector3(0.9, 3.2, 0.6)
	for i: int in range(8):
		var a: float = (TAU / 8.0) * float(i)
		var bx: float = cos(a) * 18.0
		var bz: float = -165.0 + sin(a) * 18.0
		_add_mesh(ulu, balbal_mesh, stone_mat, Vector3(bx, get_terrain_height(bx, bz) + 1.6, bz))
	_world_root.add_child(ulu)


func _build_kanyon() -> void:
	var kanyon := Node3D.new()
	kanyon.name = "KizilKanyon"
	var base := Vector3(-188, get_terrain_height(-188, -12), -12)
	var red_mat := _get_mat("canyon_red", Color(0.92, 0.68, 0.58), Color(0, 0, 0), 0.0, "res://assets/textures/rock_color.jpg")
	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(5.0, 12.0, 6.0)
	for s: float in [-1.0, 1.0]:
		_add_mesh(kanyon, pillar_mesh, red_mat, base + Vector3(0, 6.0, s * 6.5))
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


func _make_river_flow_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_lambert, specular_schlick_ggx;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float wnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash22(i).x;
	float b = hash22(i + vec2(1.0, 0.0)).x;
	float c = hash22(i + vec2(0.0, 1.0)).x;
	float d = hash22(i + vec2(1.0, 1.0)).x;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Flow map vektoru (nehir akinti yonu + kivrım)
	vec2 flow = normalize(vec2(1.0, sin(wp.x * 0.08) * 0.45)) * 0.42;
	float phase0 = fract(TIME * 0.25);
	float phase1 = fract(TIME * 0.25 + 0.5);
	float blend = abs(phase0 * 2.0 - 1.0);

	vec2 uv0 = wp.xz * 0.22 - flow * phase0;
	vec2 uv1 = wp.xz * 0.22 - flow * phase1;

	float n0 = wnoise(uv0 * 2.4) * 0.6 + wnoise(uv0 * 5.3) * 0.4;
	float n1 = wnoise(uv1 * 2.4) * 0.6 + wnoise(uv1 * 5.3) * 0.4;
	float foam = smoothstep(0.66, 0.88, mix(n0, n1, blend));

	vec3 deep = vec3(0.08, 0.24, 0.30);
	vec3 shallow = vec3(0.16, 0.42, 0.48);
	vec3 col = mix(deep, shallow, mix(n0, n1, blend));
	col = mix(col, vec3(0.82, 0.88, 0.90), foam * 0.45);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(col, vec3(0.72, 0.80, 0.86), fresnel * 0.55);
	ROUGHNESS = mix(0.12, 0.45, foam);
	SPECULAR = 0.75;
	ALPHA = 0.82;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _make_foliage_shader_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

varying vec3 inst_pos;
varying vec2 local_uv;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	inst_pos = wp;
	local_uv = UV;
	float sway_mask = clamp(VERTEX.y + 0.3, 0.0, 1.0);
	vec2 flow_uv = wp.xz * 0.032 - vec2(TIME * 0.18, TIME * 0.08);
	float fx = sin(flow_uv.x * 6.2831 + cos(flow_uv.y * 4.1) * 1.4);
	float fz = cos(flow_uv.y * 5.7 + sin(flow_uv.x * 3.8) * 1.2);
	vec2 flow_dir = normalize(vec2(0.85, 0.35) + vec2(fx, fz) * 0.55);
	float gust = 0.55 + 0.45 * sin(TIME * 1.7 + wp.x * 0.14 + wp.z * 0.09);
	VERTEX.xz += flow_dir * (0.22 * gust * sway_mask);
}

void fragment() {
	float n = fract(sin(dot(floor(inst_pos.xz * 2.0), vec2(12.9898, 78.233))) * 43758.5453);
	float tip = clamp(inst_pos.y * 0.08 + 0.5, 0.0, 1.0);
	vec3 olive = vec3(0.20, 0.36, 0.14);
	vec3 dry_gold = vec3(0.38, 0.44, 0.18);
	vec3 lush = vec3(0.26, 0.46, 0.16);
	vec3 base_c = mix(olive, dry_gold, n);
	ALBEDO = mix(base_c, lush, tip * 0.25) * COLOR.rgb;
	// Prosedurel Alpha Masking (3 yaprakli sivri bozkir otu silueti)
	float h = 1.0 - local_uv.y;
	float b1 = smoothstep(0.14 * (1.0 - h), 0.0, abs(local_uv.x - 0.5 + sin(h * 2.6) * 0.08));
	float b2 = smoothstep(0.11 * (1.0 - h * 0.92), 0.0, abs(local_uv.x - 0.28 + h * 0.14));
	float b3 = smoothstep(0.11 * (1.0 - h * 0.92), 0.0, abs(local_uv.x - 0.72 - h * 0.14));
	float edge_n = fract(sin(dot(floor(local_uv * 24.0), vec2(12.9898, 78.233))) * 43758.5453) * 0.08;
	float blade_mask = clamp(max(b1, max(b2, b3)) + edge_n - h * 0.18, 0.0, 1.0);
	ALBEDO *= mix(0.78, 1.24, h);
	ALPHA = blade_mask;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ROUGHNESS = 0.96;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _build_chunked_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var chunk_size: float = WORLD_SIZE / float(CHUNK_COUNT)

	var grass_mesh := PrismMesh.new()
	grass_mesh.size = Vector3(0.38, 0.55, 0.18)
	var grass_mat: Material = _make_foliage_shader_material()
	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radius = 0.55
	shrub_mesh.height = 0.68
	shrub_mesh.radial_segments = 6
	shrub_mesh.rings = 3
	var shrub_mat := _get_mat("steppe_shrub", Color(0.25, 0.31, 0.17))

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

			var g_xforms: Array[Transform3D] = []
			for gi: int in range(12):
				var gx: float = rng.randf_range(min_x, min_x + chunk_size)
				var gz: float = rng.randf_range(min_z, min_z + chunk_size)
				if get_road_distance(gx, gz) < 5.5 or is_river_zone(gx, gz):
					continue
				if Vector2(gx, gz).length() < 21.0:
					continue
				var gy: float = get_terrain_height(gx, gz)
				if gy > 10.0:
					continue
				var g_scale: float = rng.randf_range(0.75, 1.55)
				var g_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(g_scale, rng.randf_range(0.7, 1.4), g_scale))
				g_xforms.append(Transform3D(g_basis, Vector3(gx, gy + 0.28 * g_scale, gz)))
			if not g_xforms.is_empty():
				var g_inst: MultiMeshInstance3D = _add_multimesh(_world_root, grass_mesh, grass_mat, g_xforms)
				g_inst.visibility_range_end = 65.0
				_grass_chunks.append(g_inst)

			var s_xforms: Array[Transform3D] = []
			for si: int in range(18):
				var sx: float = rng.randf_range(min_x, min_x + chunk_size)
				var sz: float = rng.randf_range(min_z, min_z + chunk_size)
				if get_road_distance(sx, sz) < 7.0 or is_river_zone(sx, sz) or Vector2(sx, sz).length() < 23.0:
					continue
				var sy: float = get_terrain_height(sx, sz)
				if sy > 9.0:
					continue
				var sc: float = rng.randf_range(0.65, 1.35)
				var s_basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc * 1.15, sc * 0.78, sc))
				s_xforms.append(Transform3D(s_basis, Vector3(sx, sy + 0.22 * sc, sz)))
			if not s_xforms.is_empty():
				var s_inst: MultiMeshInstance3D = _add_multimesh(_world_root, shrub_mesh, shrub_mat, s_xforms)
				s_inst.visibility_range_end = 95.0
				_grass_chunks.append(s_inst)

			if min_x > 40.0 or min_z < -100.0:
				var tr_mm := MultiMesh.new()
				tr_mm.transform_format = MultiMesh.TRANSFORM_3D
				tr_mm.mesh = trunk_mesh
				tr_mm.instance_count = 6
				var fl_mm := MultiMesh.new()
				fl_mm.transform_format = MultiMesh.TRANSFORM_3D
				fl_mm.mesh = foliage_mesh
				fl_mm.instance_count = 18
				for ti: int in range(6):
					var tx: float = rng.randf_range(min_x, min_x + chunk_size)
					var tz: float = rng.randf_range(min_z, min_z + chunk_size)
					var ty: float = get_terrain_height(tx, tz)
					tr_mm.set_instance_transform(ti, Transform3D(Basis.IDENTITY, Vector3(tx, ty + 1.9, tz)))
					fl_mm.set_instance_transform(ti * 3, Transform3D(Basis.IDENTITY.scaled(Vector3(1.15, 0.9, 1.1)), Vector3(tx, ty + 4.1, tz)))
					fl_mm.set_instance_transform(ti * 3 + 1, Transform3D(Basis.IDENTITY.scaled(Vector3(0.85, 0.85, 0.85)), Vector3(tx + 0.45, ty + 5.3, tz - 0.3)))
					fl_mm.set_instance_transform(ti * 3 + 2, Transform3D(Basis.IDENTITY.scaled(Vector3(0.62, 0.78, 0.62)), Vector3(tx - 0.3, ty + 6.4, tz + 0.25)))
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
	if _current_preset == 1:
		grass_dist = 45.0
		tree_dist = 190.0
	elif _current_preset == 2:
		grass_dist = 65.0
		tree_dist = 240.0

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_scale = 0.65 if _current_preset == 0 else (0.78 if _current_preset == 1 else 0.95)

	for g: MultiMeshInstance3D in _grass_chunks:
		if is_instance_valid(g):
			g.visibility_range_end = grass_dist
	for t: MultiMeshInstance3D in _tree_chunks:
		if is_instance_valid(t):
			t.visibility_range_end = tree_dist
	if is_instance_valid(_campfire_sparks):
		_campfire_sparks.amount = 12 if _current_preset == 0 else 24
	if _sun != null:
		_sun.shadow_enabled = false # Mobil FPS için gölgeler her ayarda kapalı


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.far = 420.0
	_world_root.add_child(cam)
	cam.look_at_from_position(Vector3(22, 16, 30), Vector3(0, 2, 0), Vector3.UP)
	cam.current = true


func _build_steppe_period_props(parent: Node3D) -> void:
	var stone_mat := _get_mat("balbal_stone", Color(0.46, 0.45, 0.42))
	var moss_mat := _get_mat("mossy_rock", Color(0.32, 0.38, 0.24))
	var wood_mat := _get_mat("period_wood", Color(0.36, 0.24, 0.15))
	var iron_mat := _get_mat("period_iron", Color(0.24, 0.25, 0.28))
	var target_mat := _get_mat("archery_target", Color(0.76, 0.68, 0.50))
	var red_mat := _get_mat("archery_red", Color(0.58, 0.16, 0.14))

	# Balbal taslari (eski Turk mezar/anma taslari)
	for bp: Vector2 in [Vector2(-12.5, 16.5), Vector2(13.0, 15.8), Vector2(-18.0, -4.0), Vector2(19.0, -3.5)]:
		var by: float = get_terrain_height(bp.x, bp.y)
		var b_body := _make_cylinder(0.28, 0.36, 1.55, 8)
		_add_mesh(parent, b_body, stone_mat, Vector3(bp.x, by + 0.72, bp.y))
		var b_head := SphereMesh.new()
		b_head.radius = 0.25; b_head.height = 0.46; b_head.radial_segments = 8; b_head.rings = 4
		_add_mesh(parent, b_head, stone_mat, Vector3(bp.x, by + 1.66, bp.y))

	# Canli yosunlu kaya kumeleri
	for rp: Vector2 in [Vector2(-15.5, 10.5), Vector2(14.8, 9.2), Vector2(-9.5, -14.5), Vector2(11.5, -13.0)]:
		var ry: float = get_terrain_height(rp.x, rp.y)
		var r1 := SphereMesh.new()
		r1.radius = 0.85; r1.height = 1.1; r1.radial_segments = 7; r1.rings = 4
		_add_mesh(parent, r1, stone_mat, Vector3(rp.x, ry + 0.22, rp.y))
		var r2 := SphereMesh.new()
		r2.radius = 0.52; r2.height = 0.65; r2.radial_segments = 6; r2.rings = 3
		_add_mesh(parent, r2, moss_mat, Vector3(rp.x + 0.65, ry + 0.14, rp.y + 0.35))

	# At baglama direkleri
	for hp: Vector2 in [Vector2(-10.5, 4.5), Vector2(10.5, 4.5)]:
		var hy: float = get_terrain_height(hp.x, hp.y)
		_add_mesh(parent, _make_cylinder(0.08, 0.10, 1.25, 6), wood_mat, Vector3(hp.x - 1.1, hy + 0.60, hp.y))
		_add_mesh(parent, _make_cylinder(0.08, 0.10, 1.25, 6), wood_mat, Vector3(hp.x + 1.1, hy + 0.60, hp.y))
		var rail := BoxMesh.new()
		rail.size = Vector3(2.6, 0.10, 0.10)
		_add_mesh(parent, rail, wood_mat, Vector3(hp.x, hy + 1.05, hp.y))

	# Demirci orsu ve kutugu
	var fy: float = get_terrain_height(9.2, 13.5)
	_add_mesh(parent, _make_cylinder(0.42, 0.48, 0.68, 8), wood_mat, Vector3(9.2, fy + 0.32, 13.5))
	var anvil := BoxMesh.new()
	anvil.size = Vector3(0.68, 0.28, 0.30)
	_add_mesh(parent, anvil, iron_mat, Vector3(9.2, fy + 0.78, 13.5))

	# Okculuk hedefi (egitim alani)
	var ty: float = get_terrain_height(-9.8, 13.8)
	_add_mesh(parent, _make_cylinder(0.07, 0.08, 1.45, 6), wood_mat, Vector3(-9.8, ty + 0.70, 13.8))
	var board := _make_cylinder(0.62, 0.62, 0.12, 12)
	var board_inst := MeshInstance3D.new()
	board_inst.mesh = board
	board_inst.position = Vector3(-9.8, ty + 1.18, 13.68)
	board_inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	board_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board_inst.material_override = target_mat
	parent.add_child(board_inst)
	var bull := _make_cylinder(0.24, 0.24, 0.14, 10)
	var bull_inst := MeshInstance3D.new()
	bull_inst.mesh = bull
	bull_inst.position = Vector3(-9.8, ty + 1.18, 13.66)
	bull_inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	bull_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bull_inst.material_override = red_mat
	parent.add_child(bull_inst)
