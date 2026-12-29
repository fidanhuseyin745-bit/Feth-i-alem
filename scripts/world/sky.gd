extends Node

## Gün döngüsü: sabah, öğle, gün batımı ve aydınlık bir gece.

const DAY_LENGTH: float = 480.0
# [an, güneş rengi, güneş gücü, ortam rengi, ufuk, tepe, güneş yüksekliği]
const KEYS: Array[Array] = [
	[0.0, Color(1.0, 0.82, 0.62), 1.05, Color(0.66, 0.66, 0.86), Color(0.95, 0.78, 0.66), Color(0.24, 0.42, 0.72), -24.0],
	[0.22, Color(1.0, 0.95, 0.84), 1.2, Color(0.62, 0.72, 0.9), Color(0.72, 0.85, 0.95), Color(0.1, 0.36, 0.76), -52.0],
	[0.5, Color(1.0, 0.92, 0.76), 1.2, Color(0.62, 0.70, 0.86), Color(0.74, 0.82, 0.88), Color(0.13, 0.34, 0.66), -40.0],
	[0.66, Color(1.0, 0.68, 0.46), 1.15, Color(0.82, 0.68, 0.82), Color(1.0, 0.58, 0.38), Color(0.24, 0.22, 0.52), -16.0],
	[0.78, Color(0.45, 0.6, 1.0), 0.6, Color(0.34, 0.46, 0.95), Color(0.2, 0.26, 0.46), Color(0.03, 0.06, 0.18), -46.0],
	[0.93, Color(0.45, 0.6, 1.0), 0.6, Color(0.34, 0.46, 0.95), Color(0.2, 0.26, 0.46), Color(0.03, 0.06, 0.18), -46.0],
	[1.0, Color(1.0, 0.82, 0.62), 1.05, Color(0.66, 0.66, 0.86), Color(0.95, 0.78, 0.66), Color(0.24, 0.42, 0.72), -24.0],
]

var time: float = 0.2 * DAY_LENGTH
var sun: DirectionalLight3D
var env: Environment
var sky_material: ShaderMaterial
var boost: float = 1.0
var _tick: float = 1.0


func _process(delta: float) -> void:
	time = fmod(time + delta, DAY_LENGTH)
	_tick += delta
	if _tick >= 0.5:
		_tick = 0.0
		apply()


func apply() -> void:
	var t: float = time / DAY_LENGTH
	var i: int = 0
	while i < KEYS.size() - 2 and t > float(KEYS[i + 1][0]):
		i += 1
	var a: Array = KEYS[i]
	var b: Array = KEYS[i + 1]
	var f: float = clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	sun.light_color = (a[1] as Color).lerp(b[1], f)
	sun.light_energy = lerpf(a[2], b[2], f) * boost
	sun.rotation_degrees.x = lerpf(a[6], b[6], f)
	env.ambient_light_color = (a[3] as Color).lerp(b[3], f)
	var horizon: Color = (a[4] as Color).lerp(b[4], f)
	env.fog_light_color = horizon
	sky_material.set_shader_parameter("horizon", horizon)
	sky_material.set_shader_parameter("zenith", (a[5] as Color).lerp(b[5], f))
	sky_material.set_shader_parameter("night", clampf((-(a[2] as float) + 1.0) * (1.0 - f) * 2.5 + (-(b[2] as float) + 1.0) * f * 2.5, 0.0, 1.0))
