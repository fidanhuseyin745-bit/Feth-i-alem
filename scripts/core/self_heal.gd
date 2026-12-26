extends Node

## ÖTÜKEN: Kök Börü — Otomatik Hata Düzeltici Bekçi (Self-Heal Watchdog)
## Çalışma zamanında kamera, konum/düşme, ışık ve FPS sorunlarını otomatik onarır.

var _check_timer: float = 0.0
var _low_fps_streak: int = 0
var _fps_downgraded: bool = false


func _process(delta: float) -> void:
	_check_timer += delta
	if _check_timer < 1.0:
		return
	_check_timer = 0.0

	_ensure_camera()
	_ensure_player_safe()
	_check_fps_protection()


func _ensure_camera() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		if not players.is_empty():
			var found: Node = players[0].find_child("PlayerCamera", true, false)
			if found is Camera3D:
				(found as Camera3D).make_current()
				cam = found as Camera3D
	if cam != null:
		var worlds: Array[Node] = get_tree().get_nodes_in_group("world_bootstrap")
		if not worlds.is_empty() and worlds[0].has_method("get_terrain_height"):
			var cp: Vector3 = cam.global_position
			var min_y: float = float(worlds[0].call("get_terrain_height", cp.x, cp.z)) + 1.2
			if cp.y < min_y:
				cp.y = min_y
				cam.global_position = cp


func _ensure_player_safe() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty() or not (players[0] is Node3D):
		return
	var p := players[0] as Node3D
	var pos: Vector3 = p.global_position
	var out_of_bounds: bool = absf(pos.x) > 310.0 or absf(pos.z) > 310.0 or pos.y < -15.0
	if out_of_bounds:
		p.global_position = Vector3(0.0, 1.0, 16.0)
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO


func _check_fps_protection() -> void:
	if _fps_downgraded:
		return
	var fps: int = Engine.get_frames_per_second()
	if fps > 0 and fps < 30:
		_low_fps_streak += 1
		if _low_fps_streak >= 3:
			var worlds: Array[Node] = get_tree().get_nodes_in_group("world_bootstrap")
			if not worlds.is_empty() and worlds[0].has_method("apply_graphics_preset"):
				worlds[0].call("apply_graphics_preset", 0)
			_fps_downgraded = true
	else:
		_low_fps_streak = 0
