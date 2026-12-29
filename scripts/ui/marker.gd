extends Control

## Ekranda hedef işareti ve uzaklığı; hedef görüş dışındaysa kenarda kalır.

var _tick: float = 0.0
var _target := Vector3.INF


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_tick += delta
	if _tick > 0.5:
		_tick = 0.0
		_target = _find_target()
	queue_redraw()


func _find_target() -> Vector3:
	var world: Node = get_tree().get_first_node_in_group("world_bootstrap")
	var spot := Vector2.INF
	for npc: Node in get_tree().get_nodes_in_group("npcs"):
		if Progress.story_ready(str(npc.get("npc_id"))):
			var at: Vector3 = (npc as Node3D).global_position
			return at + Vector3(0.0, 3.4, 0.0)
	var manager: Node = get_tree().get_first_node_in_group("conquest")
	if manager != null:
		spot = manager.get("target_pos")
	if spot == Vector2.INF or world == null:
		return Vector3.INF
	return Vector3(spot.x, float(world.call("get_terrain_height", spot.x, spot.y)) + 5.0, spot.y)


func _draw() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if _target == Vector3.INF or cam == null or player == null:
		return
	var dist: float = Vector2(_target.x - player.global_position.x, _target.z - player.global_position.z).length()
	if dist < 10.0:
		return
	var view: Vector2 = get_viewport_rect().size
	var pos: Vector2 = cam.unproject_position(_target)
	var half: Vector2 = view * 0.5
	if cam.is_position_behind(_target):
		pos = half - (pos - half)
		pos.y = view.y
	var safe := Rect2(Vector2(330, 100), view - Vector2(560, 260))
	pos = pos.clamp(safe.position, safe.end)
	var gold := Color(1.0, 0.84, 0.3)
	var shape := PackedVector2Array([pos + Vector2(0, -13), pos + Vector2(10, 0), pos + Vector2(0, 13), pos + Vector2(-10, 0)])
	draw_colored_polygon(shape, gold)
	shape.append(shape[0])
	draw_polyline(shape, Color(0.2, 0.12, 0.02), 2.0, true)
	var font: Font = ThemeDB.fallback_font
	draw_string_outline(font, pos + Vector2(-40, 31), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 80, 14, 5, Color(0, 0, 0, 0.8))
	draw_string(font, pos + Vector2(-40, 31), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color.WHITE)
