extends MultiMeshInstance3D

## Kamerayla taşınan sık ot alanı. Binlerce öbek TEK çizim çağrısıyla gider:
## kameranın baktığı yönde kalan kareye sarılır, yüksekliğini ve rengini araziden okur.

const MAX_TUFTS: int = 5000

var area: float = 56.0
var _material: ShaderMaterial


func setup(tuft: Mesh, height_tex: Texture2D, color_tex: Texture2D) -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D color_tex : filter_linear, repeat_disable;
uniform vec2 focus;
uniform float area = 56.0;

varying vec3 tint;

void vertex() {
	vec2 base = INSTANCE_CUSTOM.xy;
	vec2 p = mod(base - focus + area * 0.5, vec2(area)) - area * 0.5 + focus;
	vec2 uv = (p + 320.0) / 640.0;
	vec2 ground = texture(height_tex, uv).rg;
	float edge = 1.0 - smoothstep(area * 0.36, area * 0.5, distance(p, focus));
	float size = INSTANCE_CUSTOM.w * ground.g * edge;
	float a = INSTANCE_CUSTOM.z;
	float top = VERTEX.y;
	vec3 v = VERTEX * size;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz;
	float gust = sin(TIME * 1.7 + p.x * 0.21 + p.y * 0.17) + 0.4 * sin(TIME * 3.3 + p.x * 0.6);
	v.x += gust * 0.13 * top * size;
	VERTEX = v + vec3(p.x, ground.r - 0.03, p.y);
	tint = pow(texture(color_tex, uv).rgb, vec3(2.2)) * mix(0.8, 1.75, clamp(top * 1.8, 0.0, 1.0));
	// Seyrek çiçekler
	if (fract(a * 37.0) > 0.965 && top > 0.3) {
		tint = fract(a * 91.0) > 0.5 ? vec3(0.9, 0.65, 0.08) : vec3(0.75, 0.75, 0.9);
	}
}

void fragment() {
	ALBEDO = tint;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
"""
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("height_tex", height_tex)
	_material.set_shader_parameter("color_tex", color_tex)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = tuft
	mm.instance_count = MAX_TUFTS
	multimesh = mm
	# Öbekler gölgelendiricide taşındığı için görünürlük kutusu tüm dünyayı kapsar
	custom_aabb = AABB(Vector3(-320, -30, -320), Vector3(640, 90, 640))
	set_area(area)


func set_area(side: float) -> void:
	area = side
	_material.set_shader_parameter("area", side)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i: int in range(MAX_TUFTS):
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(rng.randf() * side, rng.randf() * side, rng.randf() * TAU, rng.randf_range(0.65, 1.35)))


func set_count(count: int) -> void:
	multimesh.visible_instance_count = clampi(count, 0, MAX_TUFTS)


func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var forward: Vector3 = -cam.global_transform.basis.z
	var ahead: Vector2 = Vector2(forward.x, forward.z).normalized() * area * 0.3
	_material.set_shader_parameter("focus", Vector2(cam.global_position.x, cam.global_position.z) + ahead)
