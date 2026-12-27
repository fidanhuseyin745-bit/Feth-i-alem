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
var _slam_timer: float = 3.0
var _slam_windup: float = 0.0
var _slam_ring: MeshInstance3D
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
		max_health = 600.0
		move_speed = 3.1
		attack_range = 3.6
		attack_damage = 26.0
		attack_cooldown = 1.8
		xp_reward = 140
		gold_reward = 95
		kut_reward = 20
		_base_albedo = Color(0.36, 0.32, 0.30)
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
		_base_albedo = Color(0.40, 0.14, 0.12)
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
	_visual_root.scale = Vector3.ONE * scale_factor
	add_child(_visual_root)

	if enemy_type != EnemyType.TEPEGOZ_BOSS:
		if enemy_type == EnemyType.KOMUTAN:
			_add_crest()
		var glb_enemy: Node3D = _try_load_enemy_glb("res://assets/models/enemy.glb", 1.85)
		if glb_enemy != null:
			_visual_root.add_child(glb_enemy)
			return

	_body_material = _make_material(_base_albedo, 0.90, 0.06)
	var armor_mat := _make_material(Color(0.22, 0.21, 0.24), 0.55, 0.58)
	var cloak_mat := _make_material(Color(0.28, 0.14, 0.12), 0.94, 0.0)
	var weapon_mat := _make_material(Color(0.46, 0.44, 0.48), 0.42, 0.72)

	# Gövde
	var torso_mesh := CylinderMesh.new()
	torso_mesh.top_radius = 0.38 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.34
	torso_mesh.bottom_radius = 0.44 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.40
	torso_mesh.height = 1.18
	torso_mesh.radial_segments = 10
	var torso := MeshInstance3D.new()
	torso.mesh = torso_mesh
	torso.position = Vector3(0.0, 0.95, 0.0)
	torso.material_override = _body_material
	_visual_root.add_child(torso)

	# Kemer / kuşak
	var belt_mesh := CylinderMesh.new()
	belt_mesh.top_radius = 0.45
	belt_mesh.bottom_radius = 0.45
	belt_mesh.height = 0.16
	belt_mesh.radial_segments = 10
	var belt := MeshInstance3D.new()
	belt.mesh = belt_mesh
	belt.position = Vector3(0.0, 0.65, 0.0)
	belt.material_override = armor_mat
	_visual_root.add_child(belt)

	# Omuz zırhı (Tepegöz için iri, haydut için hafif)
	for side: float in [-1.0, 1.0]:
		var pauldron_mesh := SphereMesh.new()
		pauldron_mesh.radius = 0.26 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.16
		pauldron_mesh.height = 0.32 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.22
		pauldron_mesh.radial_segments = 8
		pauldron_mesh.rings = 4
		var pauldron := MeshInstance3D.new()
		pauldron.mesh = pauldron_mesh
		pauldron.position = Vector3(side * (0.48 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.38), 1.40, 0.0)
		pauldron.material_override = armor_mat
		_visual_root.add_child(pauldron)

	# Sırt pelerini
	var cloak_mesh := BoxMesh.new()
	cloak_mesh.size = Vector3(0.68, 1.05, 0.07)
	var cloak := MeshInstance3D.new()
	cloak.mesh = cloak_mesh
	cloak.position = Vector3(0.0, 0.96, 0.36)
	cloak.rotation_degrees = Vector3(10.0, 0.0, 0.0)
	cloak.material_override = cloak_mat
	_visual_root.add_child(cloak)

	# Baş
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.30 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.25
	head_mesh.height = 0.60 if enemy_type == EnemyType.TEPEGOZ_BOSS else 0.50
	head_mesh.radial_segments = 8
	head_mesh.rings = 5
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.76, 0.0)
	head.material_override = _body_material
	_visual_root.add_child(head)

	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		# Tepegöz için tek parlayan göz ve kaş çıkıntısı
		var eye_mat := _make_material(Color(1.0, 0.24, 0.12), 0.25, 0.0, Color(1.0, 0.20, 0.08), 3.0)
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.12
		eye_mesh.height = 0.22
		eye_mesh.radial_segments = 8
		eye_mesh.rings = 4
		var eye := MeshInstance3D.new()
		eye.name = "TepegozEye"
		eye.mesh = eye_mesh
		eye.position = Vector3(0.0, 1.82, -0.25)
		eye.material_override = eye_mat
		_visual_root.add_child(eye)

		var brow_mesh := BoxMesh.new()
		brow_mesh.size = Vector3(0.36, 0.08, 0.14)
		var brow := MeshInstance3D.new()
		brow.mesh = brow_mesh
		brow.position = Vector3(0.0, 1.94, -0.26)
		brow.material_override = armor_mat
		_visual_root.add_child(brow)
	else:
		# Haydut miğferi
		var helm_mesh := CylinderMesh.new()
		helm_mesh.top_radius = 0.06
		helm_mesh.bottom_radius = 0.26
		helm_mesh.height = 0.28
		helm_mesh.radial_segments = 8
		var helm := MeshInstance3D.new()
		helm.mesh = helm_mesh
		helm.position = Vector3(0.0, 1.98, 0.0)
		helm.material_override = armor_mat
		_visual_root.add_child(helm)

	# Silah (büyük gürz veya balta)
	var club_mesh := BoxMesh.new()
	club_mesh.size = Vector3(0.20, 1.25, 0.20)
	var club := MeshInstance3D.new()
	club.mesh = club_mesh
	club.position = Vector3(0.58, 1.05, -0.32)
	club.rotation_degrees = Vector3(-20.0, 0.0, -12.0)
	club.material_override = weapon_mat
	_visual_root.add_child(club)

	if enemy_type == EnemyType.TEPEGOZ_BOSS:
		var mace_head_mesh := SphereMesh.new()
		mace_head_mesh.radius = 0.28
		mace_head_mesh.height = 0.52
		mace_head_mesh.radial_segments = 6
		mace_head_mesh.rings = 4
		var mace_head := MeshInstance3D.new()
		mace_head.mesh = mace_head_mesh
		mace_head.position = Vector3(0.0, 0.58, 0.0)
		mace_head.material_override = armor_mat
		club.add_child(mace_head)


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


func _add_crest() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.14, 0.45, 0.5)
	var crest := MeshInstance3D.new()
	crest.mesh = box
	crest.position = Vector3(0.0, 2.15, 0.0)
	crest.material_override = _make_material(Color(0.8, 0.12, 0.08), 0.9, 0.0, Color(0.6, 0.05, 0.02), 1.0)
	_visual_root.add_child(crest)


# Tepegöz öfkesi: canı yarıya inince uyarı halkası çizip yeri döver
func _update_slam(delta: float, dist: float) -> bool:
	if enemy_type != EnemyType.TEPEGOZ_BOSS or health > max_health * 0.5:
		return false
	if _slam_windup > 0.0:
		_slam_windup -= delta
		if _slam_windup <= 0.0:
			_slam_ring.visible = false
			if dist <= 7.0 and _target_player.has_method("take_damage"):
				var push: Vector3 = (_target_player.global_position - global_position).normalized()
				_target_player.call("take_damage", 45.0, push * 12.0)
		return true
	_slam_timer -= delta
	if _slam_timer > 0.0 or dist > 9.0:
		return false
	_slam_timer = 6.0
	_slam_windup = 1.2
	if _slam_ring == null:
		var disc := CylinderMesh.new()
		disc.top_radius = 7.0
		disc.bottom_radius = 7.0
		disc.height = 0.1
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.15, 0.05, 0.4)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_slam_ring = MeshInstance3D.new()
		_slam_ring.mesh = disc
		_slam_ring.material_override = mat
		_slam_ring.position = Vector3(0.0, 0.3, 0.0)
		add_child(_slam_ring)
	_slam_ring.visible = true
	return true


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
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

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
	_trigger_hit_flash()
	if _body_material == null:
		var tween := create_tween()
		_visual_root.scale = Vector3.ONE * _size_factor() * 1.15
		tween.tween_property(_visual_root, "scale", Vector3.ONE * _size_factor(), HIT_FLASH_DURATION)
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
	queue_free()
