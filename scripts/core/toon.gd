extends RefCounted

## Anime tarzı gölgelendirme: iki tonlu ışık, kenar parlaması ve ince dış çizgi.

static var _shader: Shader
static var _outline_shader: Shader
static var _outline: ShaderMaterial


static func outline() -> ShaderMaterial:
	return _outline


static func material(albedo: Texture2D, tint: Color, lined: bool, dye: Color = Color(0, 0, 0, 0)) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 dye : source_color = vec4(0.0);

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.4) {
		discard;
	}
	// Kumaşı desenini koruyarak başka renge boyar
	float shade = sqrt(dot(tex.rgb, vec3(0.3, 0.55, 0.15)));
	ALBEDO = mix(tex.rgb, dye.rgb * (0.25 + shade * 1.3), dye.a) * tint.rgb;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = ALBEDO * 0.05 + vec3(0.55, 0.7, 1.0) * smoothstep(0.35, 0.6, rim) * 0.12;
	ROUGHNESS = 1.0;
}

void light() {
	float lit = smoothstep(-0.05, 0.1, dot(NORMAL, LIGHT)) * smoothstep(0.3, 0.7, ATTENUATION);
	DIFFUSE_LIGHT += mix(vec3(0.36, 0.32, 0.46), vec3(0.82), lit) * LIGHT_COLOR / PI;
}
"""
		_outline_shader = Shader.new()
		_outline_shader.code = """
shader_type spatial;
render_mode unshaded, cull_front;

uniform float width = 0.008;

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = vec3(0.05, 0.03, 0.06);
}
"""
		_outline = ShaderMaterial.new()
		_outline.shader = _outline_shader
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("albedo_tex", albedo)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("dye", dye)
	if lined:
		mat.next_pass = _outline
	return mat
