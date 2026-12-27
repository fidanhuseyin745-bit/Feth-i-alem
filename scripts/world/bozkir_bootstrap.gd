extends Node3D

## ÖTÜKEN: Kök Börü — 640x640m Tarihi Gerçekçi Low-Poly Bozkır Dünyası
## Godot 4.3+ / GLES3 (Compatibility) / Zero-Texture GLSL Shader + 8 Bölge + Yol Ağı
## Harici .glb/.png/.wav olmadan çalışır; res://assets/models/otag.glb varsa otomatik yükler.

const WORLD_SIZE: float = 640.0
const HALF_WORLD: float = 320.0
const GRID_RES: int = 128
const TERRAIN_CHUNKS: int = 8
const GRASS_CELL: float = 32.0
const TREE_CELL: float = 80.0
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
var _tree_chunks: Array[MultiMeshInstance3D] = []
var _campfire_sparks: CPUParticles3D
var _campfire_light: OmniLight3D
var _fire_flicker_time: float = 0.0
var _current_preset: int = 1
var _distance_factor: float = 1.0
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
	var n: float = _color_noise.get_noise_2d(x, z)
	var fine: float = _color_noise.get_noise_2d(x * 4.0 + 90.0, z * 4.0)
	# Bozkır: yeşilden saman sarısına yumuşak geçiş
	var col := Color(0.36, 0.47, 0.20).lerp(Color(0.66, 0.58, 0.28), clampf(n * 1.6 + 0.4, 0.0, 1.0))
	col = col.lerp(Color(0.36, 0.52, 0.24), clampf((x - 75.0) / 45.0, 0.0, 1.0))
	var canyon: float = clampf((85.0 - Vector2(x + 195.0, z + 12.0).length()) / 35.0, 0.0, 1.0)
	col = col.lerp(Color(0.70, 0.43, 0.27), canyon)
	col = col.lerp(Color(0.48, 0.45, 0.42), clampf((h - 9.0) / 6.0, 0.0, 1.0))
	col = col.lerp(Color(0.92, 0.93, 0.96), clampf((h - 18.0) / 5.0, 0.0, 1.0))
	if is_river_zone(x, z):
		col = col.lerp(Color(0.72, 0.63, 0.43), clampf((0.4 - h) / 1.2, 0.0, 1.0))
	var road: float = 1.0 - clampf((get_road_distance(x, z) - 2.5) / 3.5, 0.0, 1.0)
	col = col.lerp(Color(0.62, 0.47, 0.29), road * 0.9)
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
	_grass_chunks.clear()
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

uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;

varying vec2 ground_uv;

void vertex() {
	ground_uv = VERTEX.xz * 0.11;
}

void fragment() {
	// Renk köşelerden gelir; doku yalnızca ince ayrıntı ekler (tek örnekleme, mobilde ucuz)
	float detail = dot(texture(detail_tex, ground_uv).rgb, vec3(0.333));
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (0.72 + detail * 1.1);
	ROUGHNESS = 1.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("detail_tex", load("res://assets/textures/grass_color.jpg"))
	return mat


func _make_water_shader_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, blend_mix;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float wave = sin(world_pos.x * 0.45 + TIME * 1.3) * sin(world_pos.z * 0.6 - TIME);
	float glint = smoothstep(0.72, 0.95, sin(world_pos.x * 0.9 - TIME * 0.7) * sin(world_pos.z * 1.3 + TIME * 0.9));
	ALBEDO = mix(vec3(0.03, 0.17, 0.24), vec3(0.09, 0.38, 0.45), wave * 0.5 + 0.5) + vec3(glint * 0.35);
	ALPHA = 0.88;
	ROUGHNESS = 0.6;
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
	sky_mat.sky_top_color = Color(0.17, 0.40, 0.72)
	sky_mat.sky_horizon_color = Color(0.78, 0.84, 0.88)
	sky_mat.ground_bottom_color = Color(0.20, 0.18, 0.15)
	sky_mat.ground_horizon_color = Color(0.66, 0.68, 0.64)
	sky_mat.sun_angle_max = 20.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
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
	_sun.light_color = Color(1.0, 0.89, 0.68)
	_sun.light_energy = 1.2
	_sun.shadow_enabled = false
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 32.0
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

	var body := StaticBody3D.new()
	body.name = "BozkirArazi"
	_world_root.add_child(body)
	var mat := _make_terrain_shader_material()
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
			mi.material_override = mat
			body.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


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


func _build_yurt(pos: Vector3, scale_f: float, style: String) -> Node3D:
	var root: Node3D = _prop("yurt_" + style)
	root.position = Vector3(pos.x, get_terrain_height(pos.x, pos.z), pos.z)
	root.scale = Vector3.ONE * scale_f
	return root


func _prop(model: String) -> Node3D:
	var inst: Node3D = (load("res://assets/kk/%s.glb" % model) as PackedScene).instantiate()
	_disable_shadows_recursive(inst)
	_soften(inst)
	return inst


func _soften(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for i: int in range(mesh.get_surface_count()):
			var mat := mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null:
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 1.0
	for child: Node in node.get_children():
		_soften(child)


func _place_prop(parent: Node3D, model: String, x: float, z: float, scale_f: float, yaw: float = 0.0) -> void:
	var node: Node3D = _prop(model)
	node.position = Vector3(x, get_terrain_height(x, z), z)
	node.scale = Vector3.ONE * scale_f
	node.rotation.y = yaw
	for child: Node in node.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).visibility_range_end = 150.0
	parent.add_child(node)


# Obaları yaşatan eşyalar: fıçı, sandık, silahlık, hedef, çadır, sancak
func _dress_oba(parent: Node3D, center: Vector2, flag: String) -> void:
	_place_prop(parent, flag, center.x - 6.0, center.y + 5.0, 1.0)
	_place_prop(parent, flag, center.x + 6.0, center.y + 5.0, 1.0)
	_place_prop(parent, "silahlik", center.x - 7.5, center.y - 3.0, 4.0, 1.2)
	_place_prop(parent, "fici", center.x + 7.0, center.y - 2.0, 4.0)
	_place_prop(parent, "fici", center.x + 7.8, center.y - 0.8, 3.4)
	_place_prop(parent, "sandik", center.x + 6.4, center.y - 3.8, 4.0, 0.5)
	_place_prop(parent, "hedef", center.x - 6.0, center.y - 7.0, 4.0, 0.6)
	_place_prop(parent, "cadir", center.x + 2.0, center.y - 8.0, 5.0, 0.2)


func _build_all_obas_and_landmarks() -> void:
	# 1. Han Otağı (Merkez)
	var han := Node3D.new()
	han.name = "HanOtagi"
	han.add_child(_build_yurt(Vector3(0, 0, -3), 1.3, "han"))
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i) + 0.65
		han.add_child(_build_yurt(Vector3(cos(a) * 16.0, 0, sin(a) * 16.0), 0.8, "ak"))
	_dress_oba(han, Vector2(0, 4), "sancak_gok")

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

	var bozkurt := Node3D.new()
	bozkurt.name = "BozkurtObasi"
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i)
		bozkurt.add_child(_build_yurt(Vector3(-135 + cos(a) * 11, 0, -125 + sin(a) * 11), 0.85, "boz"))
	_dress_oba(bozkurt, Vector2(-135, -125), "sancak_gok")
	_world_root.add_child(bozkurt)

	var akca := Node3D.new()
	akca.name = "AkcaKervanObasi"
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i)
		akca.add_child(_build_yurt(Vector3(128 + cos(a) * 12, 0, 122 + sin(a) * 12), 0.82, "ak"))
	_dress_oba(akca, Vector2(128, 122), "sancak_gok")
	_world_root.add_child(akca)

	var kizilkir := Node3D.new()
	kizilkir.name = "KizilkirHaydutObasi"
	for i: int in range(4):
		var a: float = (TAU / 4.0) * float(i)
		kizilkir.add_child(_build_yurt(Vector3(-145 + cos(a) * 12, 0, 100 + sin(a) * 12), 0.8, "kara"))
	_dress_oba(kizilkir, Vector2(-145, 100), "sancak_al")
	_world_root.add_child(kizilkir)

	# Doğu ormanı gözetleme kuleleri
	var kuleler := Node3D.new()
	kuleler.name = "Kuleler"
	_place_prop(kuleler, "kule", 186.0, -52.0, 9.0)
	_place_prop(kuleler, "kule", 160.0, -56.0, 7.0)
	_place_prop(kuleler, "cadir", 181.0, -34.0, 5.5, -0.8)
	_place_prop(kuleler, "sancak_al", 165.0, -33.0, 1.0)
	_world_root.add_child(kuleler)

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
		var r: float = 17.0 + float(i % 3) * 4.0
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
	return true


func _add_multimesh(mesh: Mesh, items: Array[Transform3D], center: Vector3, range_end: float, list: Array[MultiMeshInstance3D]) -> void:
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
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = range_end
	node.set_meta("range", range_end)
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
			items.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), Vector3(x, get_terrain_height(x, z), z)))
	return items


func _build_chunked_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var grass: Mesh = _mesh_of("ot")
	var blade := grass.surface_get_material(0) as BaseMaterial3D
	blade.cull_mode = BaseMaterial3D.CULL_DISABLED
	blade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blade.albedo_color = Color(0.92, 0.95, 0.85)
	var cells: int = int(480.0 / GRASS_CELL)
	for cz: int in range(cells):
		for cx: int in range(cells):
			var o := Vector2(-240.0 + cx * GRASS_CELL, -240.0 + cz * GRASS_CELL)
			var items: Array[Transform3D] = _scatter(rng, o, GRASS_CELL, 70, 0.7, 1.4, 9.0)
			_add_multimesh(grass, items, Vector3(o.x + GRASS_CELL * 0.5, 0.0, o.y + GRASS_CELL * 0.5), 55.0, _grass_chunks)

	var tree_a: Mesh = _mesh_of("agac_a")
	var tree_b: Mesh = _mesh_of("agac_b")
	var rock: Mesh = _mesh_of("kaya")
	# Sıcak çam yeşili; kameranın önüne giren ağaç noktalı biçimde silinir
	for mesh: Mesh in [tree_a, tree_b]:
		var leaf := mesh.surface_get_material(0) as BaseMaterial3D
		leaf.albedo_color = Color(0.82, 0.74, 0.46)
		leaf.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		leaf.distance_fade_min_distance = 8.0
		leaf.distance_fade_max_distance = 16.0
	cells = int(480.0 / TREE_CELL)
	for cz: int in range(cells):
		for cx: int in range(cells):
			var o := Vector2(-240.0 + cx * TREE_CELL, -240.0 + cz * TREE_CELL)
			var c := Vector3(o.x + TREE_CELL * 0.5, 0.0, o.y + TREE_CELL * 0.5)
			var forest: bool = o.x >= 80.0
			var count: int = 34 if forest else 4
			if o.x >= -120.0:
				_add_multimesh(tree_a, _scatter(rng, o, TREE_CELL, count, 5.0, 8.0, 26.0), c, 190.0, _tree_chunks)
				_add_multimesh(tree_b, _scatter(rng, o, TREE_CELL, count, 5.0, 8.0, 26.0), c, 190.0, _tree_chunks)
			_add_multimesh(rock, _scatter(rng, o, TREE_CELL, 9, 2.5, 9.0, 22.0), c, 150.0, _tree_chunks)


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
	if _sun != null:
		_sun.shadow_enabled = false
	PerfGuard.set_preset(_current_preset)


# FPS dengeleyici de buradan görüş mesafesini kısar
func set_distance_factor(factor: float) -> void:
	_distance_factor = factor
	var grass_base: float = [40.0, 55.0, 70.0][_current_preset]
	var tree_base: float = [140.0, 190.0, 240.0][_current_preset]
	for g: MultiMeshInstance3D in _grass_chunks:
		if is_instance_valid(g):
			g.visibility_range_end = grass_base * factor
	for t: MultiMeshInstance3D in _tree_chunks:
		if is_instance_valid(t):
			t.visibility_range_end = tree_base * factor


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(22, 16, 30)
	cam.fov = 58.0
	cam.far = 420.0
	cam.look_at(Vector3(0, 2, 0), Vector3.UP)
	cam.current = true
	_world_root.add_child(cam)
