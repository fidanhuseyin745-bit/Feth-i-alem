extends Node3D

## Açık arazide dolaşan haydut grupları; temizlenince bir süre sonra geri gelir.

const EnemyScript = preload("res://scripts/combat/enemy_ai.gd")
const RESPAWN: float = 120.0
# [merkez, düşman türleri]
const GROUPS: Array[Array] = [
	[Vector2(62, 24), [0, 0]], [Vector2(-72, 42), [0, 2]], [Vector2(-66, -70), [2, 2, 2]], [Vector2(92, -96), [0, 0, 2]],
	[Vector2(82, 86), [0, 3]], [Vector2(-60, 112), [2, 0]], [Vector2(-120, -40), [0, 0, 0]], [Vector2(40, -140), [3, 2]],
]

var _alive: Array[Array] = []
var _cooldown: Array[float] = []
var _tick: float = 0.0


func _ready() -> void:
	add_to_group("wild")
	for i: int in range(GROUPS.size()):
		_alive.append([])
		_cooldown.append(0.0)


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.5:
		return
	for i: int in range(_cooldown.size()):
		_cooldown[i] = maxf(0.0, _cooldown[i] - _tick)
	_tick = 0.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var world: Node = get_tree().get_first_node_in_group("world_bootstrap")
	if player == null or world == null:
		return
	var p := Vector2(player.global_position.x, player.global_position.z)
	for i: int in range(GROUPS.size()):
		var center: Vector2 = GROUPS[i][0]
		var d: float = p.distance_to(center)
		var group: Array = _alive[i]
		if not group.is_empty():
			var left: Array = group.filter(func(e: Variant) -> bool: return is_instance_valid(e) and (e as Node).is_in_group("enemies"))
			if left.is_empty():
				_cooldown[i] = RESPAWN
				group.clear()
			elif d > 95.0:
				_free_group(i)
		elif d < 48.0 and d > 14.0 and _cooldown[i] <= 0.0:
			var types: Array = GROUPS[i][1]
			for k: int in range(types.size()):
				var a: float = TAU * k / types.size()
				var at: Vector2 = center + Vector2(cos(a), sin(a)) * 3.0
				var enemy := CharacterBody3D.new()
				enemy.set_script(EnemyScript)
				enemy.set("enemy_type", types[k])
				enemy.position = Vector3(at.x, float(world.call("get_terrain_height", at.x, at.y)) + 0.6, at.y)
				add_child(enemy)
				group.append(enemy)


func _free_group(i: int) -> void:
	for e: Variant in _alive[i]:
		if is_instance_valid(e):
			(e as Node).remove_from_group("enemies")
			(e as Node).queue_free()
	_alive[i].clear()


func reset() -> void:
	for i: int in range(_alive.size()):
		_free_group(i)
