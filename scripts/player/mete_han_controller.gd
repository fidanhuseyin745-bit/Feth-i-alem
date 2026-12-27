extends CharacterBody3D

const CharacterVisual = preload("res://scripts/common/character_visual.gd")
var visual: CharacterVisual = null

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

const TOUCH_DRAG_SENSITIVITY: float = 0.0065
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
var _shift_was: bool = false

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
var _active_touch_positions: Dictionary = {}
var _move_touch_id: int = -1
var _move_touch_origin: Vector2 = Vector2.ZERO
var _move_touch_vector: Vector2 = Vector2.ZERO
var _camera_touch_id: int = -1

var _visual_root: Node3D
var _tulpar_root: Node3D
var _shield_mesh: MeshInstance3D
var _sword_mesh: MeshInstance3D
var _slash_arc: MeshInstance3D
var _cape_mesh: MeshInstance3D
var _anim_time: float = 0.0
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
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)


func _resolve_game_data() -> void:
	if has_node(game_data_node_path):
		_game_data = get_node(game_data_node_path)
	elif get_tree().root.has_node("GameData"):
		_game_data = get_tree().root.get_node("GameData")


func _sync_kut_from_game_data() -> void:
	if _game_data != null and _game_data.has_method("get_resource"):
		kut = int(_game_data.call("get_resource", 4))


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

	# Insansi oranlarda 2 bacak + dizlik + koyu Turk cizmesi
	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.088; leg_mesh.height = 0.56; leg_mesh.radial_segments = 8; leg_mesh.rings = 3
	var boot_mesh := CylinderMesh.new()
	boot_mesh.top_radius = 0.084; boot_mesh.bottom_radius = 0.078; boot_mesh.height = 0.34; boot_mesh.radial_segments = 8
	var foot_mesh := BoxMesh.new()
	foot_mesh.size = Vector3(0.11, 0.08, 0.22)
	var eye_white_mat := _make_material(Color(0.95, 0.94, 0.90), 0.4, 0.0)
	var eye_dark_mat := _make_material(Color(0.10, 0.08, 0.07), 0.3, 0.0)
	for li: int in range(2):
		var side: float = -1.0 if li == 0 else 1.0
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.position = Vector3(side * 0.135, 0.46, 0.0)
		leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leg.material_override = armor_mat
		var boot := MeshInstance3D.new()
		boot.mesh = boot_mesh
		boot.position = Vector3(0.0, -0.22, 0.0)
		boot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		boot.material_override = leather_mat
		leg.add_child(boot)
		var foot := MeshInstance3D.new()
		foot.mesh = foot_mesh
		foot.position = Vector3(0.0, -0.37, -0.05)
		foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		foot.material_override = leather_mat
		leg.add_child(foot)
		_visual_root.add_child(leg)
		if li == 0:
			_left_leg = leg
		else:
			_right_leg = leg

	# Kalca ve katmanli savasci kaftan etegi
	var hip_mesh := CylinderMesh.new()
	hip_mesh.top_radius = 0.21; hip_mesh.bottom_radius = 0.30; hip_mesh.height = 0.38; hip_mesh.radial_segments = 10
	var hip := MeshInstance3D.new()
	hip.mesh = hip_mesh
	hip.position = Vector3(0.0, 0.72, 0.0)
	hip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hip.material_override = robe_mat
	_visual_root.add_child(hip)

	# Insansi gogus/omuz orani + lameller zirh plakasi
	var torso_mesh := CylinderMesh.new()
	torso_mesh.top_radius = 0.26; torso_mesh.bottom_radius = 0.185; torso_mesh.height = 0.62; torso_mesh.radial_segments = 10
	var torso := MeshInstance3D.new()
	torso.mesh = torso_mesh
	torso.position = Vector3(0.0, 1.15, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torso.material_override = armor_mat
	_visual_root.add_child(torso)

	var chest_mesh := BoxMesh.new()
	chest_mesh.size = Vector3(0.34, 0.38, 0.13)
	var chest := MeshInstance3D.new()
	chest.mesh = chest_mesh
	chest.position = Vector3(0.0, 1.22, -0.17)
	chest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chest.material_override = bronze_mat
	_visual_root.add_child(chest)

	# Deri kemer + altin/bronz toka
	var belt_mesh := CylinderMesh.new()
	belt_mesh.top_radius = 0.215; belt_mesh.bottom_radius = 0.215; belt_mesh.height = 0.10; belt_mesh.radial_segments = 10
	var belt := MeshInstance3D.new()
	belt.mesh = belt_mesh
	belt.position = Vector3(0.0, 0.85, 0.0)
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	belt.material_override = leather_mat
	_visual_root.add_child(belt)

	var buckle_mesh := BoxMesh.new()
	buckle_mesh.size = Vector3(0.14, 0.12, 0.05)
	var buckle := MeshInstance3D.new()
	buckle.mesh = buckle_mesh
	buckle.position = Vector3(0.0, 0.85, -0.205)
	buckle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	buckle.material_override = bronze_mat
	_visual_root.add_child(buckle)

	# Eklemli kollar (ust kol + bilek zirhi + el) ve iri omuzluklar
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.068; arm_mesh.height = 0.50; arm_mesh.radial_segments = 8; arm_mesh.rings = 3
	var bracer_mesh := CylinderMesh.new()
	bracer_mesh.top_radius = 0.066; bracer_mesh.bottom_radius = 0.058; bracer_mesh.height = 0.22; bracer_mesh.radial_segments = 8
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.055; hand_mesh.height = 0.11; hand_mesh.radial_segments = 6; hand_mesh.rings = 3
	for ai: int in range(2):
		var side: float = -1.0 if ai == 0 else 1.0
		var arm := MeshInstance3D.new()
		arm.mesh = arm_mesh
		arm.position = Vector3(side * 0.33, 1.15, 0.0)
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.material_override = armor_mat
		var bracer := MeshInstance3D.new()
		bracer.mesh = bracer_mesh
		bracer.position = Vector3(0.0, -0.15, 0.0)
		bracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bracer.material_override = bronze_mat
		arm.add_child(bracer)
		var hand := MeshInstance3D.new()
		hand.mesh = hand_mesh
		hand.position = Vector3(0.0, -0.29, 0.0)
		hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hand.material_override = skin_mat
		arm.add_child(hand)
		_visual_root.add_child(arm)
		if ai == 0:
			_left_arm = arm
		else:
			_right_arm = arm

		var pauldron_mesh := SphereMesh.new()
		pauldron_mesh.radius = 0.15; pauldron_mesh.height = 0.18; pauldron_mesh.radial_segments = 8; pauldron_mesh.rings = 4
		var pauldron := MeshInstance3D.new()
		pauldron.mesh = pauldron_mesh
		pauldron.position = Vector3(side * 0.30, 1.42, 0.0)
		pauldron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pauldron.material_override = iron_mat
		_visual_root.add_child(pauldron)

	# Kurklu yaka + dalgalanan kizil pelerin
	var collar_mesh := CylinderMesh.new()
	collar_mesh.top_radius = 0.24; collar_mesh.bottom_radius = 0.30; collar_mesh.height = 0.10; collar_mesh.radial_segments = 10
	var collar := MeshInstance3D.new()
	collar.mesh = collar_mesh
	collar.position = Vector3(0.0, 1.46, 0.0)
	collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	collar.material_override = fur_mat
	_visual_root.add_child(collar)

	var cape_mesh := BoxMesh.new()
	cape_mesh.size = Vector3(0.58, 1.04, 0.04)
	_cape_mesh = MeshInstance3D.new()
	_cape_mesh.name = "Pelerin"
	_cape_mesh.mesh = cape_mesh
	_cape_mesh.position = Vector3(0.0, 0.98, 0.24)
	_cape_mesh.rotation_degrees = Vector3(11.0, 0.0, 0.0)
	_cape_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cape_mesh.material_override = robe_mat
	_visual_root.add_child(_cape_mesh)

	# Boyun + insansi bas + gozler + burun + biyik + sorguclu Turk migferi
	var neck_m := CylinderMesh.new()
	neck_m.top_radius = 0.075; neck_m.bottom_radius = 0.09; neck_m.height = 0.14; neck_m.radial_segments = 8
	var neck := MeshInstance3D.new()
	neck.mesh = neck_m
	neck.position = Vector3(0.0, 1.50, 0.0)
	neck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	neck.material_override = skin_mat
	_visual_root.add_child(neck)

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.16; head_mesh.height = 0.34; head_mesh.radial_segments = 10; head_mesh.rings = 6
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.66, 0.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.material_override = skin_mat
	_visual_root.add_child(head)

	for ex: float in [-0.055, 0.055]:
		var ew := MeshInstance3D.new()
		var ew_m := SphereMesh.new()
		ew_m.radius = 0.022; ew_m.height = 0.036; ew_m.radial_segments = 6; ew_m.rings = 3
		ew.mesh = ew_m
		ew.position = Vector3(ex, 1.68, -0.142)
		ew.material_override = eye_white_mat
		_visual_root.add_child(ew)
		var ep := MeshInstance3D.new()
		var ep_m := SphereMesh.new()
		ep_m.radius = 0.012; ep_m.height = 0.024; ep_m.radial_segments = 6; ep_m.rings = 3
		ep.mesh = ep_m
		ep.position = Vector3(ex, 1.68, -0.156)
		ep.material_override = eye_dark_mat
		_visual_root.add_child(ep)

	var nose_m := BoxMesh.new()
	nose_m.size = Vector3(0.032, 0.055, 0.04)
	var nose := MeshInstance3D.new()
	nose.mesh = nose_m
	nose.position = Vector3(0.0, 1.65, -0.155)
	nose.material_override = skin_mat
	_visual_root.add_child(nose)

	var beard_mesh := BoxMesh.new()
	beard_mesh.size = Vector3(0.16, 0.045, 0.06)
	var beard := MeshInstance3D.new()
	beard.mesh = beard_mesh
	beard.position = Vector3(0.0, 1.60, -0.145)
	beard.material_override = fur_mat
	_visual_root.add_child(beard)

	var brim_mesh := CylinderMesh.new()
	brim_mesh.top_radius = 0.20; brim_mesh.bottom_radius = 0.215; brim_mesh.height = 0.10; brim_mesh.radial_segments = 10
	var brim := MeshInstance3D.new()
	brim.mesh = brim_mesh
	brim.position = Vector3(0.0, 1.77, 0.0)
	brim.material_override = fur_mat
	_visual_root.add_child(brim)

	var helm_mesh := CylinderMesh.new()
	helm_mesh.top_radius = 0.035; helm_mesh.bottom_radius = 0.175; helm_mesh.height = 0.25; helm_mesh.radial_segments = 10
	var helm := MeshInstance3D.new()
	helm.mesh = helm_mesh
	helm.position = Vector3(0.0, 1.91, 0.0)
	helm.material_override = bronze_mat
	_visual_root.add_child(helm)

	var plume_mesh := BoxMesh.new()
	plume_mesh.size = Vector3(0.045, 0.22, 0.14)
	var plume := MeshInstance3D.new()
	plume.mesh = plume_mesh
	plume.position = Vector3(0.0, 2.06, 0.05)
	plume.rotation_degrees = Vector3(24.0, 0.0, 0.0)
	plume.material_override = robe_mat
	_visual_root.add_child(plume)

	# Akkilic (sivri uclu + bronz balcak + deri kabza)
	var sword_mesh := BoxMesh.new()
	sword_mesh.size = Vector3(0.05, 1.08, 0.10)
	_sword_mesh = MeshInstance3D.new()
	_sword_mesh.name = "Akkilic"
	_sword_mesh.mesh = sword_mesh
	_sword_mesh.position = Vector3(0.43, 1.08, -0.32)
	_sword_mesh.rotation_degrees = Vector3(-22.0, 0.0, -8.0)
	_sword_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sword_mesh.material_override = sword_mat
	_visual_root.add_child(_sword_mesh)

	var tip_mesh := CylinderMesh.new()
	tip_mesh.top_radius = 0.004; tip_mesh.bottom_radius = 0.05; tip_mesh.height = 0.22; tip_mesh.radial_segments = 4
	var tip := MeshInstance3D.new()
	tip.mesh = tip_mesh
	tip.position = Vector3(0.0, 0.63, 0.0)
	tip.material_override = sword_mat
	_sword_mesh.add_child(tip)

	var guard_mesh := BoxMesh.new()
	guard_mesh.size = Vector3(0.28, 0.06, 0.08)
	var guard := MeshInstance3D.new()
	guard.mesh = guard_mesh
	guard.position = Vector3(0.0, -0.46, 0.0)
	guard.material_override = bronze_mat
	_sword_mesh.add_child(guard)

	var grip_mesh := CylinderMesh.new()
	grip_mesh.top_radius = 0.026; grip_mesh.bottom_radius = 0.030; grip_mesh.height = 0.20; grip_mesh.radial_segments = 6
	var grip := MeshInstance3D.new()
	grip.mesh = grip_mesh
	grip.position = Vector3(0.0, -0.58, 0.0)
	grip.material_override = leather_mat
	_sword_mesh.add_child(grip)

	# Yuvarlak kalkan + bronz cerceve ve gobek
	var shield_mesh := CylinderMesh.new()
	shield_mesh.top_radius = 0.34; shield_mesh.bottom_radius = 0.34; shield_mesh.height = 0.05; shield_mesh.radial_segments = 16
	_shield_mesh = MeshInstance3D.new()
	_shield_mesh.name = "Kalkan"
	_shield_mesh.mesh = shield_mesh
	_shield_mesh.position = Vector3(-0.44, 1.06, -0.22)
	_shield_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield_mesh.material_override = shield_mat
	_visual_root.add_child(_shield_mesh)

	var shield_rim_mesh := CylinderMesh.new()
	shield_rim_mesh.top_radius = 0.37; shield_rim_mesh.bottom_radius = 0.37; shield_rim_mesh.height = 0.038; shield_rim_mesh.radial_segments = 16
	var shield_rim := MeshInstance3D.new()
	shield_rim.mesh = shield_rim_mesh
	shield_rim.position = Vector3(0.0, -0.005, 0.0)
	shield_rim.material_override = bronze_mat
	_shield_mesh.add_child(shield_rim)

	var boss_mesh := SphereMesh.new()
	boss_mesh.radius = 0.095; boss_mesh.height = 0.12; boss_mesh.radial_segments = 8; boss_mesh.rings = 4
	var boss := MeshInstance3D.new()
	boss.mesh = boss_mesh
	boss.position = Vector3(0.0, 0.05, 0.0)
	boss.material_override = bronze_mat
	_shield_mesh.add_child(boss)


	visual = CharacterVisual.new()
	_visual_root.add_child(visual)
	visual.setup("res://assets/models/hero_knight.glb", 1.82, _visual_root, 180.0, 0.0, ["1H_Sword_Offhand", "2H_Sword", "Badge_Shield", "Rectangle_Shield", "Spike_Shield"])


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
		var horse_leg_mesh := CylinderMesh.new()
		horse_leg_mesh.top_radius = 0.10
		horse_leg_mesh.bottom_radius = 0.07
		horse_leg_mesh.height = 0.72
		horse_leg_mesh.radial_segments = 6
		var leg := MeshInstance3D.new()
		leg.mesh = horse_leg_mesh
		leg.position = leg_pos
		leg.material_override = horse_mat
		_tulpar_root.add_child(leg)


func _build_vfx() -> void:
	# Akkılıç savurma izi
	var slash_mesh := BoxMesh.new()
	slash_mesh.size = Vector3(2.4, 0.08, 0.65)
	_slash_arc = MeshInstance3D.new()
	_slash_arc.name = "AkkilicSlashFX"
	_slash_arc.add_to_group("keep_visible")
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



func _apply_anime_toon(root: Node3D) -> void:
	var outline_mat := StandardMaterial3D.new()
	outline_mat.albedo_color = Color(0.08, 0.06, 0.08)
	outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	outline_mat.grow = true
	outline_mat.grow_amount = 0.014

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
				mat.rim = 0.55
				mat.rim_tint = 0.35
				mat.next_pass = outline_mat
				# Yuzun ve zirhin golgede kararmamasini sagla
				if mat.albedo_color.r > 0.65 and mat.albedo_color.g > 0.45 and mat.albedo_color.b > 0.30:
					mat.albedo_color = Color(0.98, 0.84, 0.72)
					mat.emission_enabled = true
					mat.emission = Color(0.98, 0.82, 0.68)
					mat.emission_energy_multiplier = 0.22
				elif mat.albedo_color.r > 0.38 and mat.albedo_color.g < 0.22:
					# Kizil kaftan/pelerin daha canli anime kirmizisi
					mat.albedo_color = Color(0.82, 0.18, 0.20)
					mat.emission_enabled = true
					mat.emission = Color(0.75, 0.14, 0.16)
					mat.emission_energy_multiplier = 0.16
				elif mat.albedo_color.r < 0.35 and mat.albedo_color.b < 0.38:
					# Koyu zirhi lacivert-celik anime tonuna ac
					mat.albedo_color = Color(0.28, 0.34, 0.46)
					mat.emission_enabled = true
					mat.emission = Color(0.24, 0.32, 0.48)
					mat.emission_energy_multiplier = 0.12
		for ch: Node in cur.get_children():
			stack.append(ch)

func _build_camera_rig() -> void:
	var existing_cam: Node = get_node_or_null("PlayerCamera")
	if existing_cam != null:
		existing_cam.queue_free()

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
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var viewport_w: float = get_viewport().get_visible_rect().size.x
		if touch.pressed:
			_active_touch_positions[touch.index] = touch.position
			if touch.position.x < viewport_w * 0.5 and _move_touch_id == -1:
				_move_touch_id = touch.index
				_move_touch_origin = touch.position
				_move_touch_vector = Vector2.ZERO
			elif _camera_touch_id == -1:
				_camera_touch_id = touch.index
		else:
			_active_touch_positions.erase(touch.index)
			if touch.index == _move_touch_id:
				_move_touch_id = -1
				_move_touch_vector = Vector2.ZERO
			if touch.index == _camera_touch_id:
				_camera_touch_id = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_active_touch_positions[drag.index] = drag.position
		if drag.index == _move_touch_id:
			var delta_vec: Vector2 = (drag.position - _move_touch_origin) / 80.0
			_move_touch_vector = delta_vec.limit_length(1.0)
		elif drag.index == _camera_touch_id:
			_camera_yaw -= drag.relative.x * TOUCH_DRAG_SENSITIVITY
			_camera_pitch = clampf(_camera_pitch - drag.relative.y * TOUCH_DRAG_SENSITIVITY, -0.78, 0.25)
	elif event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.keycode == KEY_R:
			toggle_mount()
		elif key_event.keycode == KEY_J:
			perform_akkilic_attack()
		elif key_event.keycode == KEY_K:
			fire_islikli_ok()
		elif key_event.keycode == KEY_L:
			activate_yada_storm()


func _physics_process(delta: float) -> void:
	_update_timers(delta)
	if visual != null and visual.dead and health > 0.0:
		visual.revive()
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
	if key_blocking != _shift_was:
		_shift_was = key_blocking
		if stamina > 0.0 or not key_blocking:
			set_blocking(key_blocking)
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
		_anim_time += delta
		_left_leg.rotation_degrees.x = lerpf(_left_leg.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))
		_right_leg.rotation_degrees.x = lerpf(_right_leg.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))
		if _left_arm != null: _left_arm.rotation_degrees.x = lerpf(_left_arm.rotation_degrees.x, sin(_anim_time * 1.9) * 2.5, minf(1.0, delta * 6.0))
		if _right_arm != null: _right_arm.rotation_degrees.x = lerpf(_right_arm.rotation_degrees.x, -sin(_anim_time * 1.9) * 2.5, minf(1.0, delta * 6.0))
		if _cape_mesh != null: _cape_mesh.rotation_degrees.x = lerpf(_cape_mesh.rotation_degrees.x, 11.0 + sin(_anim_time * 2.4) * 3.0, minf(1.0, delta * 6.0))
		if _visual_root != null: _visual_root.position.y = sin(_anim_time * 2.1) * 0.018
		_left_arm.rotation_degrees.x = lerpf(_left_arm.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))
		_right_arm.rotation_degrees.x = lerpf(_right_arm.rotation_degrees.x, 0.0, minf(1.0, delta * 8.0))

	if _dust_particles != null:
		_dust_particles.emitting = is_moving and is_on_floor()

	move_and_slide()
	if visual != null:
		visual.update_locomotion(Vector2(velocity.x, velocity.z).length())
	var _worlds: Array[Node] = get_tree().get_nodes_in_group("world_bootstrap")
	if not _worlds.is_empty() and _worlds[0].has_method("get_terrain_height"):
		var _ty: float = float(_worlds[0].call("get_terrain_height", global_position.x, global_position.z))
		if global_position.y < _ty:
			global_position.y = _ty
			velocity.y = 0.0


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
	if visual != null:
		visual.set_block(active)
	if is_blocking == active:
		return
	is_blocking = active
	_shield_mesh.position = Vector3(0.0, 1.18, -0.62) if active else Vector3(-0.54, 1.12, -0.25)
	block_state_changed.emit(is_blocking)


func perform_akkilic_attack() -> bool:
	if _attack_cooldown_timer > 0.0 or stamina < STAMINA_COST_ATTACK:
		return false
	stamina = maxf(0.0, stamina - STAMINA_COST_ATTACK)
	if visual != null:
		visual.play_once("attack", 0.48)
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
		if dist > AKKILIC_RANGE:
			continue
		var dir: Vector3 = offset.normalized()
		if forward.dot(dir) >= -0.25 and enemy.has_method("take_damage"):
			enemy.call("take_damage", damage, dir * 6.5)


func fire_islikli_ok() -> bool:
	if _arrow_cooldown_timer > 0.0 or stamina < STAMINA_COST_ARROW:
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
		if target.has_method("take_damage"):
			target.call("take_damage", 20, direction * 4.0)
		alp_rally_requested.emit(target, target.global_position)
	else:
		alp_rally_requested.emit(null, origin + direction * 12.0)

	add_camera_shake(0.08)
	islikli_ok_fired.emit(target, origin, direction)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)
	return true


func activate_yada_storm() -> bool:
	if _yada_cooldown_timer > 0.0:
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
	var final_damage: float = amount * (BLOCK_DAMAGE_MULTIPLIER if is_blocking else 1.0)
	health = maxf(0.0, health - final_damage)
	velocity += knockback
	add_camera_shake(0.18 if is_blocking else 0.28)
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)
	if visual != null:
		if health <= 0.0:
			visual.die()
		elif not is_blocking:
			visual.flash()
			visual.play_once("hit", 0.35)
	if health <= 0.0:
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
