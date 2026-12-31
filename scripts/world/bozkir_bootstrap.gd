extends Node3D

## ÖTÜKEN: Kök Börü — 640x640m Tarihi Gerçekçi Low-Poly Bozkır Dünyası
## Godot 4.3+ / GLES3 (Compatibility) / Zero-Texture GLSL Shader + 8 Bölge + Yol Ağı
## Harici .glb/.png/.wav olmadan çalışır; res://assets/models/otag.glb varsa otomatik yükler.

const WORLD_SIZE: float = 640.0
const HALF_WORLD: float = 320.0
const GRID_RES: int = 128
const TERRAIN_CHUNKS: int = 8
const TREE_CELL: float = 60.0
const GrassField = preload("res://scripts/world/grass_field.gd")
const Build = preload("res://scripts/world/build.gd")
const Castle = preload("res://scripts/world/castle.gd")
const Village = preload("res://scripts/world/village.gd")
const Chest = preload("res://scripts/world/chest.gd")
const Npc = preload("res://scripts/world/npc.gd")
const Waypoint = preload("res://scripts/world/waypoint.gd")
const FishingSpot = preload("res://scripts/world/fishing_spot.gd")
const DayCycle = preload("res://scripts/world/sky.gd")
# [köy, model, ad, köy merkezine göre konum]
const PEOPLE: Array[Array] = [
	["han", "satici", "Aybike Bacı", Vector2(-6.5, 9.0)],
	["bozkurt", "ciftci", "Tomris", Vector2(6.0, 1.0)],
	["akca", "satici", "Bezirgân Selen", Vector2(-6.5, 9.0)],
]
# [kimlik, ad, konum]
const WAYPOINT_SITES: Array[Array] = [
	["han", "Han Otağı", Vector2(6.0, 14.0)], ["bozkurt", "Bozkurt Köyü", Vector2(-124.0, -112.0)],
	["akca", "Akça Kervan Köyü", Vector2(116.0, 134.0)], ["bati", "Kızılkır Yolu", Vector2(-112.0, 70.0)],
	["dogu", "Orman Kıyısı", Vector2(138.0, -30.0)], ["kuzey", "Ulukayın", Vector2(8.0, -150.0)],
]
# Kaleler: fetih kimliği, merkez, sur yarıçapı
const CASTLE_SITES: Array[Array] = [
	["gozcu", Vector2(0, -62), 18.0],
	["kizilkir", Vector2(-145, 100), 19.0],
	["orman", Vector2(172, -42), 19.0],
	["tepegoz", Vector2(-188, -12), 22.0],
]
const VILLAGE_SITES: Array[Array] = [["han", Vector2(0, 0)], ["bozkurt", Vector2(-135, -125)], ["akca", Vector2(128, 122)]]
const CHEST_SPOTS: Array[Vector2] = [
	Vector2(40, 26), Vector2(-52, 42), Vector2(70, -72), Vector2(-90, -42), Vector2(102, 52), Vector2(-62, -150), Vector2(62, -138),
	Vector2(148, 62), Vector2(-152, -72), Vector2(188, -102), Vector2(-100, 132), Vector2(58, 118), Vector2(4, -196), Vector2(-206, 44),
]

var _castles: Dictionary = {}
var _day: DayCycle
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
var _near_trees: Array[MultiMeshInstance3D] = []
var _far_trees: Array[MultiMeshInstance3D] = []
var _rocks: Array[MultiMeshInstance3D] = []
var _grass: GrassField
var _decor: Array[MultiMeshInstance3D] = []
var _terrain_material: ShaderMaterial
var _water_material: ShaderMaterial
var _leaf_materials: Array[ShaderMaterial] = []
var _leaf_shader: Shader
var _heights := PackedFloat32Array()
var _ground_colors := PackedColorArray()
var _campfire_sparks: CPUParticles3D
var _campfire_light: OmniLight3D
var _fire_flicker_time: float = 0.0
var _current_preset: int = 1
var _color_noise: FastNoiseLite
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
		"name": "Bozkurt Köyü",
		"faction": "Dost Savaşçı",
		"features": "Okçuluk, Silah Rafları, Alpler",
		"pos": Vector2(-135.0, -125.0),
		"fast_travel": true,
		"color": Color(0.76, 0.62, 0.34)
	},
	{
		"id": "akca_kervan",
		"name": "Akça Kervan Köyü",
		"faction": "Tarafsız Tüccar",
		"features": "Pazar, İpek, Kuyu, Şifacı",
		"pos": Vector2(128.0, 122.0),
		"fast_travel": true,
		"color": Color(0.84, 0.78, 0.62)
	},
	{
		"id": "kizilkir_haydut",
		"name": "Kızılkır Kalesi",
		"faction": "Düşman Yağmacı",
		"features": "Tahkimat, Yağma, Haydutlar",
		"pos": Vector2(-145.0, 100.0),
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
	[Vector2(0, 0), Vector2(-145, 100)],
	[Vector2(0, 0), Vector2(-188, -12)],
	[Vector2(0, 0), Vector2(172, -42)]
]


func _ready() -> void:
	add_to_group("world_bootstrap")
	_current_preset = initial_graphics_preset
	if auto_build_on_ready:
		build_world()


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		for mat: ShaderMaterial in _leaf_materials:
			mat.set_shader_parameter("eye", cam.global_position)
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

	if dist_center < 42.0:
		var ct: float = clampf((dist_center - 28.0) / 14.0, 0.0, 1.0)
		h = lerpf(0.0, h, ct)

	for village: Array in VILLAGE_SITES:
		var vd: float = Vector2(x, z).distance_to(village[1])
		if vd < 36.0:
			h = lerpf(0.15, h, clampf((vd - 24.0) / 12.0, 0.0, 1.0))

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

	for site: Array in CASTLE_SITES:
		var cd: float = Vector2(x, z).distance_to(site[1])
		var flat: float = float(site[2]) + 4.0
		if cd < flat + 12.0:
			h = lerpf(0.6, h, clampf((cd - flat) / 12.0, 0.0, 1.0))
	return h


func _get_terrain_color(x: float, z: float, h: float) -> Color:
	var n: float = _color_noise.get_noise_2d(x, z)
	var fine: float = _color_noise.get_noise_2d(x * 4.0 + 90.0, z * 4.0)
	# Bozkır: canlı yeşilden açık yeşile yumuşak geçiş (doğu ormanı daha koyu)
	var col := Color(0.27, 0.52, 0.22).lerp(Color(0.48, 0.64, 0.24), clampf(n * 1.6 + 0.4, 0.0, 1.0))
	col = col.lerp(Color(0.22, 0.52, 0.28), clampf((x - 75.0) / 45.0, 0.0, 1.0))
	var canyon: float = clampf((85.0 - Vector2(x + 195.0, z + 12.0).length()) / 35.0, 0.0, 1.0)
	col = col.lerp(Color(0.70, 0.43, 0.27), canyon)
	col = col.lerp(Color(0.48, 0.45, 0.42), clampf((h - 9.0) / 6.0, 0.0, 1.0))
	col = col.lerp(Color(0.92, 0.93, 0.96), clampf((h - 18.0) / 5.0, 0.0, 1.0))
	return col * (1.0 + fine * 0.13)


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
	_near_trees.clear()
	_far_trees.clear()
	_rocks.clear()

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
	_build_grass()
	_build_decor()
	_build_waypoint_beacon()
	# Kayıtlı ayar ve basamak korunur
	_current_preset = PerfGuard.preset
	apply_quality(PerfGuard.settings())

	if create_preview_camera:
		_build_camera()
	_day = DayCycle.new()
	_day.sun = _sun
	_day.env = _env
	_day.sky_material = _env.sky.sky_material
	_world_root.add_child(_day)
	_day.apply()


func _init_noise() -> void:
	_terrain_noise = FastNoiseLite.new()
	_terrain_noise.seed = 4242
	_terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_terrain_noise.frequency = 0.0085
	_terrain_noise.fractal_octaves = 3
	_color_noise = FastNoiseLite.new()
	_color_noise.seed = 99
	_color_noise.frequency = 0.02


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

// R çim, G toprak, B kaya, A kaldırım
uniform sampler2D ground_tex : filter_linear_mipmap_anisotropic, repeat_enable;
// R yol, G kum, B kaldırım, A kayalık
uniform sampler2D splat_tex : filter_linear, repeat_disable;

varying vec3 at;
varying float slope;

void vertex() {
	at = VERTEX;
	slope = 1.0 - NORMAL.y;
}

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

void fragment() {
	vec4 s = texture(splat_tex, (at.xz + 320.0) / 640.0);
	vec4 t = texture(ground_tex, at.xz * 0.21);
	vec4 big = texture(ground_tex, at.xz * 0.027 + vec2(0.37, 0.11));
	vec3 base = lin(COLOR.rgb);
	// Katman sınırları desenle kırılır: düz boyanmış gibi durmaz
	float ragged = (t.g - 0.5) * 0.35 + (big.g - 0.5) * 0.6;

	vec3 col = base * (0.5 + t.r) * (0.78 + big.r * 0.44);

	float sand = smoothstep(0.3, 0.7, s.g + ragged);
	col = mix(col, lin(vec3(0.88, 0.77, 0.52)) * (0.7 + t.g * 0.6), sand);

	float rock = smoothstep(0.35, 0.65, max(s.a, smoothstep(0.07, 0.2, slope)) + (t.b - 0.5) * 0.3 + ragged);
	col = mix(col, mix(lin(vec3(0.6, 0.55, 0.5)), base, 0.45) * (0.3 + t.b * 1.4), rock);

	float path = smoothstep(0.34, 0.66, s.r + ragged);
	// Yol kenarında koyu çim şeridi
	col *= 1.0 - 0.22 * smoothstep(0.05, 0.4, s.r + ragged) * (1.0 - path);
	col = mix(col, lin(vec3(0.70, 0.58, 0.41)) * (0.42 + t.g * 1.16), path);

	float stone = smoothstep(0.35, 0.65, s.b + ragged);
	col = mix(col, lin(vec3(0.66, 0.6, 0.52)) * (0.25 + t.a * 1.5), stone);

	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("ground_tex", load("res://assets/dunya/zemin.res"))
	return mat


# Zemin katman haritasının tek noktası: yol, kum, kaldırım, kayalık
func _splat(x: float, z: float, h: float) -> Color:
	var wobble: float = _color_noise.get_noise_2d(x * 5.0, z * 5.0) * 2.2
	var road: float = clampf((4.6 - get_road_distance(x, z) - wobble) / 3.0, 0.0, 1.0)
	var sand: float = 0.0
	if is_river_zone(x, z):
		sand = clampf((0.1 - h) / 0.9, 0.0, 1.0)
	var paved: float = 0.0
	var p := Vector2(x, z)
	for village: Array in VILLAGE_SITES:
		# Köy meydanı: ortada kaldırım, çevresi ezilmiş toprak
		var d: float = p.distance_to(village[1]) + wobble * 2.0
		paved = maxf(paved, clampf((9.0 - d) / 4.0, 0.0, 1.0))
		road = maxf(road, clampf((17.0 - d) / 9.0, 0.0, 1.0) * 0.72)
	for site: Array in CASTLE_SITES:
		var d: float = p.distance_to(site[1])
		var inner: float = float(site[2])
		paved = maxf(paved, clampf((inner * 0.55 - d - wobble * 2.0) / 4.0, 0.0, 1.0))
		road = maxf(road, clampf((inner + 1.0 - d) / 4.0, 0.0, 1.0) * 0.7)
	var rocky: float = clampf((48.0 - Vector2(x + 188.0, z + 12.0).length()) / 20.0, 0.0, 1.0) * clampf(0.5 + wobble * 0.45, 0.0, 1.0)
	return Color(road, sand, paved, rocky)


func _make_water_shader_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, blend_mix;

uniform sampler2D height_tex : filter_linear, repeat_disable;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME;
	float w = sin(dot(p, vec2(0.31, 0.17)) + t * 1.1) + sin(dot(p, vec2(-0.13, 0.47)) - t * 1.4) + 0.6 * sin(dot(p, vec2(0.71, -0.53)) + t * 2.0);
	float near = 1.0 - smoothstep(25.0, 90.0, length(VERTEX));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 deep = mix(vec3(0.02, 0.13, 0.2), vec3(0.04, 0.27, 0.33), clamp(w * 0.2 * near + 0.5, 0.0, 1.0));
	float glint = smoothstep(1.9, 2.5, w) * near;
	// Kıyıya yaklaştıkça turkuaz sığlık ve dalgalı köpük çizgisi
	float depth = -1.6 - texture(height_tex, (p + 320.0) / 640.0).r;
	deep = mix(vec3(0.13, 0.52, 0.5), deep, smoothstep(0.0, 1.8, depth));
	float foam = 1.0 - smoothstep(0.1, 0.34, depth + 0.07 * w);
	foam = max(foam, smoothstep(0.85, 0.97, sin(depth * 11.0 + t * 1.6 + w * 0.6)) * (1.0 - smoothstep(0.3, 0.9, depth)));
	ALBEDO = mix(mix(deep, vec3(0.42, 0.58, 0.72), fres * 0.8) + vec3(glint * 0.35), vec3(0.85, 0.93, 0.95), foam);
	ALPHA = mix(0.55, 0.92, smoothstep(0.0, 1.0, depth) + foam);
	ROUGHNESS = 0.4;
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


func _make_sky_material() -> ShaderMaterial:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var clouds := NoiseTexture2D.new()
	clouds.noise = noise
	clouds.seamless = true
	clouds.width = 256
	clouds.height = 256
	var shader := Shader.new()
	shader.code = """
shader_type sky;

uniform sampler2D clouds : filter_linear, repeat_enable;
uniform vec3 horizon : source_color = vec3(0.74, 0.82, 0.88);
uniform vec3 zenith : source_color = vec3(0.13, 0.34, 0.66);
uniform float night = 0.0;

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.5));
	if (night > 0.01 && EYEDIR.y > 0.05) {
		vec3 cell = floor(EYEDIR * 160.0);
		float star = step(0.9975, fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453));
		col += vec3(star * night * 0.9);
	}
	if (LIGHT0_ENABLED) {
		float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		col += vec3(1.0, 0.82, 0.55) * (pow(s, 700.0) * 2.0 + pow(s, 6.0) * 0.18);
	}
	if (EYEDIR.y > 0.0) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.16) * 0.28 + vec2(TIME * 0.004, 0.0);
		float n = texture(clouds, uv).r;
		float cover = smoothstep(0.52, 0.78, n) * smoothstep(0.0, 0.14, EYEDIR.y);
		col = mix(col, mix(vec3(0.82, 0.85, 0.9), vec3(1.0, 0.97, 0.92), n) * mix(vec3(1.0), horizon + vec3(0.1), max(night, 0.35)), cover);
	}
	COLOR = col;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("clouds", clouds)
	return mat


func _build_environment_and_sun() -> void:
	var sky := Sky.new()
	sky.sky_material = _make_sky_material()
	sky.radiance_size = Sky.RADIANCE_SIZE_32

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.70, 0.86)
	_env.ambient_light_energy = 0.5
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.66, 0.75, 0.84)
	_env.fog_depth_begin = 140.0
	_env.fog_depth_end = 420.0
	_env.fog_density = 0.0022
	_env.fog_sky_affect = 0.0

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = _env
	_world_root.add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "Gunes"
	_sun.light_color = Color(1.0, 0.92, 0.78)
	_sun.light_energy = 1.2
	_sun.shadow_enabled = false
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 34.0
	_sun.shadow_opacity = 0.72
	_sun.rotation_degrees = Vector3(-38.0, 42.0, 0.0)
	_world_root.add_child(_sun)


func _build_terrain() -> void:
	var side: int = GRID_RES + 1
	var step: float = WORLD_SIZE / float(GRID_RES)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(side * side)
	normals.resize(side * side)
	colors.resize(side * side)
	for iz: int in range(side):
		for ix: int in range(side):
			var idx: int = iz * side + ix
			var wx: float = -HALF_WORLD + float(ix) * step
			var wz: float = -HALF_WORLD + float(iz) * step
			var wy: float = get_terrain_height(wx, wz)
			verts[idx] = Vector3(wx, wy, wz)
			colors[idx] = _get_terrain_color(wx, wz, wy)
	for iz: int in range(side):
		for ix: int in range(side):
			var l: float = verts[iz * side + maxi(ix - 1, 0)].y
			var r: float = verts[iz * side + mini(ix + 1, GRID_RES)].y
			var d: float = verts[maxi(iz - 1, 0) * side + ix].y
			var u: float = verts[mini(iz + 1, GRID_RES) * side + ix].y
			normals[iz * side + ix] = Vector3(l - r, 2.0 * step, d - u).normalized()

	_heights.resize(side * side)
	for i: int in range(side * side):
		_heights[i] = verts[i].y
	_ground_colors = colors

	var body := StaticBody3D.new()
	body.name = "BozkirArazi"
	_world_root.add_child(body)
	_terrain_material = _make_terrain_shader_material()
	var faces := PackedVector3Array()
	var per_chunk: int = GRID_RES / TERRAIN_CHUNKS
	# Parçalara böl: kameranın görmediği parça hiç çizilmez
	for cz: int in range(TERRAIN_CHUNKS):
		for cx: int in range(TERRAIN_CHUNKS):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for iz: int in range(cz * per_chunk, (cz + 1) * per_chunk):
				for ix: int in range(cx * per_chunk, (cx + 1) * per_chunk):
					var i0: int = iz * side + ix
					for i: int in [i0, i0 + 1, i0 + side, i0 + 1, i0 + side + 1, i0 + side]:
						st.set_color(colors[i])
						st.set_normal(normals[i])
						st.add_vertex(verts[i])
						faces.append(verts[i])
			st.index()
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.material_override = _terrain_material
			body.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


func _build_distant_mountains() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [yarıçap, taban yükseklik, oynama, etek rengi, doruk rengi]
	var layers: Array[Array] = [
		[MOUNTAIN_RING_RADIUS + 90.0, 62.0, 55.0, Color(0.50, 0.66, 0.82), Color(0.72, 0.80, 0.94)],
		[MOUNTAIN_RING_RADIUS + 25.0, 34.0, 38.0, Color(0.30, 0.48, 0.52), Color(0.42, 0.56, 0.74)],
		[MOUNTAIN_RING_RADIUS - 30.0, 14.0, 18.0, Color(0.24, 0.40, 0.28), Color(0.34, 0.52, 0.42)],
	]
	var segs: int = 120
	for li: int in range(layers.size()):
		var layer: Array = layers[li]
		var r: float = layer[0]
		var tops: Array[Vector3] = []
		for i: int in range(segs):
			var a: float = TAU * i / segs
			var n: float = absf(noise.get_noise_2d(cos(a) * 9.0 + li * 20.0, sin(a) * 9.0))
			var jag: float = absf(noise.get_noise_2d(cos(a) * 30.0, sin(a) * 30.0 + li * 7.0))
			tops.append(Vector3(cos(a) * r, float(layer[1]) + float(layer[2]) * (n * 1.6 + jag * 0.6), sin(a) * r))
		for i: int in range(segs):
			var t0: Vector3 = tops[i]
			var t1: Vector3 = tops[(i + 1) % segs]
			var b0 := Vector3(t0.x, -25.0, t0.z)
			var b1 := Vector3(t1.x, -25.0, t1.z)
			for v: Array in [[b0, 3], [t0, 4], [t1, 4], [b0, 3], [t1, 4], [b1, 3]]:
				st.set_color(layer[v[1]])
				st.add_vertex(v[0])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	var ring := MeshInstance3D.new()
	ring.name = "UzakDaglar"
	ring.mesh = st.commit()
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_root.add_child(ring)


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


func _prop(model: String) -> Node3D:
	return Build.model(model)


func _place_prop(parent: Node3D, model: String, x: float, z: float, scale_f: float, yaw: float = 0.0) -> void:
	var node: Node3D = _prop(model)
	node.position = Vector3(x, get_terrain_height(x, z), z)
	node.scale = Vector3.ONE * scale_f
	node.rotation.y = yaw
	for child: Node in node.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).visibility_range_end = 150.0
	parent.add_child(node)


# Köy meydanını yaşatan eşyalar
func _dress_oba(parent: Node3D, center: Vector2, flag: String) -> void:
	_place_prop(parent, flag, center.x - 6.0, center.y + 9.0, 1.0)
	_place_prop(parent, flag, center.x + 6.0, center.y + 9.0, 1.0)
	_place_prop(parent, "fici", center.x - 8.0, center.y + 2.0, 4.0)
	_place_prop(parent, "cuval", center.x - 8.4, center.y + 7.4, 7.0)
	_place_prop(parent, "sandik", center.x - 7.6, center.y + 8.6, 4.0, 0.5)


func _build_all_obas_and_landmarks() -> void:
	_castles.clear()
	for village: Array in VILLAGE_SITES:
		var v := Village.new()
		v.name = "Koy_" + str(village[0])
		_world_root.add_child(v)
		v.build(self, village[0], village[1])
		_dress_oba(v, village[1], "sancak_gok")
	for site: Array in CASTLE_SITES:
		var c := Castle.new()
		c.name = "Kale_" + str(site[0])
		_world_root.add_child(c)
		c.build(self, site[1], site[2], false)
		_castles[site[0]] = c
	for i: int in range(CHEST_SPOTS.size()):
		var chest := Chest.new()
		chest.index = i
		var spot: Vector2 = CHEST_SPOTS[i]
		chest.position = Vector3(spot.x, get_terrain_height(spot.x, spot.y), spot.y)
		_world_root.add_child(chest)

	for person: Array in PEOPLE:
		var npc := Npc.new()
		npc.npc_id = person[0]
		npc.model_name = person[1]
		npc.title = person[2]
		var at: Vector2 = person[3]
		for village: Array in VILLAGE_SITES:
			if village[0] == person[0]:
				at += village[1]
		npc.position = Vector3(at.x, get_terrain_height(at.x, at.y), at.y)
		_world_root.add_child(npc)
	for site: Array in WAYPOINT_SITES:
		var stone := Waypoint.new()
		stone.waypoint_id = site[0]
		stone.title = site[1]
		var at: Vector2 = site[2]
		stone.position = Vector3(at.x, get_terrain_height(at.x, at.y), at.y)
		_world_root.add_child(stone)

	var han := Node3D.new()
	han.name = "HanOtagi"
	# Başkent: Han'ın kalesi
	Build.place(han, "kale", Vector3(0.0, get_terrain_height(0.0, -9.0), -9.0), 4.0)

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

	_campfire_light = OmniLight3D.new()
	_campfire_light.position = Vector3(0, 1.4, 9.5)
	_campfire_light.light_color = Color(0.95, 0.58, 0.25)
	_campfire_light.light_energy = 1.65
	_campfire_light.omni_range = 14.0
	han.add_child(_campfire_light)
	_world_root.add_child(han)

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
	for i: int in range(9):
		var a: float = (TAU / 9.0) * float(i) + 0.3
		var r: float = 33.0 + float(i % 3) * 4.0
		_place_prop(kanyon, "kaya_sutun", -188.0 + cos(a) * r, -12.0 + sin(a) * r, 0.8 + float(i % 4) * 0.2, a)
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
	_water_material = _make_water_shader_material()
	w.material_override = _water_material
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
	# Korkuluk dikmeleri ve döşeme kalasları (tek çizim)
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var parts: Array[Transform3D] = []
	for i: int in range(17):
		var z: float = 158.0 - 24.0 + i * 3.0
		parts.append(Transform3D(Basis.from_scale(Vector3(6.6, 0.08, 1.1)), Vector3(12.0, 0.39, z)))
		for side: float in [-3.1, 3.1]:
			parts.append(Transform3D(Basis.from_scale(Vector3(0.3, 1.3, 0.3)), Vector3(12.0 + side, 0.95, z)))
	for side: float in [-3.1, 3.1]:
		parts.append(Transform3D(Basis.from_scale(Vector3(0.18, 0.18, 48.0)), Vector3(12.0 + side, 1.5, 158.0)))
	var planks := MultiMesh.new()
	planks.transform_format = MultiMesh.TRANSFORM_3D
	planks.mesh = unit
	planks.instance_count = parts.size()
	for i: int in range(parts.size()):
		planks.set_instance_transform(i, parts[i])
	var deck := MultiMeshInstance3D.new()
	deck.multimesh = planks
	var plank := _get_mat("plank", Color(0.95, 0.82, 0.66), Color(0, 0, 0), 0.0, "res://assets/textures/wood_color.jpg")
	plank.uv1_triplanar = true
	plank.uv1_scale = Vector3.ONE * 0.45
	deck.material_override = plank
	bridge.add_child(deck)
	river.add_child(bridge)
	var fishing_spot := FishingSpot.new()
	fishing_spot.name = "BalikNoktasi"
	var fish_x: float = -28.0
	var fish_z: float = 158.0 + sin(fish_x * 0.015) * 14.0 + 24.0
	fishing_spot.position = Vector3(fish_x, get_terrain_height(fish_x, fish_z), fish_z)
	river.add_child(fishing_spot)
	_world_root.add_child(river)


func _mesh_of(model: String) -> Mesh:
	var inst: Node3D = _prop(model)
	var mesh: Mesh = (inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	inst.free()
	return mesh


func _clear_spot(x: float, z: float, margin: float) -> bool:
	if get_road_distance(x, z) < 5.0 or get_terrain_height(x, z) < -0.7:
		return false
	for oba: Dictionary in OBA_DATA:
		if Vector2(x, z).distance_to(oba["pos"]) < margin:
			return false
	for site: Array in CASTLE_SITES:
		if Vector2(x, z).distance_to(site[1]) < float(site[2]) + 9.0:
			return false
	for village: Array in VILLAGE_SITES:
		if Vector2(x, z).distance_to(village[1]) < 34.0:
			return false
	for spot: Vector2 in CHEST_SPOTS:
		if Vector2(x, z).distance_to(spot) < 4.0:
			return false
	return true


func _add_multimesh(mesh: Mesh, items: Array[Transform3D], center: Vector3, list: Array[MultiMeshInstance3D], material: Material = null, shadows: bool = false) -> void:
	if items.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i: int in range(items.size()):
		var t: Transform3D = items[i]
		t.origin -= center
		mm.set_instance_transform(i, t)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.position = center
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_root.add_child(node)
	list.append(node)


func _scatter(rng: RandomNumberGenerator, origin: Vector2, size: float, count: int, min_s: float, max_s: float, margin: float) -> Array[Transform3D]:
	var items: Array[Transform3D] = []
	for i: int in range(count):
		var x: float = origin.x + rng.randf() * size
		var z: float = origin.y + rng.randf() * size
		var k: float = rng.randf_range(min_s, max_s)
		var yaw: float = rng.randf() * TAU
		if _clear_spot(x, z, margin):
			items.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), Vector3(x, get_terrain_height(x, z) - 0.15, z)))
	return items


# Rüzgârda sallanan yaprak; kameranın dibine giren ağaç noktalı biçimde silinir
func _leaf_material() -> ShaderMaterial:
	if _leaf_shader == null:
		_leaf_shader = Shader.new()
		_leaf_shader.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform vec3 eye;
uniform float sway = 0.035;

varying float fade;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = TIME * 1.3 + root.x * 0.13 + root.z * 0.11;
	VERTEX.x += sin(phase) * sway * VERTEX.y * VERTEX.y;
	VERTEX.z += cos(phase * 0.8) * sway * 0.6 * VERTEX.y * VERTEX.y;
	fade = smoothstep(5.0, 13.0, distance(at.xz, eye.xz));
}

void fragment() {
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (fade < 1.0 && dither > fade * 0.85 + 0.12) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _leaf_shader
	_leaf_materials.append(mat)
	return mat


func _build_chunked_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	_leaf_materials.clear()
	var leaf: ShaderMaterial = _leaf_material()
	var meshes: Dictionary = {}
	for n: String in ["cam_a", "cam_b", "mese", "hus", "cali"]:
		meshes[n] = [_mesh_of(n), _mesh_of(n + "_uzak")]
	var rock: Mesh = _mesh_of("kaya")
	var cells: int = int(480.0 / TREE_CELL)
	for cz: int in range(cells):
		for cx: int in range(cells):
			var o := Vector2(-240.0 + cx * TREE_CELL, -240.0 + cz * TREE_CELL)
			var c := Vector3(o.x + TREE_CELL * 0.5, 0.0, o.y + TREE_CELL * 0.5)
			# [tür, adet, en küçük, en büyük boy]
			var mix: Array = [["hus", 3, 5.0, 8.0], ["cali", 5, 0.9, 1.8]]
			if o.x >= 60.0:
				mix = [["cam_a", 11, 6.0, 10.5], ["cam_b", 9, 6.0, 11.0], ["mese", 4, 5.0, 8.0]]
			elif o.y >= 60.0 and o.x > -120.0:
				mix = [["hus", 6, 5.0, 8.0], ["mese", 2, 4.5, 6.5], ["cali", 8, 0.9, 1.8]]
			elif o.x < -120.0:
				mix = [["cali", 4, 0.7, 1.3]]
			for entry: Array in mix:
				var items: Array[Transform3D] = _scatter(rng, o, TREE_CELL, entry[1], entry[2], entry[3], 26.0)
				_add_multimesh(meshes[entry[0]][0], items, c, _near_trees, leaf, true)
				_add_multimesh(meshes[entry[0]][1], items, c, _far_trees, leaf)
			_add_multimesh(rock, _scatter(rng, o, TREE_CELL, 5, 2.5, 8.0, 22.0), c, _rocks)


func _build_grass() -> void:
	var side: int = GRID_RES + 1
	var size: int = 320
	var height_img := Image.create_empty(size, size, false, Image.FORMAT_RGBAH)
	var color_img := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	var splat_img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var texel: float = WORLD_SIZE / float(size)
	for py: int in range(size):
		for px: int in range(size):
			var x: float = -HALF_WORLD + (px + 0.5) * texel
			var z: float = -HALF_WORLD + (py + 0.5) * texel
			# Arazi ağıyla aynı üçgenlerden yükseklik al ki otlar havada kalmasın
			var fx: float = (x + HALF_WORLD) / WORLD_SIZE * GRID_RES
			var fz: float = (z + HALF_WORLD) / WORLD_SIZE * GRID_RES
			var ix: int = clampi(int(fx), 0, GRID_RES - 1)
			var iz: int = clampi(int(fz), 0, GRID_RES - 1)
			var u: float = fx - ix
			var v: float = fz - iz
			var i0: int = iz * side + ix
			var h: float
			if u + v <= 1.0:
				h = _heights[i0] + (_heights[i0 + 1] - _heights[i0]) * u + (_heights[i0 + side] - _heights[i0]) * v
			else:
				h = _heights[i0 + side + 1] + (_heights[i0 + side] - _heights[i0 + side + 1]) * (1.0 - u) + (_heights[i0 + 1] - _heights[i0 + side + 1]) * (1.0 - v)
			var mask: float = clampf((get_road_distance(x, z) - 3.0) / 3.0, 0.0, 1.0)
			if (is_river_zone(x, z) and h < -0.5) or h > 14.0:
				mask = 0.0
			if x < -150.0 and absf(z + 12.0) < 60.0:
				mask *= 0.35
			for village: Array in VILLAGE_SITES:
				mask *= clampf((Vector2(x, z).distance_to(village[1]) - 17.0) / 10.0, 0.0, 1.0)
			for site: Array in CASTLE_SITES:
				if Vector2(x, z).distance_to(site[1]) < float(site[2]) + 2.0:
					mask *= 0.3
			var splat: Color = _splat(x, z, h)
			splat_img.set_pixel(px, py, splat)
			mask *= 1.0 - maxf(splat.g, splat.b)
			height_img.set_pixel(px, py, Color(h, mask, 0.0, 1.0))
			color_img.set_pixel(px, py, _ground_colors[i0])
	var height_tex := ImageTexture.create_from_image(height_img)
	_terrain_material.set_shader_parameter("splat_tex", ImageTexture.create_from_image(splat_img))
	_water_material.set_shader_parameter("height_tex", height_tex)
	var tuft: Mesh = _mesh_of("ot")
	_grass = GrassField.new()
	_grass.name = "OtAlani"
	_world_root.add_child(_grass)
	_grass.setup(tuft, height_tex, ImageTexture.create_from_image(color_img))


# Boş düzlükleri kıran süsler: çiçek öbeği, taş-yaprak kümesi, yol kenarı fener taşları
func _build_decor() -> void:
	_decor.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var cell: float = 80.0
	var posts: Dictionary = {}
	var side: float = 1.0
	for seg: Array in ROAD_SEGMENTS:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var dir: Vector2 = (b - a).normalized()
		var d: float = 28.0
		while d < a.distance_to(b) - 20.0:
			side = -side
			var p: Vector2 = a + dir * d + Vector2(-dir.y, dir.x) * side * 4.6
			d += 26.0
			if not _clear_decor(p, 3.5) or is_river_zone(p.x, p.y):
				continue
			var key := Vector2i(floori((p.x + 240.0) / cell), floori((p.y + 240.0) / cell))
			if not posts.has(key):
				posts[key] = [] as Array[Transform3D]
			var yaw: float = atan2(dir.x, dir.y) + (PI if side > 0.0 else 0.0)
			(posts[key] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, get_terrain_height(p.x, p.y) - 0.05, p.y)))
	var cells: int = int(480.0 / cell)
	for cz: int in range(cells):
		for cx: int in range(cells):
			var o := Vector2(-240.0 + cx * cell, -240.0 + cz * cell)
			var c := Vector3(o.x + cell * 0.5, 0.0, o.y + cell * 0.5)
			# [model, küme sayısı, kümedeki adet, en küçük, en büyük]
			for entry: Array in [["cicek", 13, 4, 1.0, 1.6], ["tas_ot", 11, 1, 0.8, 1.6]]:
				var items: Array[Transform3D] = []
				for i: int in range(entry[1]):
					var seed_at: Vector2 = o + Vector2(rng.randf(), rng.randf()) * cell
					for j: int in range(entry[2]):
						var p: Vector2 = seed_at + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
						var k: float = rng.randf_range(entry[3], entry[4])
						var yaw: float = rng.randf() * TAU
						if _clear_decor(p, 5.0):
							items.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), Vector3(p.x, get_terrain_height(p.x, p.y) - 0.04, p.y)))
				# Karışık sıra: kalite düşünce seyreltme eşit dağılsın
				for i: int in range(items.size() - 1, 0, -1):
					var j: int = rng.randi_range(0, i)
					var keep: Transform3D = items[i]
					items[i] = items[j]
					items[j] = keep
				_add_multimesh(Build.mesh_of(entry[0]), items, c, _decor)
			var key := Vector2i(cx, cz)
			if posts.has(key):
				_add_multimesh(Build.mesh_of("yol_tasi"), posts[key], c, _decor)


func _clear_decor(p: Vector2, road: float) -> bool:
	if get_road_distance(p.x, p.y) < road - 0.6 or get_terrain_height(p.x, p.y) < -0.7:
		return false
	for village: Array in VILLAGE_SITES:
		if p.distance_to(village[1]) < 27.0:
			return false
	for site: Array in CASTLE_SITES:
		if p.distance_to(site[1]) < float(site[2]) + 3.0:
			return false
	for spot: Vector2 in CHEST_SPOTS:
		if p.distance_to(spot) < 2.5:
			return false
	return p.distance_to(Vector2(0.0, -165.0)) > 6.0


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
	PerfGuard.set_preset(_current_preset)


# FPS booster her basamak değişiminde burayı çağırır
func apply_quality(q: Dictionary) -> void:
	var near_end: float = q["near"]
	var far_end: float = q["far"]
	var half: float = TREE_CELL * 0.5
	for t: MultiMeshInstance3D in _near_trees:
		if is_instance_valid(t):
			t.visibility_range_end = near_end + half
	for t: MultiMeshInstance3D in _far_trees:
		if is_instance_valid(t):
			t.visibility_range_begin = near_end + half
			t.visibility_range_end = far_end
	for r: MultiMeshInstance3D in _rocks:
		if is_instance_valid(r):
			r.visibility_range_end = minf(far_end, 150.0)
	# Süsler: görüş ve yoğunluk kalite ayarını izler
	var dense: float = clampf(float(q["tufts"]) / 3200.0, 0.2, 1.0)
	for d: MultiMeshInstance3D in _decor:
		if is_instance_valid(d):
			d.visibility_range_end = 45.0 + near_end * 0.9
			var post: bool = d.multimesh.mesh == Build.mesh_of("yol_tasi")
			d.multimesh.visible_instance_count = -1 if post else int(d.multimesh.instance_count * dense)
	if _grass != null:
		if not is_equal_approx(_grass.area, q["grass_area"]):
			_grass.set_area(q["grass_area"])
		_grass.set_count(q["tufts"])
	if _sun != null:
		_sun.shadow_enabled = float(q["shadow"]) > 0.0
		if _sun.shadow_enabled:
			_sun.directional_shadow_max_distance = q["shadow"]
		# Gölge kapanınca renkler soluk patlamasın
		if _day != null:
			_day.boost = 1.0
			_day.apply()
	if _env != null:
		_env.fog_density = clampf(0.34 / far_end, 0.0014, 0.0042)
		# Parıltı yalnız Güzel ayarında
		_env.glow_enabled = q["msaa"]
		_env.glow_intensity = 0.5
		_env.glow_bloom = 0.05


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(22, 16, 30)
	cam.fov = 58.0
	cam.far = 420.0
	cam.look_at(Vector3(0, 2, 0), Vector3.UP)
	cam.current = true
	_world_root.add_child(cam)


func get_castle(id: String) -> Node3D:
	return _castles.get(id)


func capture_castle(id: String) -> void:
	if _castles.has(id):
		_castles[id].call("set_friendly")
