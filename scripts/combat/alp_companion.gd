extends Node3D

## ÖTÜKEN: Kök Börü — Alp yoldaş: Mete Han'ı izler, yakındaki düşmana saldırır.

const CharModel = preload("res://scripts/core/char_model.gd")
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
var _model: CharModel


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	_world = get_tree().get_first_node_in_group("world_bootstrap")
	if _player != null:
		_player.connect("alp_rally_requested", func(target: Node3D, _pos: Vector3) -> void: _focus = target)
	_model = CharModel.new()
	add_child(_model)
	_model.setup("alp", 1.95, Color(0.5, 0.68, 0.86))


func _process(delta: float) -> void:
	if _player == null:
		return
	_cooldown = maxf(0.0, _cooldown - delta)

	var target: Node3D = _pick_target()
	var goal: Vector3 = _player.global_position + Vector3(side * 2.6, 0.0, 1.8)
	var stop: float = 0.3
	if target != null:
		goal = target.global_position + Vector3(side * 0.6, 0.0, 0.0)
		stop = HIT_RANGE

	var moving: bool = false
	var to: Vector3 = goal - global_position
	to.y = 0.0
	if to.length() > 40.0:
		global_position = goal
	elif to.length() > stop:
		moving = to.length() > 0.8
		var speed: float = FOLLOW_SPEED * (2.0 if to.length() > 9.0 else 1.0)
		global_position += to.normalized() * minf(speed * delta, to.length())
		rotation.y = atan2(-to.x, -to.z)
	elif target != null and _cooldown <= 0.0:
		_cooldown = HIT_COOLDOWN
		_model.act("1H_Melee_Attack_Chop", 0.5)
		target.call("take_damage", HIT_DAMAGE, Vector3.ZERO)

	_model.set_locomotion("Running_A" if moving else "Idle")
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
