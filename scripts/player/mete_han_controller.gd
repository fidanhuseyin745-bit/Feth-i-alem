extends CharacterBody3D

## ÖTÜKEN: Kök Börü — Mete Han 3D Oyuncu Kontrolcüsü
## Godot 4.3+ / Statik tipli GDScript / Multi-touch + klavye uyumlu
## Harici .glb/.png/.wav kullanmadan çok parçalı low-poly şekiller,
## CPUParticles3D ve StandardMaterial3D ile oluşturulur.

signal stats_changed(health: float, max_health: float, stamina: float, max_stamina: float, kut: int)
signal mount_state_changed(is_mounted: bool)
signal akkilic_attack_performed(combo_step: int, damage: int)
signal block_state_changed(is_blocking: bool)
signal islikli_ok_fired(target: Node3D, origin: Vector3, direction: Vector3)
signal yada_storm_activated(center: Vector3, radius: float, damage: int)
signal alp_rally_requested(target_enemy: Node3D, alert_position: Vector3)
signal player_defeated

const GRAVITY: float = 24.0
const FOOT_SPEED: float = 6.8
const MOUNTED_SPEED: float = 13.5
const FOOT_TURN_SPEED: float = 10.0
const MOUNTED_TURN_SPEED: float = 5.2

const AKKILIC_COMBO_MAX: int = 3
const AKKILIC_COOLDOWN: float = 0.42
const AKKILIC_COMBO_RESET_TIME: float = 1.25
const AKKILIC_RANGE: float = 3.2
const BLOCK_DAMAGE_MULTIPLIER: float = 0.35

const ISLIKLI_OK_COOLDOWN: float = 0.9
const ISLIKLI_OK_RANGE: float = 28.0
const YADA_STORM_COOLDOWN: float = 8.0
const YADA_STORM_RADIUS: float = 10.0
const YADA_STORM_BASE_DAMAGE: int = 35

const MAX_STAMINA_REGEN: float = 18.0
const STAMINA_COST_ATTACK: float = 12.0
const STAMINA_COST_BLOCK_PER_SEC: float = 8.0
const STAMINA_COST_ARROW: float = 6.0

@export var max_health: float = 120.0
@export var max_stamina: float = 100.0
@export var camera_distance: float = 8.5
@export var camera_height: float = 3.8
@export var game_data_node_path: NodePath = NodePath("/root/GameData")

var health: float = 120.0
var stamina: float = 100.0
var kut: int = 50
var is_mounted: bool = false
var is_blocking: bool = false
var is_dead: bool = false

var _key_block_held: bool = false
var _invulnerable_timer: float = 0.0
var _since_hit: float = 99.0

var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _arrow_cooldown_timer: float = 0.0
var _yada_cooldown_timer: float = 0.0
var _slash_fx_timer: float = 0.0
var _shake_intensity: float = 0.0
var _cape_sway_time: float = 0.0

var _camera_yaw: float = 0.0
var _camera_pitch: float = -0.32
var _move_touch_vector: Vector2 = Vector2.ZERO

var _visual_root: Node3D
var _tulpar_root: Node3D
var _shield_mesh: MeshInstance3D
var _sword_mesh: MeshInstance3D
var _slash_arc: MeshInstance3D
var _cape_mesh: MeshInstance3D
var _left_leg: MeshInstance3D
var _right_leg: MeshInstance3D
var _left_arm: MeshInstance3D
var _right_arm: MeshInstance3D
var _walk_time: float = 0.0
var _dust_particles: CPUParticles3D
var _storm_particles: CPUParticles3D
var _camera_pivot: Node3D
var _camera: Camera3D
var _game_data: Node


func _ready() -> void:
	add_to_group("player")
	health = max_health
	stamina = max_stamina
	_resolve_game_data()
	_build_camera_rig()
	_build_collision_and_visuals()
	_build_vfx()
	_sync_kut_from_game_data()
	if _game_data != null:
		_game_data.connect("resource_changed", _on_resource_changed)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)


func _resolve_game_data() -> void:
	if has_node(game_data_node_path):
		_game_data = get_node(game_data_node_path)
	elif get_tree().root.has_node("GameData"):
		_game_data = get_tree().root.get_node("GameData")


func _sync_kut_from_game_data() -> void:
	if _game_data != null and _game_data.has_method("get_resource"):
		kut = int(_game_data.call("get_resource", 4))


func _on_resource_changed(resource_type: int, new_value: int, _delta: int) -> void:
	if resource_type == 4:
		kut = new_value
		stats_changed.emit(health, max_health, stamina, max_stamina, kut)


func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)


func revive(at: Vector3) -> void:
	is_dead = false
	health = max_health
	stamina = max_stamina
	velocity = Vector3.ZERO
	global_position = at
	_invulnerable_timer = 2.0
	_visual_root.rotation.z = 0.0
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)


func _make_material(albedo: Color, roughness: float = 0.85, metallic: float = 0.05, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


func _try_load_glb(path: String, target_height: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not (inst is Node3D):
		return null
	var root := inst as Node3D
	_optimize_glb_materials(root)
	var bounds: AABB = _compute_aabb(root)
	if bounds.size.y > 0.01:
		var s: float = target_height / bounds.size.y
		root.scale = Vector3.ONE * s
		root.position.y = -bounds.position.y * s
	return root


func _optimize_glb_materials(node: Node) -> void:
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
		_optimize_glb_materials(child)


func _compute_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var aabb: AABB = (cur as MeshInstance3D).get_aabb()
			if not has_any:
				result = aabb
				has_any = true
			else:
				result = result.merge(aabb)
		for child: Node in cur.get_children():
			stack.append(child)
	return result


func _build_collision_and_visuals() -> void:
	if not has_node("CollisionShape3D"):
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.45
		capsule.height = 1.8
		col.shape = capsule
		col.position = Vector3(0.0, 0.9, 0.0)
		add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "MeteHanModel"
	add_child(_visual_root)

	var armor_mat := _make_material(Color(0.26, 0.28, 0.32), 0.72, 0.55)
	var iron_mat := _make_material(Color(0.20, 0.22, 0.26), 0.65, 0.68)
	var bronze_mat := _make_material(Color(0.62, 0.48, 0.25), 0.58, 0.72)
	var leather_mat := _make_material(Color(0.26, 0.18, 0.12), 0.90, 0.0)
	var robe_mat := _make_material(Color(0.46, 0.14, 0.12), 0.88, 0.0)
	var skin_mat := _make_material(Color(0.74, 0.57, 0.42), 0.88, 0.0)
	var fur_mat := _make_material(Color(0.30, 0.23, 0.17), 0.96, 0.0)
	var sword_mat := _make_material(Color(0.84, 0.87, 0.92), 0.28, 0.88, Color(0.50, 0.76, 0.95), 0.5)
	var shield_mat := _make_material(Color(0.34, 0.22, 0.12), 0.84, 0.15)
	armor_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	iron_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	bronze_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	leather_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	robe_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	# 2 ayrı bacak + koyu çizme
	var leg_mesh := CylinderMesh.new()
	leg_mesh.top_radius = 0.095; leg_mesh.bottom_radius = 0.075; leg_mesh.height = 0.78; leg_mesh.radial_segments = 8
	_left_leg = MeshInstance3D.new()
	_left_leg.mesh = leg_mesh
	_left_leg.position = Vector3(-0.14, 0.39, 0.0)
	_left_leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_left_leg.material_override = leather_mat
	_visual_root.add_child(_left_leg)

	_right_leg = MeshInstance3D.new()
	_right_leg.mesh = leg_mesh
	_right_leg.position = Vector3(0.14, 0.39, 0.0)
	_right_leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_right_leg.material_override = leather_mat
	_visual_root.add_child(_right_leg)

	# Gövde zırhı (dar bel, geniş omuz)
	var torso_mesh := CylinderMesh.new()
	torso_mesh.top_radius = 0.25; torso_mesh.bottom_radius = 0.19; torso_mesh.height = 0.62; torso_mesh.radial_segments = 8
	var torso := MeshInstance3D.new()
	torso.mesh = torso_mesh
	torso.position = Vector3(0.0, 1.12, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torso.material_override = armor_mat
	_visual_root.add_child(torso)

	# Bronz kemer
	var belt_mesh := CylinderMesh.new()
	belt_mesh.top_radius = 0.21; belt_mesh.bottom_radius = 0.21; belt_mesh.height = 0.10; belt_mesh.radial_segments = 8
	var belt := MeshInstance3D.new()
	belt.mesh = belt_mesh
	belt.position = Vector3(0.0, 0.80, 0.0)
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	belt.material_override = bronze_mat
	_visual_root.add_child(belt)

	# 2 ayrı kol + omuzluk
	var arm_mesh := CylinderMesh.new()
	arm_mesh.top_radius = 0.075; arm_mesh.bottom_radius = 0.06; arm_mesh.height = 0.56; arm_mesh.radial_segments = 8
	_left_arm = MeshInstance3D.new()
	_left_arm.mesh = arm_mesh
	_left_arm.position = Vector3(-0.32, 1.14, 0.0)
	_left_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_left_arm.material_override = iron_mat
	_visual_root.add_child(_left_arm)

	_right_arm = MeshInstance3D.new()
	_right_arm.mesh = arm_mesh
	_right_arm.position = Vector3(0.32, 1.14, 0.0)
	_right_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_right_arm.material_override = iron_mat
	_visual_root.add_child(_right_arm)

	for side: float in [-1.0, 1.0]:
		var pauldron_mesh := SphereMesh.new()
		pauldron_mesh.radius = 0.14; pauldron_mesh.height = 0.18; pauldron_mesh.radial_segments = 8; pauldron_mesh.rings = 4
		var pauldron := MeshInstance3D.new()
		pauldron.mesh = pauldron_mesh
		pauldron.position = Vector3(side * 0.30, 1.40, 0.0)
		pauldron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pauldron.material_override = iron_mat
		_visual_root.add_child(pauldron)

	# Koyu kızıl pelerin
	var cape_mesh := BoxMesh.new()
	cape_mesh.size = Vector3(0.56, 0.96, 0.05)
	_cape_mesh = MeshInstance3D.new()
	_cape_mesh.name = "Pelerin"
	_cape_mesh.mesh = cape_mesh
	_cape_mesh.position = Vector3(0.0, 0.98, 0.24)
	_cape_mesh.rotation_degrees = Vector3(10.0, 0.0, 0.0)
	_cape_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cape_mesh.material_override = robe_mat
	_visual_root.add_child(_cape_mesh)

	# Baş + kürklü börk + sorguçlu miğfer
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.17; head_mesh.height = 0.34; head_mesh.radial_segments = 8; head_mesh.rings = 5
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.60, 0.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.material_override = skin_mat
	_visual_root.add_child(head)

	var brim_mesh := CylinderMesh.new()
	brim_mesh.top_radius = 0.21; brim_mesh.bottom_radius = 0.22; brim_mesh.height = 0.10; brim_mesh.radial_segments = 8
	var brim := MeshInstance3D.new()
	brim.mesh = brim_mesh
	brim.position = Vector3(0.0, 1.72, 0.0)
	brim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brim.material_override = fur_mat
	_visual_root.add_child(brim)

	var helm_mesh := CylinderMesh.new()
	helm_mesh.top_radius = 0.04; helm_mesh.bottom_radius = 0.17; helm_mesh.height = 0.22; helm_mesh.radial_segments = 8
	var helm := MeshInstance3D.new()
	helm.mesh = helm_mesh
	helm.position = Vector3(0.0, 1.84, 0.0)
	helm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	helm.material_override = bronze_mat
	_visual_root.add_child(helm)

	# Akkılıç + bronz kabza
	var sword_mesh := BoxMesh.new()
	sword_mesh.size = Vector3(0.06, 1.08, 0.11)
	_sword_mesh = MeshInstance3D.new()
	_sword_mesh.name = "Akkilic"
	_sword_mesh.mesh = sword_mesh
	_sword_mesh.position = Vector3(0.42, 1.08, -0.32)
	_sword_mesh.rotation_degrees = Vector3(-22.0, 0.0, -8.0)
	_sword_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sword_mesh.material_override = sword_mat
	_visual_root.add_child(_sword_mesh)

	var guard_mesh := BoxMesh.new()
	guard_mesh.size = Vector3(0.24, 0.06, 0.08)
	var guard := MeshInstance3D.new()
	guard.mesh = guard_mesh
	guard.position = Vector3(0.0, -0.46, 0.0)
	guard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guard.material_override = bronze_mat
	_sword_mesh.add_child(guard)

	# Yuvarlak kalkan + bronz göbek
	var shield_mesh := CylinderMesh.new()
	shield_mesh.top_radius = 0.34; shield_mesh.bottom_radius = 0.34; shield_mesh.height = 0.06; shield_mesh.radial_segments = 12
	_shield_mesh = MeshInstance3D.new()
	_shield_mesh.name = "Kalkan"
	_shield_mesh.mesh = shield_mesh
	_shield_mesh.position = Vector3(-0.42, 1.06, -0.22)
	_shield_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield_mesh.material_override = shield_mat
	_visual_root.add_child(_shield_mesh)

	var boss_mesh := SphereMesh.new()
	boss_mesh.radius = 0.09; boss_mesh.height = 0.11
	var boss := MeshInstance3D.new()
	boss.mesh = boss_mesh
	boss.position = Vector3(0.0, 0.05, 0.0)
	boss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boss.material_override = bronze_mat
	_shield_mesh.add_child(boss)

	# Tulpar (at) modeli
	_tulpar_root = Node3D.new()
	_tulpar_root.name = "Tulpar"
	_tulpar_root.visible = false
	add_child(_tulpar_root)

	var horse_mat := _make_material(Color(0.38, 0.23, 0.13), 0.88, 0.0)
	var mane_mat := _make_material(Color(0.14, 0.10, 0.08), 0.95, 0.0)
	var saddle_mat := _make_material(Color(0.55, 0.18, 0.14), 0.82, 0.05)

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.86, 0.74, 2.10)
	var horse_body := MeshInstance3D.new()
	horse_body.mesh = body_mesh
	horse_body.position = Vector3(0.0, 0.95, 0.0)
	horse_body.material_override = horse_mat
	_tulpar_root.add_child(horse_body)

	var saddle_mesh := BoxMesh.new()
	saddle_mesh.size = Vector3(0.92, 0.18, 0.78)
	var saddle := MeshInstance3D.new()
	saddle.mesh = saddle_mesh
	saddle.position = Vector3(0.0, 1.38, 0.0)
	saddle.material_override = saddle_mat
	_tulpar_root.add_child(saddle)

	var neck_mesh := BoxMesh.new()
	neck_mesh.size = Vector3(0.42, 0.82, 0.48)
	var horse_neck := MeshInstance3D.new()
	horse_neck.mesh = neck_mesh
	horse_neck.position = Vector3(0.0, 1.46, -0.96)
	horse_neck.rotation_degrees = Vector3(28.0, 0.0, 0.0)
	horse_neck.material_override = mane_mat
	_tulpar_root.add_child(horse_neck)

	var horse_head_mesh := BoxMesh.new()
	horse_head_mesh.size = Vector3(0.32, 0.30, 0.62)
	var horse_head := MeshInstance3D.new()
	horse_head.mesh = horse_head_mesh
	horse_head.position = Vector3(0.0, 1.82, -1.28)
	horse_head.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	horse_head.material_override = horse_mat
	_tulpar_root.add_child(horse_head)

	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(0.18, 0.72, 0.22)
	var tail := MeshInstance3D.new()
	tail.mesh = tail_mesh
	tail.position = Vector3(0.0, 0.90, 1.16)
	tail.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	tail.material_override = mane_mat
	_tulpar_root.add_child(tail)

	var leg_offsets: Array[Vector3] = [
		Vector3(-0.28, 0.35, -0.75),
		Vector3(0.28, 0.35, -0.75),
		Vector3(-0.28, 0.35, 0.75),
		Vector3(0.28, 0.35, 0.75)
	]
	for leg_pos: Vector3 in leg_offsets:
		var hoof_mesh := CylinderMesh.new()
		hoof_mesh.top_radius = 0.10
		hoof_mesh.bottom_radius = 0.07
		hoof_mesh.height = 0.72
		hoof_mesh.radial_segments = 6
		var leg := MeshInstance3D.new()
		leg.mesh = hoof_mesh
		leg.position = leg_pos
		leg.material_override = horse_mat
		_tulpar_root.add_child(leg)


func _build_vfx() -> void:
	# Akkılıç savurma izi
	var slash_mesh := BoxMesh.new()
	slash_mesh.size = Vector3(2.4, 0.08, 0.65)
	_slash_arc = MeshInstance3D.new()
	_slash_arc.name = "AkkilicSlashFX"
	_slash_arc.mesh = slash_mesh
	_slash_arc.position = Vector3(0.0, 1.15, -1.55)
	_slash_arc.visible = false
	_slash_arc.material_override = _make_material(Color(0.65, 0.90, 1.0), 0.15, 0.0, Color(0.45, 0.82, 1.0), 3.0)
	_visual_root.add_child(_slash_arc)

	# Koşu toz parçacıkları
	_dust_particles = CPUParticles3D.new()
	_dust_particles.name = "FootstepDust"
	_dust_particles.position = Vector3(0.0, 0.15, 0.4)
	_dust_particles.emitting = false
	_dust_particles.amount = 14
	_dust_particles.lifetime = 0.65
	_dust_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dust_particles.emission_sphere_radius = 0.35
	_dust_particles.direction = Vector3(0.0, 0.6, 1.0)
	_dust_particles.spread = 35.0
	_dust_particles.initial_velocity_min = 0.8
	_dust_particles.initial_velocity_max = 2.0
	_dust_particles.gravity = Vector3(0.0, -1.2, 0.0)
	_dust_particles.scale_amount_min = 0.08
	_dust_particles.scale_amount_max = 0.22
	var dust_mesh := SphereMesh.new()
	dust_mesh.radius = 0.5
	dust_mesh.height = 1.0
	_dust_particles.mesh = dust_mesh
	_dust_particles.material_override = _make_material(Color(0.76, 0.66, 0.48), 0.95, 0.0)
	add_child(_dust_particles)

	# Yada Taşı fırtına parçacıkları
	_storm_particles = CPUParticles3D.new()
	_storm_particles.name = "YadaStormFX"
	_storm_particles.position = Vector3(0.0, 5.5, 0.0)
	_storm_particles.emitting = false
	_storm_particles.one_shot = true
	_storm_particles.explosiveness = 0.65
	_storm_particles.amount = 48
	_storm_particles.lifetime = 1.4
	_storm_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_storm_particles.emission_sphere_radius = 5.5
	_storm_particles.direction = Vector3(0.0, -1.0, 0.0)
	_storm_particles.spread = 28.0
	_storm_particles.initial_velocity_min = 6.0
	_storm_particles.initial_velocity_max = 12.0
	_storm_particles.gravity = Vector3(0.0, -9.8, 0.0)
	_storm_particles.scale_amount_min = 0.12
	_storm_particles.scale_amount_max = 0.30
	var storm_mesh := BoxMesh.new()
	storm_mesh.size = Vector3(0.22, 0.95, 0.22)
	_storm_particles.mesh = storm_mesh
	_storm_particles.material_override = _make_material(Color(0.78, 0.92, 1.0), 0.2, 0.0, Color(0.42, 0.78, 1.0), 3.2)
	add_child(_storm_particles)


func _build_camera_rig() -> void:
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "CameraPivot"
	_camera_pivot.position = Vector3(0.0, camera_height, 0.0)
	add_child(_camera_pivot)

	_camera = Camera3D.new()
	_camera.name = "PlayerCamera"
	_camera.position = Vector3(0.0, 0.0, camera_distance)
	_camera.near = 0.2
	_camera.far = 420.0
	_camera.fov = 58.0
	_camera.current = true
	_camera_pivot.add_child(_camera)
	_camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_R:
			toggle_mount()
		elif key_event.keycode == KEY_J:
			perform_akkilic_attack()
		elif key_event.keycode == KEY_K:
			fire_islikli_ok()
		elif key_event.keycode == KEY_L:
			activate_yada_storm()


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector3(0.0, velocity.y - GRAVITY * delta, 0.0)
		move_and_slide()
		return
	_update_timers(delta)
	_invulnerable_timer = maxf(0.0, _invulnerable_timer - delta)
	_since_hit += delta
	if _since_hit > 4.0 and health < max_health:
		heal(5.0 * delta)
	_update_blocking(delta)
	_update_movement(delta)
	_update_camera(delta)


func _update_timers(delta: float) -> void:
	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	if _arrow_cooldown_timer > 0.0:
		_arrow_cooldown_timer = maxf(0.0, _arrow_cooldown_timer - delta)
	if _yada_cooldown_timer > 0.0:
		_yada_cooldown_timer = maxf(0.0, _yada_cooldown_timer - delta)
	if _combo_reset_timer > 0.0:
		_combo_reset_timer = maxf(0.0, _combo_reset_timer - delta)
		if _combo_reset_timer == 0.0:
			_combo_step = 0
	if _slash_fx_timer > 0.0:
		_slash_fx_timer = maxf(0.0, _slash_fx_timer - delta)
		if _slash_fx_timer == 0.0 and _slash_arc != null:
			_slash_arc.visible = false
	if _shake_intensity > 0.0:
		_shake_intensity = maxf(0.0, _shake_intensity - delta * 2.2)


func _update_blocking(delta: float) -> void:
	var key_blocking: bool = Input.is_key_pressed(KEY_SHIFT)
	if key_blocking != _key_block_held:
		_key_block_held = key_blocking
		set_blocking(key_blocking and stamina > 0.0)
	if is_blocking:
		stamina = maxf(0.0, stamina - STAMINA_COST_BLOCK_PER_SEC * delta)
		if stamina <= 0.0:
			set_blocking(false)
	else:
		stamina = minf(max_stamina, stamina + MAX_STAMINA_REGEN * delta)


func _update_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var input_vec: Vector2 = _move_touch_vector
	if input_vec.length_squared() < 0.01:
		var kx: float = 0.0
		var ky: float = 0.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			kx -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			kx += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			ky -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			ky += 1.0
		input_vec = Vector2(kx, ky).limit_length(1.0)

	var basis_yaw := Basis(Vector3.UP, _camera_yaw)
	var move_dir: Vector3 = (basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var current_speed: float = MOUNTED_SPEED if is_mounted else FOOT_SPEED
	var turn_speed: float = MOUNTED_TURN_SPEED if is_mounted else FOOT_TURN_SPEED

	if is_blocking:
		current_speed *= 0.55

	var is_moving: bool = move_dir.length_squared() > 0.01
	if is_moving:
		velocity.x = move_dir.x * current_speed
		velocity.z = move_dir.z * current_speed
		var target_yaw: float = atan2(-move_dir.x, -move_dir.z)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, minf(1.0, turn_speed * delta))
		_tulpar_root.rotation.y = _visual_root.rotation.y
		_cape_sway_time += delta * (10.0 if is_mounted else 6.0)
		_cape_mesh.rotation_degrees.x = 18.0 + sin(_cape_sway_time) * 10.0
		_walk_time += delta * (0.0 if is_mounted else 9.0)
		var swing: float = sin(_walk_time) * 26.0
		_left_leg.rotation_degrees.x = swing
		_right_leg.rotation_degrees.x = -swing
		_left_arm.rotation_degrees.x = -swing * 0.65
		_right_arm.rotation_degrees.x = swing * 0.65
	else:
		velocity.x = move_toward(velocity.x, 0.0, current_speed * 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, current_speed * 6.0 * delta)
		_cape_mesh.rotation_degrees.x = lerpf(_cape_mesh.rotation_degrees.x, 10.0, minf(1.0, delta * 5.0))
		_left_leg.rotation_degrees.x = lerpf(_left_leg.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))
		_right_leg.rotation_degrees.x = lerpf(_right_leg.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))
		_left_arm.rotation_degrees.x = lerpf(_left_arm.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))
		_right_arm.rotation_degrees.x = lerpf(_right_arm.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))

	if _dust_particles != null:
		_dust_particles.emitting = is_moving and is_on_floor()

	move_and_slide()


func _update_camera(_delta: float) -> void:
	if _camera_pivot == null or _camera == null:
		return
	_camera_pivot.rotation = Vector3(_camera_pitch, _camera_yaw, 0.0)
	var shake_offset := Vector3(
		sin(Time.get_ticks_msec() * 0.07) * _shake_intensity,
		cos(Time.get_ticks_msec() * 0.09) * _shake_intensity,
		0.0
	)
	_camera.position = Vector3(0.0, 0.0, camera_distance + (2.5 if is_mounted else 0.0)) + shake_offset
	var worlds: Array[Node] = get_tree().get_nodes_in_group("world_bootstrap")
	if not worlds.is_empty() and worlds[0].has_method("get_terrain_height"):
		var cam_pos: Vector3 = _camera.global_position
		var min_y: float = float(worlds[0].call("get_terrain_height", cam_pos.x, cam_pos.z)) + 1.2
		if cam_pos.y < min_y:
			cam_pos.y = min_y
			_camera.global_position = cam_pos
	_camera.look_at(global_position + Vector3(0.0, 1.35, 0.0), Vector3.UP)


func add_camera_shake(amount: float) -> void:
	_shake_intensity = maxf(_shake_intensity, clampf(amount, 0.0, 0.45))


func toggle_mount() -> void:
	is_mounted = not is_mounted
	_tulpar_root.visible = is_mounted
	_visual_root.position.y = 0.85 if is_mounted else 0.0
	mount_state_changed.emit(is_mounted)


func set_blocking(active: bool) -> void:
	if is_blocking == active:
		return
	is_blocking = active
	_shield_mesh.position = Vector3(0.0, 1.18, -0.62) if active else Vector3(-0.42, 1.06, -0.22)
	block_state_changed.emit(is_blocking)


func perform_akkilic_attack() -> bool:
	if is_dead or _attack_cooldown_timer > 0.0 or stamina < STAMINA_COST_ATTACK:
		return false
	stamina = maxf(0.0, stamina - STAMINA_COST_ATTACK)
	_attack_cooldown_timer = AKKILIC_COOLDOWN
	_combo_step = (_combo_step % AKKILIC_COMBO_MAX) + 1
	_combo_reset_timer = AKKILIC_COMBO_RESET_TIME

	var base_dmg: int = 24
	if _game_data != null and _game_data.has_method("get_akkilic_total_damage"):
		base_dmg = int(_game_data.call("get_akkilic_total_damage"))
	var combo_bonus: int = (_combo_step - 1) * 6
	var total_damage: int = base_dmg + combo_bonus

	_sword_mesh.rotation_degrees = Vector3(-55.0 + float(_combo_step) * 14.0, 18.0, -25.0)
	if _slash_arc != null:
		_slash_arc.visible = true
		_slash_arc.rotation_degrees = Vector3(0.0, float(_combo_step - 2) * 18.0, float(_combo_step) * 12.0)
		_slash_fx_timer = 0.16
	add_camera_shake(0.10 + float(_combo_step) * 0.03)
	var aim: Node3D = _find_nearest_enemy(AKKILIC_RANGE + 1.5)
	if aim != null:
		var to: Vector3 = aim.global_position - global_position
		_visual_root.rotation.y = atan2(-to.x, -to.z)
		_tulpar_root.rotation.y = _visual_root.rotation.y
	_apply_melee_damage(total_damage)
	akkilic_attack_performed.emit(_combo_step, total_damage)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)
	return true


func _apply_melee_damage(damage: int) -> void:
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	var forward: Vector3 = -_visual_root.global_transform.basis.z
	for enemy_node: Node in enemies:
		if not (enemy_node is Node3D):
			continue
		var enemy := enemy_node as Node3D
		var offset: Vector3 = enemy.global_position - global_position
		var dist: float = offset.length()
		if dist > AKKILIC_RANGE + float(enemy.call("reach_bonus")):
			continue
		var dir: Vector3 = offset.normalized()
		if forward.dot(dir) >= -0.25 and enemy.has_method("take_damage"):
			enemy.call("take_damage", damage, dir * 6.5)


func fire_islikli_ok() -> bool:
	if is_dead or _arrow_cooldown_timer > 0.0 or stamina < STAMINA_COST_ARROW:
		return false
	if _game_data != null and _game_data.has_method("fire_islikli_ok"):
		var fired: bool = bool(_game_data.call("fire_islikli_ok", 1))
		if not fired:
			return false

	stamina = maxf(0.0, stamina - STAMINA_COST_ARROW)
	_arrow_cooldown_timer = ISLIKLI_OK_COOLDOWN

	var target: Node3D = _find_nearest_enemy(ISLIKLI_OK_RANGE)
	var origin: Vector3 = global_position + Vector3(0.0, 1.5, 0.0)
	var direction: Vector3 = -_visual_root.global_transform.basis.z
	if target != null:
		direction = (target.global_position - global_position).normalized()
		_launch_arrow(origin, target, direction * 4.0)
		alp_rally_requested.emit(target, target.global_position)
	else:
		alp_rally_requested.emit(null, origin + direction * 12.0)

	add_camera_shake(0.08)
	islikli_ok_fired.emit(target, origin, direction)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)
	return true


func _launch_arrow(origin: Vector3, target: Node3D, knockback: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.08, 0.9)
	var arrow := MeshInstance3D.new()
	arrow.mesh = box
	arrow.material_override = _make_material(Color(1.0, 0.85, 0.45), 0.4, 0.0, Color(1.0, 0.75, 0.3), 2.0)
	get_parent().add_child(arrow)
	var goal: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0)
	arrow.look_at_from_position(origin, goal, Vector3.UP)
	var tween := arrow.create_tween()
	tween.tween_property(arrow, "global_position", goal, origin.distance_to(goal) / 55.0)
	tween.tween_callback(func() -> void:
		if is_instance_valid(target) and target.is_in_group("enemies"):
			target.call("take_damage", 20, knockback)
		arrow.queue_free())


func activate_yada_storm() -> bool:
	if is_dead or _yada_cooldown_timer > 0.0:
		return false
	if _game_data != null and _game_data.has_method("use_yada_stone"):
		var ok: bool = bool(_game_data.call("use_yada_stone", "firtina"))
		if not ok:
			return false

	_yada_cooldown_timer = YADA_STORM_COOLDOWN
	if _storm_particles != null:
		_storm_particles.restart()
		_storm_particles.emitting = true
	add_camera_shake(0.32)

	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for enemy_node: Node in enemies:
		if not (enemy_node is Node3D):
			continue
		var enemy := enemy_node as Node3D
		var offset: Vector3 = enemy.global_position - global_position
		if offset.length() <= YADA_STORM_RADIUS and enemy.has_method("take_damage"):
			enemy.call("take_damage", YADA_STORM_BASE_DAMAGE, offset.normalized() * 10.0)

	_sync_kut_from_game_data()
	yada_storm_activated.emit(global_position, YADA_STORM_RADIUS, YADA_STORM_BASE_DAMAGE)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)
	return true


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO) -> void:
	if is_dead or _invulnerable_timer > 0.0:
		return
	_since_hit = 0.0
	var final_damage: float = amount * (BLOCK_DAMAGE_MULTIPLIER if is_blocking else 1.0)
	health = maxf(0.0, health - final_damage)
	velocity += knockback
	add_camera_shake(0.18 if is_blocking else 0.28)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)
	if health <= 0.0:
		is_dead = true
		set_blocking(false)
		_move_touch_vector = Vector2.ZERO
		_dust_particles.emitting = false
		_visual_root.rotation.z = 1.4
		player_defeated.emit()


func _find_nearest_enemy(max_distance: float) -> Node3D:
	var nearest: Node3D = null
	var nearest_dist: float = max_distance
	for enemy_node: Node in get_tree().get_nodes_in_group("enemies"):
		if not (enemy_node is Node3D):
			continue
		var enemy := enemy_node as Node3D
		var dist: float = global_position.distance_to(enemy.global_position)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest = enemy
	return nearest
