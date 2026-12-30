extends Node

## Gün döngüsü: sabah, öğle, gün batımı ve aydınlık bir gece.

const DAY_LENGTH: float = 480.0
# [an, güneş rengi, güneş gücü, ortam rengi, ufuk, tepe, güneş yüksekliği, ortam gücü, gecelik]
# Anime renkleri: sıcak turuncu ışık zeytin rengi zemini kahveye çevirdiği için güneş pembeye,
# gölgeler mavi-mora kayar. 0.72 ve 0.965 ara anları turuncu-mavi karışımının çamurlaşmasını önler.
const KEYS: Array[Array] = [
	[0.0, Color(1.0, 0.9, 0.8), 1.15, Color(0.64, 0.72, 1.0), Color(1.0, 0.8, 0.74), Color(0.22, 0.52, 0.95), -24.0, 0.7, 0.0],
	[0.22, Color(0.9, 0.98, 1.0), 1.2, Color(0.5, 0.78, 1.0), Color(0.66, 0.88, 1.0), Color(0.06, 0.4, 0.95), -52.0, 0.7, 0.0],
	[0.5, Color(0.95, 0.96, 0.94), 1.2, Color(0.54, 0.76, 1.0), Color(0.72, 0.88, 1.0), Color(0.09, 0.4, 0.9), -40.0, 0.7, 0.0],
	[0.66, Color(1.0, 0.76, 0.86), 1.1, Color(0.5, 0.66, 1.0), Color(1.0, 0.56, 0.42), Color(0.3, 0.3, 0.82), -18.0, 1.1, 0.0],
	[0.72, Color(0.76, 0.66, 1.0), 0.95, Color(0.48, 0.6, 1.0), Color(0.9, 0.44, 0.68), Color(0.16, 0.18, 0.62), -28.0, 1.05, 0.35],
	[0.78, Color(0.42, 0.68, 1.0), 0.85, Color(0.24, 0.56, 1.0), Color(0.2, 0.42, 0.8), Color(0.03, 0.08, 0.34), -46.0, 1.15, 1.0],
	[0.93, Color(0.42, 0.68, 1.0), 0.85, Color(0.24, 0.56, 1.0), Color(0.2, 0.42, 0.8), Color(0.03, 0.08, 0.34), -46.0, 1.15, 1.0],
	[0.965, Color(0.92, 0.72, 0.9), 0.95, Color(0.52, 0.62, 1.0), Color(0.92, 0.56, 0.72), Color(0.18, 0.28, 0.72), -30.0, 0.95, 0.35],
	[1.0, Color(1.0, 0.9, 0.8), 1.15, Color(0.64, 0.72, 1.0), Color(1.0, 0.8, 0.74), Color(0.22, 0.52, 0.95), -24.0, 0.7, 0.0],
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
	env.ambient_light_energy = lerpf(a[7], b[7], f)
	var horizon: Color = (a[4] as Color).lerp(b[4], f)
	env.fog_light_color = horizon
	sky_material.set_shader_parameter("horizon", horizon)
	sky_material.set_shader_parameter("zenith", (a[5] as Color).lerp(b[5], f))
	sky_material.set_shader_parameter("night", lerpf(a[8], b[8], f))
