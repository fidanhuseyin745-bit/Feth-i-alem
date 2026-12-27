extends CharacterBody3D

const CharacterVisual = preload("res://scripts/common/character_visual.gd")
var visual: CharacterVisual = null

## ÖTÜKEN: Kök Börü — Düşman Yapay Zekâsı
## Mesafe bazlı uyku / performans optimizasyonlu Bozkır Haydutu ve Tepegöz mini-boss.
## Harici .glb/.png/.wav kullanmadan çok parçalı low-poly şekiller,
## CPUParticles3D ve StandardMaterial3D ile oluşturulur.

enum EnemyType {
	BOZKIR_HAYDUDU,
	TEPEGOZ_BOSS
}

signal enemy_damaged(current_health: float, max_health: float)
signal enemy_defeated(enemy_type: EnemyType, xp_reward: int, gold_reward: int)
signal enemy_attacked(target: Node3D, damage: float)

const GRAVITY: float = 24.0
const HIT_FLASH_DURATION: float = 0.14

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
var _hit_flash_timer: float = 0.0
var _knockback_velocity: Vector3 = Vector3.ZERO
var _target_player: Node3D
var _game_data: Node
var _visual_root: Node3D
var _body_material: StandardMaterial3D
var _base_albedo: Color = Color(0.32, 0.24, 0.20)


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
		_base_albedo = Color(0.36, 0.32, 0.30)
	else:
		max_health = 60.0
		move_speed = 4.2
		attack_range = 2.4
		attack_damage = 12.0
		attack_cooldown = 1.4
		xp_reward = 35
		gold_reward = 20
		kut_reward = 4
		_base_albedo = Color(0.34, 0.24, 0.19)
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


func _try_load_enemy_glb(path: String, target_height: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not (inst is Node3D):
		return null
	var root := inst as Node3D
	_optimize_glb_node(root)
	var bounds := AABB()
	var has_any: bool = false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var aabb: AABB = (cur as MeshInstance3D).get_aabb()
			if not has_any:
				bounds = aabb
				has_any = true
			else:
				bounds = bounds.merge(aabb)
		for child: Node in cur.get_children():
			stack.append(child)
	if has_any and bounds.size.y > 0.01:
		var s: float = target_height / bounds.size.y
		root.scale = Vector3.ONE * s
		root.position.y = -bounds.position.y * s
	return root


func _optimize_glb_node(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for surf: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(surf)
				if mat is StandardMaterial3D:
					var sm := mat.duplicate() as StandardMaterial3D
					sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					sm.roughness = 0.90
					mi.set_surface_override_material(surf, sm)
	for child: Node in node.get_children():
		_optimize_glb_node(child)


func _build_collision_and_visuals() -> void:
	var scale_factor: float = 1.9 if enemy_type == EnemyType.TEPEGOZ_BOSS else 1.0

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

	# enemy.glb blok modeli yerine asagidaki prosedurel anime toon dusman kullanilir

	_body_material = _make_material(_base_albedo, 0.90, 0.06)
	var armor_mat := _make_material(Color(0.22, 0.21, 0.24), 0.55, 0.58)
	var cloak_mat := _make_material(Color(0.28, 0.14, 0.12), 0.94, 0.0)
	var weapon_mat := _make_material(Color(0.46, 0.44, 0.48), 0.42, 0.72)

	var horn_mat := _make_material(Color(0.78, 0.72, 0.58), 0.75, 0.0)
	var e_leg_mesh := CapsuleMesh.new()
	e_leg_mesh.radius = 0.115 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.095
	e_leg_mesh.height = 0.68
	e_leg_mesh.radial_segments = 8; e_leg_mesh.rings = 3
	for side: float in [-1.0, 1.0]:
		var e_leg := MeshInstance3D.new()
		e_leg.mesh = e_leg_mesh
		e_leg.position = Vector3(side * (0.20 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.15), 0.40, 0.0)
		e_leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e_leg.material_override = armor_mat
		_visual_root.add_child(e_leg)

	var torso_mesh := CylinderMesh.new()
	torso_mesh.top_radius = 0.42 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.30
	torso_mesh.bottom_radius = 0.32 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.24
	torso_mesh.height = 0.88
	torso_mesh.radial_segments = 10
	var torso := MeshInstance3D.new()
	torso.mesh = torso_mesh
	torso.position = Vector3(0.0, 1.10, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torso.material_override = _body_material
	_visual_root.add_child(torso)

	var belt_mesh := CylinderMesh.new()
	belt_mesh.top_radius = 0.34 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.26
	belt_mesh.bottom_radius = 0.35 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.27
	belt_mesh.height = 0.15
	belt_mesh.radial_segments = 10
	var belt := MeshInstance3D.new()
	belt.mesh = belt_mesh
	belt.position = Vector3(0.0, 0.72, 0.0)
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	belt.material_override = armor_mat
	_visual_root.add_child(belt)

	var e_arm_mesh := CapsuleMesh.new()
	e_arm_mesh.radius = 0.105 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.075
	e_arm_mesh.height = 0.64
	e_arm_mesh.radial_segments = 8; e_arm_mesh.rings = 3
	for side: float in [-1.0, 1.0]:
		var e_arm := MeshInstance3D.new()
		e_arm.mesh = e_arm_mesh
		e_arm.position = Vector3(side * (0.48 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.38), 1.14, 0.0)
		e_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e_arm.material_override = _body_material
		_visual_root.add_child(e_arm)

		var pauldron_mesh := SphereMesh.new()
		pauldron_mesh.radius = 0.25 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.15
		pauldron_mesh.height = 0.30 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.20
		pauldron_mesh.radial_segments = 8; pauldron_mesh.rings = 4
		var pauldron := MeshInstance3D.new()
		pauldron.mesh = pauldron_mesh
		pauldron.position = Vector3(side * (0.46 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.36), 1.46, 0.0)
		pauldron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pauldron.material_override = armor_mat
		_visual_root.add_child(pauldron)

	var cloak_mesh := BoxMesh.new()
	cloak_mesh.size = Vector3(0.64, 1.02, 0.06)
	var cloak := MeshInstance3D.new()
	cloak.mesh = cloak_mesh
	cloak.position = Vector3(0.0, 1.02, 0.30)
	cloak.rotation_degrees = Vector3(10.0, 0.0, 0.0)
	cloak.material_override = cloak_mat
	_visual_root.add_child(cloak)

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.29 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.20
	head_mesh.height = 0.56 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.42
	head_mesh.radial_segments = 10; head_mesh.rings = 6
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.74, 0.0)
	head.material_override = _body_material
	_visual_root.add_child(head)

	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		# Tepegoz: Tek parlayan iri goz, kalin kas, cift boynuz ve disler
		var eye_mat := _make_material(Color(1.0, 0.22, 0.10), 0.22, 0.0, Color(1.0, 0.18, 0.06), 2.4)
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.115; eye_mesh.height = 0.20; eye_mesh.radial_segments = 8; eye_mesh.rings = 4
		var eye := MeshInstance3D.new()
		eye.name = "TepegozEye"
		eye.mesh = eye_mesh
		eye.position = Vector3(0.0, 1.80, -0.25)
		eye.material_override = eye_mat
		_visual_root.add_child(eye)

		var brow_mesh := BoxMesh.new()
		brow_mesh.size = Vector3(0.38, 0.08, 0.14)
		var brow := MeshInstance3D.new()
		brow.mesh = brow_mesh
		brow.position = Vector3(0.0, 1.92, -0.26)
		brow.material_override = armor_mat
		_visual_root.add_child(brow)

		for side: float in [-1.0, 1.0]:
			var horn_m := CylinderMesh.new()
			horn_m.top_radius = 0.015; horn_m.bottom_radius = 0.075; horn_m.height = 0.34; horn_m.radial_segments = 6
			var horn := MeshInstance3D.new()
			horn.mesh = horn_m
			horn.position = Vector3(side * 0.22, 2.04, 0.0)
			horn.rotation_degrees = Vector3(0.0, 0.0, -side * 28.0)
			horn.material_override = horn_mat
			_visual_root.add_child(horn)

			var tusk_m := CylinderMesh.new()
			tusk_m.top_radius = 0.008; tusk_m.bottom_radius = 0.032; tusk_m.height = 0.14; tusk_m.radial_segments = 5
			var tusk := MeshInstance3D.new()
			tusk.mesh = tusk_m
			tusk.position = Vector3(side * 0.10, 1.62, -0.24)
			tusk.rotation_degrees = Vector3(20.0, 0.0, 0.0)
			tusk.material_override = horn_mat
			_visual_root.add_child(tusk)
	else:
		# Bozkir Haydudu: Sivri migfer + burunluk
		var helm_mesh := CylinderMesh.new()
		helm_mesh.top_radius = 0.05; helm_mesh.bottom_radius = 0.22; helm_mesh.height = 0.26; helm_mesh.radial_segments = 8
		var helm := MeshInstance3D.new()
		helm.mesh = helm_mesh
		helm.position = Vector3(0.0, 1.94, 0.0)
		helm.material_override = armor_mat
		_visual_root.add_child(helm)

	var club_mesh := CylinderMesh.new()
	club_mesh.top_radius = 0.08; club_mesh.bottom_radius = 0.05; club_mesh.height = 1.24; club_mesh.radial_segments = 6
	var club := MeshInstance3D.new()
	club.mesh = club_mesh
	club.position = Vector3(0.56, 1.08, -0.32)
	club.rotation_degrees = Vector3(-20.0, 0.0, -12.0)
	club.material_override = weapon_mat
	_visual_root.add_child(club)

	var mace_head_mesh := SphereMesh.new()
	mace_head_mesh.radius = 0.26 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.14
	mace_head_mesh.height = 0.46 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.26
	mace_head_mesh.radial_segments = 6; mace_head_mesh.rings = 4
	var mace_head := MeshInstance3D.new()
	mace_head.mesh = mace_head_mesh
	mace_head.position = Vector3(0.0, 0.56, 0.0)
	mace_head.material_override = armor_mat
	club.add_child(mace_head)
	_apply_anime_toon(_visual_root)
	visual = CharacterVisual.new()
	_visual_root.add_child(visual)
	var model_path := "res://assets/models/bandit_rogue.glb"
	if enemy_type == EnemyType.TEPEGOZ_BOSS and ResourceLoader.exists("res://assets/models/tepegoz.glb"):
		model_path = "res://assets/models/tepegoz.glb"
	visual.setup(model_path, 1.8, _visual_root, 180.0, 0.0, ["Knife_Offhand", "1H_Crossbow", "2H_Crossbow", "Throwable"])



func _apply_anime_toon(root: Node3D) -> void:
	var outline_mat := StandardMaterial3D.new()
	outline_mat.albedo_color = Color(0.08, 0.05, 0.07)
	outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	outline_mat.grow = true
	outline_mat.grow_amount = 0.016

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mat := mi.material_override as StandardMaterial3D
			if mat != null:
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
				mat.rim_enabled = true
				mat.rim = 0.50
				mat.rim_tint = 0.30
				mat.next_pass = outline_mat
		for ch: Node in cur.get_children():
			stack.append(ch)

func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		if _hit_flash_timer == 0.0 and _body_material != null:
			_body_material.emission_enabled = false
			_body_material.albedo_color = _base_albedo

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
		if visual != null:
			visual.update_locomotion(0.0)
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
	if visual != null:
		visual.update_locomotion(Vector2(velocity.x, velocity.z).length())


func _try_melee_attack() -> void:
	if _attack_timer > 0.0 or _target_player == null:
		return
	_attack_timer = attack_cooldown
	if visual != null:
		visual.play_once("attack", 0.7)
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
	_trigger_hit_flash()
	if visual != null:
		visual.flash()
		visual.play_once("hit", 0.3)
	enemy_damaged.emit(health, max_health)

	if health <= 0.0:
		_die()


func _trigger_hit_flash() -> void:
	if _body_material == null:
		return
	_body_material.albedo_color = Color(1.0, 0.96, 0.92)
	_body_material.emission_enabled = true
	_body_material.emission = Color(1.0, 0.92, 0.80)
	_body_material.emission_energy_multiplier = 2.2
	_hit_flash_timer = HIT_FLASH_DURATION


func _spawn_death_particles() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var fx := CPUParticles3D.new()
	fx.name = "SoulDispersionFX"
	fx.global_position = global_position + Vector3(0.0, 1.2, 0.0)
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
	fx.finished.connect(fx.queue_free)


func _die() -> void:
	if _is_dead:
		return
	_is_dead = true
	remove_from_group("enemies")
	_spawn_death_particles()

	if _game_data != null:
		if _game_data.has_method("add_akkilic_spirit_xp"):
			_game_data.call("add_akkilic_spirit_xp", xp_reward)
		if _game_data.has_method("add_resource"):
			_game_data.call("add_resource", 0, gold_reward)
			_game_data.call("add_resource", 4, kut_reward)

	enemy_defeated.emit(enemy_type, xp_reward, gold_reward)
	if visual == null:
		queue_free()
		return
	collision_layer = 0
	collision_mask = 0
	visual.die()
	get_tree().create_timer(1.5).timeout.connect(queue_free)
