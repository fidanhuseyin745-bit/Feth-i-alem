extends Node

## Ses efektleri, müzik ve rüzgâr. Tüm sesler bu proje için sentezlendi (assets/ses).

const NAMES: Array[String] = ["savur", "vurus", "kalkan", "ok", "firtina", "yara", "olum", "toprak", "altin", "adim", "zafer"]
const SETTINGS_PATH: String = "user://ayar.cfg"

var music_enabled: bool = true
var sfx_enabled: bool = true
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _next: int = 0
var _rng := RandomNumberGenerator.new()
var _music_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer


func _ready() -> void:
	for n: String in NAMES:
		_streams[n] = load("res://assets/ses/%s.wav" % n)
	for i: int in range(10):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var legacy_muted: bool = bool(cfg.get_value("ses", "kapali", false))
		music_enabled = bool(cfg.get_value("ses", "muzik_acik", not legacy_muted))
		sfx_enabled = bool(cfg.get_value("ses", "efekt_acik", not legacy_muted))
	_music_player = _start_loop("muzik", -12.0)
	_wind_player = _start_loop("ruzgar", -16.0)


func _start_loop(n: String, volume: float) -> AudioStreamPlayer:
	var stream := load("res://assets/ses/%s.wav" % n) as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var p := AudioStreamPlayer.new()
	p.stream = stream
	add_child(p)
	p.volume_db = volume if (music_enabled if n == "muzik" else sfx_enabled) else -80.0
	p.play()
	return p


func play(n: String, volume: float = -4.0, pitch_spread: float = 0.08) -> void:
	if not sfx_enabled or not _streams.has(n):
		return
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[n]
	p.volume_db = volume
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_spread, pitch_spread)
	p.play()


func toggle_music() -> bool:
	music_enabled = not music_enabled
	_apply_loop_volumes()
	_save_settings()
	return music_enabled


func toggle_sfx() -> bool:
	sfx_enabled = not sfx_enabled
	_apply_loop_volumes()
	if not sfx_enabled:
		for player: AudioStreamPlayer in _pool:
			player.stop()
	_save_settings()
	return sfx_enabled


func _apply_loop_volumes() -> void:
	if _music_player != null:
		_music_player.volume_db = -12.0 if music_enabled else -80.0
	if _wind_player != null:
		_wind_player.volume_db = -16.0 if sfx_enabled else -80.0


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ses", "muzik_acik", music_enabled)
	cfg.set_value("ses", "efekt_acik", sfx_enabled)
	cfg.set_value("ses", "kapali", not music_enabled and not sfx_enabled)
	var err: Error = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_error("Ses ayarları kaydedilemedi: %s" % error_string(err))
