extends Node3D

## ÖTÜKEN: Kök Börü — Alp yoldaş: Mete Han'ı izler, yakındaki düşmana saldırır.

const FOLLOW_SPEED: float = 7.5
const ENGAGE_RADIUS: float = 14.0
const HIT_RANGE: float = 2.2
const HIT_DAMAGE: int = 9
const HIT_COOLDOWN: float = 1.2

@export var side: float = -1.0

var _player: CharacterBody3D
var _world: Node
var _focus: Node3D
var _cooldown: float = 0.0
var _weapon: Node3D


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	_world = get_tree().get_first_node_in_group("world_bootstrap")
	if _player != null:
		_player.connect("alp_rally_requested", func(target: Node3D, _pos: Vector3) -> void: _focus = target)
	_add_part(CylinderMesh.new(), Vector3(0.55, 0.6, 0.55), Vector3(0, 0.9, 0), Color(0.16, 0.34, 0.46))
	_add_part(SphereMesh.new(), Vector3(0.38, 0.38, 0.38), Vector3(0, 1.66, 0), Color(0.74, 0.57, 0.42))
	_add_part(CylinderMesh.new(), Vector3(0.42, 0.12, 0.42), Vector3(0, 1.9, 0), Color(0.62, 0.48, 0.25))
	_weapon = _add_part(BoxMesh.new(), Vector3(0.07, 1.3, 0.07), Vector3(0.45, 1.1, -0.2), Color(0.8, 0.82, 0.86))


func _add_part(mesh: PrimitiveMesh, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	if mesh is BoxMesh:
		(mesh as BoxMesh).size = Vector3.ONE
	elif mesh is CylinderMesh:
		(mesh as CylinderMesh).top_radius = 0.4
		(mesh as CylinderMesh).bottom_radius = 0.5
		(mesh as CylinderMesh).height = 1.0
		(mesh as CylinderMesh).radial_segments = 8
	else:
		(mesh as SphereMesh).radius = 0.5
		(mesh as SphereMesh).height = 1.0
		(mesh as SphereMesh).radial_segments = 8
		(mesh as SphereMesh).rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.scale = size
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	if _player == null:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_weapon.rotation.x = -1.2 if _cooldown > HIT_COOLDOWN - 0.25 else 0.0

	var target: Node3D = _pick_target()
	var goal: Vector3 = _player.global_position + Vector3(side * 2.6, 0.0, 1.8)
	var stop: float = 0.3
	if target != null:
		goal = target.global_position + Vector3(side * 0.6, 0.0, 0.0)
		stop = HIT_RANGE

	var to: Vector3 = goal - global_position
	to.y = 0.0
	if to.length() > 40.0:
		global_position = goal
	elif to.length() > stop:
		var speed: float = FOLLOW_SPEED * (2.0 if to.length() > 9.0 else 1.0)
		global_position += to.normalized() * minf(speed * delta, to.length())
		rotation.y = atan2(-to.x, -to.z)
	elif target != null and _cooldown <= 0.0:
		_cooldown = HIT_COOLDOWN
		target.call("take_damage", HIT_DAMAGE, Vector3.ZERO)

	if _world != null:
		var ground: float = float(_world.call("get_terrain_height", global_position.x, global_position.z))
		global_position.y = maxf(ground, _player.global_position.y - 1.0)


func _pick_target() -> Node3D:
	if _focus != null and is_instance_valid(_focus) and _focus.is_in_group("enemies") \
			and _player.global_position.distance_to(_focus.global_position) < ENGAGE_RADIUS * 1.6:
		return _focus
	var best: Node3D = null
	var best_d: float = ENGAGE_RADIUS
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var d: float = _player.global_position.distance_to((node as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = node as Node3D
	return best
