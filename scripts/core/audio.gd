extends Node

## Ses efektleri, müzik ve rüzgâr. Tüm sesler bu proje için sentezlendi (assets/ses).

const NAMES: Array[String] = ["savur", "vurus", "kalkan", "ok", "firtina", "yara", "olum", "toprak", "altin", "adim", "zafer"]
const SETTINGS_PATH: String = "user://ayar.cfg"

var muted: bool = false
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for n: String in NAMES:
		_streams[n] = load("res://assets/ses/%s.wav" % n)
	for i: int in range(10):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_start_loop("muzik", -12.0)
	_start_loop("ruzgar", -16.0)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		muted = bool(cfg.get_value("ses", "kapali", false))
	AudioServer.set_bus_mute(0, muted)


func _start_loop(n: String, volume: float) -> void:
	var stream := load("res://assets/ses/%s.wav" % n) as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume
	add_child(p)
	p.play()


func play(n: String, volume: float = -4.0, pitch_spread: float = 0.08) -> void:
	if muted or not _streams.has(n):
		return
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[n]
	p.volume_db = volume
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_spread, pitch_spread)
	p.play()


func toggle_mute() -> bool:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	var cfg := ConfigFile.new()
	cfg.set_value("ses", "kapali", muted)
	cfg.save(SETTINGS_PATH)
	return muted
