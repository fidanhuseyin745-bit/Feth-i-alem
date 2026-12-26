extends CharacterBody3D

## ÖTÜKEN: Kök Börü — Düşman Yapay Zekâsı
## Mesafe bazlı uyku / performans optimizasyonlu Bozkır Haydutu ve Tepegöz mini-boss.
## Harici .glb/.png/.wav kullanmadan temel 3D şekiller ve StandardMaterial3D ile oluşur.

enum EnemyType {
	BOZKIR_HAYDUDU,
	TEPEGOZ_BOSS
}

signal enemy_damaged(current_health: float, max_health: float)
signal enemy_defeated(enemy_type: EnemyType, xp_reward: int, gold_reward: int)
signal enemy_attacked(target: Node3D, damage: float)

const GRAVITY: float = 24.0

@export var enemy_type: EnemyType = EnemyType.BOZKIR_HAYDUDU
@export var sleep_distance: float = 42.0
@export var wake_distance: float = 34.0
@export var aggro_distance: float = 18.0
@export var game_data_node_path: NodePath = NodePath("/root/GameData")

var max_health: float = 60.0
var health: float = 60.0
var move_speed: float = 4.2
var attack_range: float = 2.4
var attack_damage: float = 12.0
var attack_cooldown: float = 1.4
var xp_reward: int = 35
var gold_reward: int = 20
var kut_reward: int = 4

var _is_sleeping: bool = false
var _is_dead: bool = false
var _attack_timer: float = 0.0
var _knockback_velocity: Vector3 = Vector3.ZERO
var _target_player: Node3D
var _game_data: Node
var _visual_root: Node3D
var _body_material: StandardMaterial3D


func _ready() -> void:
	add_to_group("enemies")
	_configure_stats_for_type()
	_resolve_game_data()
	_build_collision_and_visuals()
	_find_player()


func _configure_stats_for_type() -> void:
	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		max_health = 260.0
		move_speed = 3.1
		attack_range = 3.6
		attack_damage = 26.0
		attack_cooldown = 1.8
		xp_reward = 140
		gold_reward = 95
		kut_reward = 20
	else:
		max_health = 60.0
		move_speed = 4.2
		attack_range = 2.4
		attack_damage = 12.0
		attack_cooldown = 1.4
		xp_reward = 35
		gold_reward = 20
		kut_reward = 4
	health = max_health


func _resolve_game_data() -> void:
	if has_node(game_data_node_path):
		_game_data = get_node(game_data_node_path)
	elif get_tree().root.has_node("GameData"):
		_game_data = get_tree().root.get_node("GameData")


func _find_player() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Node3D:
		_target_player = players[0] as Node3D


func _make_material(albedo: Color, roughness: float = 0.88, metallic: float = 0.05, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


func _build_collision_and_visuals() -> void:
	var scale_factor: float = 1.85 if enemy_type == EnemyType.TEPEGOZ_BOSS else 1.0

	if not has_node("CollisionShape3D"):
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.45 * scale_factor
		capsule.height = 1.8 * scale_factor
		col.shape = capsule
		col.position = Vector3(0.0, 0.9 * scale_factor, 0.0)
		add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "EnemyModel"
	_visual_root.scale = Vector3.ONE * scale_factor
	add_child(_visual_root)

	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		_body_material = _make_material(Color(0.38, 0.34, 0.32), 0.92, 0.05)
	else:
		_body_material = _make_material(Color(0.32, 0.24, 0.20), 0.9, 0.05)

	var weapon_mat := _make_material(Color(0.42, 0.40, 0.44), 0.45, 0.7)

	# Gövde
	var torso_mesh := CylinderMesh.new()
	torso_mesh.top_radius = 0.36
	torso_mesh.bottom_radius = 0.42
	torso_mesh.height = 1.15
	torso_mesh.radial_segments = 8
	var torso := MeshInstance3D.new()
	torso.mesh = torso_mesh
	torso.position = Vector3(0.0, 0.95, 0.0)
	torso.material_override = _body_material
	_visual_root.add_child(torso)

	# Baş
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.28
	head_mesh.height = 0.56
	head_mesh.radial_segments = 8
	head_mesh.rings = 5
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.75, 0.0)
	head.material_override = _body_material
	_visual_root.add_child(head)

	# Tepegöz için tek parlayan göz
	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		var eye_mat := _make_material(Color(1.0, 0.25, 0.12), 0.3, 0.0, Color(1.0, 0.22, 0.10), 2.5)
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.11
		eye_mesh.height = 0.22
		eye_mesh.radial_segments = 6
		eye_mesh.rings = 4
		var eye := MeshInstance3D.new()
		eye.name = "TepegozEye"
		eye.mesh = eye_mesh
		eye.position = Vector3(0.0, 1.80, -0.24)
		eye.material_override = eye_mat
		_visual_root.add_child(eye)

	# Silah (topuz / balta)
	var club_mesh := BoxMesh.new()
	club_mesh.size = Vector3(0.18, 1.1, 0.18)
	var club := MeshInstance3D.new()
	club.mesh = club_mesh
	club.position = Vector3(0.55, 1.05, -0.3)
	club.rotation_degrees = Vector3(-20.0, 0.0, -12.0)
	club.material_override = weapon_mat
	_visual_root.add_child(club)


func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	if _target_player == null or not is_instance_valid(_target_player):
		_find_player()
		return

	var dist: float = global_position.distance_to(_target_player.global_position)
	if _is_sleeping:
		if dist <= wake_distance:
			_is_sleeping = false
		else:
			return
	elif dist >= sleep_distance:
		_is_sleeping = true
		velocity.x = 0.0
		velocity.z = 0.0
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)

	_knockback_velocity = _knockback_velocity.move_toward(Vector3.ZERO, 16.0 * delta)

	if dist <= aggro_distance:
		var to_player: Vector3 = _target_player.global_position - global_position
		to_player.y = 0.0
		var dir: Vector3 = to_player.normalized()
		if dir.length_squared() > 0.01:
			var target_yaw: float = atan2(-dir.x, -dir.z)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, minf(1.0, 8.0 * delta))

		if dist > attack_range:
			velocity.x = dir.x * move_speed + _knockback_velocity.x
			velocity.z = dir.z * move_speed + _knockback_velocity.z
		else:
			velocity.x = _knockback_velocity.x
			velocity.z = _knockback_velocity.z
			_try_melee_attack()
	else:
		velocity.x = _knockback_velocity.x
		velocity.z = _knockback_velocity.z

	move_and_slide()


func _try_melee_attack() -> void:
	if _attack_timer > 0.0 or _target_player == null:
		return
	_attack_timer = attack_cooldown
	var push_dir: Vector3 = (_target_player.global_position - global_position).normalized()
	if _target_player.has_method("take_damage"):
		_target_player.call("take_damage", attack_damage, push_dir * (7.5 if enemy_type == EnemyType.TEPEGOZ_BOSS else 4.0))
	enemy_attacked.emit(_target_player, attack_damage)


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO) -> void:
	if _is_dead:
		return
	_is_sleeping = false
	health = maxf(0.0, health - amount)
	var kb_scale: float = 0.45 if enemy_type == EnemyType.TEPEGOZ_BOSS else 1.0
	_knockback_velocity += knockback * kb_scale
	enemy_damaged.emit(health, max_health)

	if health <= 0.0:
		_die()


func _die() -> void:
	if _is_dead:
		return
	_is_dead = true
	remove_from_group("enemies")

	if _game_data != null:
		if _game_data.has_method("add_akkilic_spirit_xp"):
			_game_data.call("add_akkilic_spirit_xp", xp_reward)
		if _game_data.has_method("add_resource"):
			_game_data.call("add_resource", 0, gold_reward)
			_game_data.call("add_resource", 4, kut_reward)

	enemy_defeated.emit(enemy_type, xp_reward, gold_reward)
	queue_free()
