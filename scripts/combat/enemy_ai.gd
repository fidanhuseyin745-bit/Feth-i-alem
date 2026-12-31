extends CharacterBody3D

## ÖTÜKEN: Kök Börü — Düşman Yapay Zekâsı
## Mesafe bazlı uyku / performans optimizasyonlu Bozkır Haydutu ve Tepegöz mini-boss.
## Harici .glb/.png/.wav kullanmadan çok parçalı low-poly şekiller,
## CPUParticles3D ve StandardMaterial3D ile oluşturulur.

enum EnemyType {
	BOZKIR_HAYDUDU,
	TEPEGOZ_BOSS,
	AKINCI,
	KOMUTAN
}

signal enemy_damaged(current_health: float, max_health: float)
signal enemy_defeated(enemy_type: EnemyType, xp_reward: int, gold_reward: int)
signal enemy_attacked(target: Node3D, damage: float)

const GRAVITY: float = 24.0
const CharModel = preload("res://scripts/core/char_model.gd")
const Fx = preload("res://scripts/core/fx.gd")
const Heroes = preload("res://scripts/player/heroes.gd")
const LootPickup = preload("res://scripts/world/loot_pickup.gd")
# EnemyType sırasıyla: model, boy, renk tonu
const LOOKS: Array[Array] = [
	["haydut", 2.0, Color(1.0, 0.78, 0.72)],
	["tepegoz", 4.2, Color(0.62, 0.78, 0.58)],
	["akinci", 1.8, Color(1.0, 0.9, 0.7)],
	["komutan", 2.7, Color(1.0, 0.62, 0.55)]
]

@export var enemy_type: EnemyType = EnemyType.BOZKIR_HAYDUDU
@export var sleep_distance: float = 42.0
@export var wake_distance: float = 34.0
@export var aggro_distance: float = 18.0

# Kale surları: içeriyle dışarı arasında kapıdan geçilir
var wall_center: Vector2 = Vector2.ZERO
var wall_radius: float = 0.0
var gate: Vector3 = Vector3.ZERO
var _mark: String = ""
var _mark_time: float = 0.0
var _mark_label: Label3D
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
var _slam_timer: float = 3.0
var _slam_windup: float = 0.0
var _slam_ring: MeshInstance3D
var _boss_attack_kind: int = 0
var _boss_attack_target: Vector3 = Vector3.ZERO
var _boss_warning: MeshInstance3D
var _attack_timer: float = 0.0
var _knockback_velocity: Vector3 = Vector3.ZERO
var _target_player: Node3D
var _game_data: Node
var _visual_root: Node3D
var _model: CharModel


func _ready() -> void:
	add_to_group("enemies")
	_configure_stats_for_type()
	_resolve_game_data()
	_build_collision_and_visuals()
	_find_player()


func _configure_stats_for_type() -> void:
	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		max_health = 600.0
		move_speed = 3.1
		attack_range = 3.6
		attack_damage = 26.0
		attack_cooldown = 1.8
		xp_reward = 140
		gold_reward = 95
		kut_reward = 20
	elif enemy_type == EnemyType.AKINCI:
		max_health = 45.0
		move_speed = 5.6
		attack_damage = 8.0
		attack_cooldown = 1.2
		xp_reward = 30
		gold_reward = 18
	elif enemy_type == EnemyType.KOMUTAN:
		max_health = 170.0
		move_speed = 3.6
		attack_range = 2.8
		attack_damage = 18.0
		attack_cooldown = 1.7
		xp_reward = 90
		gold_reward = 60
		kut_reward = 10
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
	var scale_factor: float = _size_factor()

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
	add_child(_visual_root)
	var look: Array = LOOKS[enemy_type]
	_model = CharModel.new()
	_visual_root.add_child(_model)
	_model.setup(look[0], look[1], look[2])


func _size_factor() -> float:
	match enemy_type:
		EnemyType.TEPEGOZ_BOSS:
			return 1.9
		EnemyType.KOMUTAN:
			return 1.4
		EnemyType.AKINCI:
			return 0.85
	return 1.0


func reach_bonus() -> float:
	return (_size_factor() - 1.0) if _size_factor() > 1.0 else 0.0


# Tepegöz öfkesi: canı yarıya inince sırayla üç uyarı halkalı saldırı yapar.
func _update_slam(delta: float, dist: float) -> bool:
	if enemy_type != EnemyType.TEPEGOZ_BOSS or health > max_health * 0.5:
		return false
	if _slam_windup > 0.0:
		_slam_windup -= delta
		if _slam_windup <= 0.0:
			_boss_warning.visible = false
			_resolve_boss_attack(dist)
		return true
	_slam_timer -= delta
	if _slam_timer > 0.0 or dist > 18.0:
		return false
	_slam_timer = 5.5
	_slam_windup = 1.35
	_boss_attack_kind = (_boss_attack_kind + 1) % 3
	var radius: float = [7.0, 4.2, 11.0][_boss_attack_kind]
	_boss_attack_target = global_position if _boss_attack_kind == 2 else _target_player.global_position
	if _boss_attack_kind == 0:
		_boss_attack_target = global_position
	_show_boss_warning(radius, _boss_attack_target)
	_model.act("1H_Melee_Attack_Chop", 1.3)
	return true


func _show_boss_warning(radius: float, at: Vector3) -> void:
	if _boss_warning == null:
		var disc := CylinderMesh.new()
		disc.top_radius = 1.0
		disc.bottom_radius = 1.0
		disc.height = 0.12
		disc.radial_segments = 32
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.15, 0.05, 0.3)
		# Yamaçta toprağın altında kalmasın
		mat.no_depth_test = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_boss_warning = MeshInstance3D.new()
		_boss_warning.mesh = disc
		_boss_warning.material_override = mat
		_boss_warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_boss_warning)
	var warning_at := at
	var world: Node = get_tree().get_first_node_in_group("world_bootstrap")
	if world != null:
		warning_at.y = float(world.call("get_terrain_height", at.x, at.z)) + 0.12
	else:
		warning_at.y = global_position.y + 0.12
	_boss_warning.position = to_local(warning_at)
	_boss_warning.scale = Vector3(radius, 1.0, radius)
	_boss_warning.visible = true


func _resolve_boss_attack(dist: float) -> void:
	var center: Vector3 = _boss_attack_target
	var radius: float = [7.0, 4.2, 11.0][_boss_attack_kind]
	var damage: float = [45.0, 34.0, 30.0][_boss_attack_kind]
	var delta_to_player: Vector3 = _target_player.global_position - center
	delta_to_player.y = 0.0
	var hit: bool = delta_to_player.length() <= radius
	if _boss_attack_kind == 2:
		hit = dist <= radius and dist >= 3.0
	Fx.shock_ring(get_parent(), center, radius, Color(1.0, 0.55, 0.2, 0.9))
	Fx.sparks(get_parent(), center + Vector3(0.0, 0.3, 0.0), Color(0.6, 0.4, 0.25), 24, 9.0)
	Sfx.play("toprak", 0.0, 0.05)
	if _target_player.has_method("add_camera_shake"):
		_target_player.call("add_camera_shake", 0.4)
	if hit and _target_player.has_method("take_damage"):
		var push: Vector3 = (_target_player.global_position - center).normalized()
		if push.length_squared() < 0.01:
			push = Vector3.FORWARD
		_target_player.call("take_damage", damage, push * 12.0)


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
		_model.set_locomotion("Idle")
		velocity.x = 0.0
		velocity.z = 0.0
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if _mark_time > 0.0:
		_mark_time -= delta
		if _mark_time <= 0.0:
			_set_mark("")

	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)

	_knockback_velocity = _knockback_velocity.move_toward(Vector3.ZERO, 16.0 * delta)

	if _update_slam(delta, dist):
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	if dist <= aggro_distance and not bool(_target_player.get("is_dead")):
		var to_player: Vector3 = _target_player.global_position - global_position
		to_player.y = 0.0
		var dir: Vector3 = to_player.normalized()
		var through_gate: bool = false
		if wall_radius > 0.0:
			var me_in: bool = Vector2(global_position.x, global_position.z).distance_to(wall_center) < wall_radius
			var foe: Vector3 = _target_player.global_position
			if me_in != (Vector2(foe.x, foe.z).distance_to(wall_center) < wall_radius):
				var to_gate := Vector3(gate.x - global_position.x, 0.0, gate.z - global_position.z)
				# Kapıya varınca öte yana geç
				if to_gate.length() < 2.5:
					to_gate = (gate - Vector3(wall_center.x, gate.y, wall_center.y)) * (1.0 if me_in else -1.0)
					to_gate.y = 0.0
				dir = to_gate.normalized()
				through_gate = true
		if dir.length_squared() > 0.01:
			var target_yaw: float = atan2(-dir.x, -dir.z)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, minf(1.0, 8.0 * delta))

		if through_gate or dist > attack_range:
			velocity.x = dir.x * move_speed + _knockback_velocity.x
			velocity.z = dir.z * move_speed + _knockback_velocity.z
		else:
			velocity.x = _knockback_velocity.x
			velocity.z = _knockback_velocity.z
			_try_melee_attack()
	else:
		velocity.x = _knockback_velocity.x
		velocity.z = _knockback_velocity.z

	_model.set_locomotion("Running_A" if Vector2(velocity.x, velocity.z).length() > 1.0 else "Idle")
	move_and_slide()


func _try_melee_attack() -> void:
	if _attack_timer > 0.0 or _target_player == null:
		return
	_attack_timer = attack_cooldown
	_model.act("1H_Melee_Attack_Chop", 0.6)
	var push_dir: Vector3 = (_target_player.global_position - global_position).normalized()
	if _target_player.has_method("take_damage"):
		_target_player.call("take_damage", attack_damage, push_dir * (7.5 if enemy_type == EnemyType.TEPEGOZ_BOSS else 4.0))
	enemy_attacked.emit(_target_player, attack_damage)


func _set_mark(element: String) -> void:
	_mark = element
	_mark_time = 6.0 if element != "" else 0.0
	if _mark_label == null:
		_mark_label = Label3D.new()
		_mark_label.text = "●"
		_mark_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_mark_label.font_size = 72
		_mark_label.outline_size = 14
		_mark_label.pixel_size = 0.008
		_mark_label.position.y = 2.3 * _size_factor() + 0.3
		add_child(_mark_label)
	_mark_label.visible = element != ""
	if element != "":
		_mark_label.modulate = Heroes.COLORS[element]


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO, element: String = "") -> void:
	if _is_dead:
		return
	var reaction: String = ""
	if element != "":
		if _mark != "" and _mark != element:
			reaction = Heroes.reaction(_mark, element)
			amount *= Heroes.REACTION_BONUS
			_set_mark("")
		else:
			_set_mark(element)
	_is_sleeping = false
	health = maxf(0.0, health - amount)
	var kb_scale: float = 0.45 if enemy_type == EnemyType.TEPEGOZ_BOSS else 1.0
	_knockback_velocity += knockback * kb_scale
	_model.flash()
	var chest: Vector3 = global_position + Vector3(0.0, 1.2 * _size_factor(), 0.0)
	Fx.damage_number(get_parent(), chest + Vector3(0.0, 0.8, 0.0), int(amount))
	if reaction != "":
		Fx.floating_text(get_parent(), chest + Vector3(0.0, 1.6, 0.0), reaction, Heroes.COLORS[element])
		Fx.shock_ring(get_parent(), global_position, 3.0, Heroes.COLORS[element])
	Fx.sparks(get_parent(), chest, Color(1.0, 0.75, 0.3), 8)
	Sfx.play("vurus", -5.0, 0.15)
	if enemy_type != EnemyType.TEPEGOZ_BOSS and amount >= 15.0:
		_model.act("Hit_A", 0.3)
	enemy_damaged.emit(health, max_health)

	if health <= 0.0:
		_die()


func _spawn_death_particles() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var fx := CPUParticles3D.new()
	fx.name = "SoulDispersionFX"
	fx.emitting = true
	fx.one_shot = true
	fx.explosiveness = 0.85
	fx.amount = 26 if enemy_type == EnemyType.TEPEGOZ_BOSS else 16
	fx.lifetime = 0.95
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fx.emission_sphere_radius = 0.65
	fx.direction = Vector3(0.0, 1.0, 0.0)
	fx.spread = 65.0
	fx.initial_velocity_min = 2.5
	fx.initial_velocity_max = 6.0
	fx.gravity = Vector3(0.0, 1.2, 0.0)
	fx.scale_amount_min = 0.08
	fx.scale_amount_max = 0.22
	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	fx.mesh = dot
	fx.material_override = _make_material(Color(0.55, 0.86, 1.0), 0.25, 0.0, Color(0.38, 0.78, 1.0), 2.8)
	parent_node.add_child(fx)
	fx.global_position = global_position + Vector3(0.0, 1.2, 0.0)
	fx.finished.connect(fx.queue_free)


func _drop_loot() -> void:
	var roll: float = randf()
	var kind: String = ""
	var amount: int = 0
	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		if roll < 0.65:
			kind = "gold"
			amount = randi_range(35, 65)
		elif roll < 0.9:
			kind = "food"
			amount = 2
	elif roll < 0.3:
		kind = "gold"
		amount = randi_range(8, 24)
	elif roll < 0.48:
		kind = "food"
		amount = 1
	if kind == "":
		return
	var pickup := LootPickup.new()
	pickup.loot_kind = kind
	pickup.amount = amount
	var drop_at: Vector3 = global_position
	var world: Node = get_tree().get_first_node_in_group("world_bootstrap")
	if world != null:
		drop_at.y = float(world.call("get_terrain_height", drop_at.x, drop_at.z))
	else:
		drop_at.y = maxf(0.0, drop_at.y - 0.6)
	get_parent().add_child(pickup)
	pickup.global_position = drop_at


func _die() -> void:
	if _is_dead:
		return
	_is_dead = true
	remove_from_group("enemies")
	Progress.add_stat("kill")
	Progress.add_xp(xp_reward)
	if _mark_label != null:
		_mark_label.visible = false
	_spawn_death_particles()

	if _game_data != null:
		if _game_data.has_method("add_akkilic_spirit_xp"):
			_game_data.call("add_akkilic_spirit_xp", xp_reward)
		if _game_data.has_method("add_resource"):
			_game_data.call("add_resource", 0, gold_reward)
			_game_data.call("add_resource", 4, kut_reward)
	_drop_loot()

	enemy_defeated.emit(enemy_type, xp_reward, gold_reward)
	# Yere yığılsın, sonra kaybolsun
	collision_layer = 0
	collision_mask = 0
	_model.hold("Death_A")
	Sfx.play("olum", -6.0, 0.15)
	if _slam_ring != null:
		_slam_ring.visible = false
	if _boss_warning != null:
		_boss_warning.visible = false
	get_tree().create_timer(1.6).timeout.connect(queue_free)
