extends CharacterBody3D

## ÖTÜKEN: Kök Börü — Oyuncu takımı (Mete Han, Umay, Börü).
## Dokunmatik + klavye: hareket, zıplama/süzülme, atılma, element yetenekleri.

signal stats_changed(health: float, max_health: float, stamina: float, max_stamina: float, kut: int)
signal mount_state_changed(is_mounted: bool)
signal hero_changed(index: int)
signal notice(text: String)
signal player_defeated
signal burst_started(hero: String, skill: String)

const CharModel = preload("res://scripts/core/char_model.gd")
const Fx = preload("res://scripts/core/fx.gd")
const Heroes = preload("res://scripts/player/heroes.gd")

const GRAVITY: float = 24.0
const FOOT_SPEED: float = 6.8
const MOUNTED_SPEED: float = 13.5
const FOOT_TURN_SPEED: float = 10.0
const MOUNTED_TURN_SPEED: float = 5.2

const COMBO_MAX: int = 3
const COMBO_RESET_TIME: float = 1.25
const MELEE_RANGE: float = 3.2
const RANGED_RANGE: float = 22.0
const JUMP_SPEED: float = 9.0
const WING_SPEED: float = 8.0
const DASH_SPEED: float = 19.0
const DASH_TIME: float = 0.22
const SPRINT_SPEED: float = 10.5
const DASH_COST: float = 18.0
const SWITCH_COOLDOWN: float = 1.0
const EAT_COOLDOWN: float = 4.0
const MAX_STAMINA_REGEN: float = 20.0

@export var max_stamina: float = 100.0
@export var camera_distance: float = 8.5
@export var camera_height: float = 3.8
@export var game_data_node_path: NodePath = NodePath("/root/GameData")

# Etkin kahramanın canı
var health: float:
	get:
		return party[active]["hp"] if not party.is_empty() else 1.0
	set(value):
		if not party.is_empty():
			party[active]["hp"] = value
var max_health: float:
	get:
		return float(Heroes.LIST[active]["hp"]) * Progress.power()
var party: Array[Dictionary] = []
var active: int = 0
var stamina: float = 100.0
var kut: int = 50
var is_mounted: bool = false
var is_dead: bool = false

var glide_held: bool = false
var dash_held: bool = false

var _invulnerable_timer: float = 0.0
var _since_hit: float = 99.0
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _switch_timer: float = 0.0
var _eat_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO
var _air_jumped: bool = false
var _gliding: bool = false
var _wings: MeshInstance3D
var _slash_fx_timer: float = 0.0
var _cine: float = 0.0
var _swimming: bool = false
var _splash_timer: float = 0.0
var _shake_intensity: float = 0.0

var _camera_yaw: float = 0.0
var _camera_pitch: float = -0.32
var _move_touch_vector: Vector2 = Vector2.ZERO

var _visual_root: Node3D
var _tulpar_root: Node3D
var _models: Array[CharModel] = []
var _model: CharModel
var _step_timer: float = 0.0
var _horse_anim: AnimationPlayer
var _slash_arc: MeshInstance3D
var _dust_particles: CPUParticles3D
var _camera_pivot: Node3D
var _camera: Camera3D
var _game_data: Node


func _ready() -> void:
	add_to_group("player")
	for h: Dictionary in Heroes.LIST:
		party.append({"hp": float(h["hp"]) * Progress.power(), "energy": 0.0, "skill": 0.0})
	Progress.leveled.connect(func(_l: int) -> void: full_heal())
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
	full_heal()
	stamina = max_stamina
	velocity = Vector3.ZERO
	global_position = at
	_invulnerable_timer = 2.0
	_model.release()


func full_heal() -> void:
	for i: int in range(party.size()):
		party[i]["hp"] = float(Heroes.LIST[i]["hp"]) * Progress.power()
	_emit_stats()


func _emit_stats() -> void:
	stats_changed.emit(health, max_health, stamina, max_stamina, kut)


func switch_hero(index: int) -> bool:
	if index == active or index < 0 or index >= party.size() or is_dead or _switch_timer > 0.0:
		return false
	if float(party[index]["hp"]) <= 0.0:
		notice.emit("%s yaralı, yemek yiyip iyileştir." % Heroes.LIST[index]["name"])
		return false
	_show_hero(index)
	_switch_timer = SWITCH_COOLDOWN
	Fx.shock_ring(get_parent(), global_position, 2.2, Heroes.COLORS[Heroes.LIST[index]["element"]])
	Sfx.play("savur", -8.0)
	Progress.tutorial_hint("hero", "Kahraman değiştirmek için sağdaki yüz simgelerine dokun.")
	return true


func _show_hero(index: int) -> void:
	active = index
	for i: int in range(_models.size()):
		_models[i].visible = i == index
	_model = _models[index]
	_model.release()
	_combo_step = 0
	hero_changed.emit(index)
	_emit_stats()


# Yemek: buğday etkin kahramanı, kavun bütün takımı iyileştirir
func eat() -> bool:
	if is_dead or _eat_timer > 0.0:
		return false
	var wounded_party: bool = false
	for i: int in range(party.size()):
		if float(party[i]["hp"]) < float(Heroes.LIST[i]["hp"]) * Progress.power() * 0.6:
			wounded_party = wounded_party or i != active
	if health >= max_health and not wounded_party:
		notice.emit("Canın dolu.")
		return false
	if wounded_party and Progress.consume("kavun"):
		for i: int in range(party.size()):
			var top: float = float(Heroes.LIST[i]["hp"]) * Progress.power()
			party[i]["hp"] = minf(top, float(party[i]["hp"]) + top * 0.35)
		notice.emit("Kavun paylaşıldı: takım iyileşti.")
	elif Progress.consume("bugday"):
		health = minf(max_health, health + max_health * 0.4)
		notice.emit("Ekmek yendi: +%40 can.")
	elif Progress.consume("kavun"):
		health = minf(max_health, health + max_health * 0.6)
		notice.emit("Kavun yendi: +%60 can.")
	else:
		notice.emit("Yiyecek yok. Tarlaya ekin ek!")
		return false
	_eat_timer = EAT_COOLDOWN
	Sfx.play("altin")
	_emit_stats()
	return true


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
	for i: int in range(Heroes.LIST.size()):
		var h: Dictionary = Heroes.LIST[i]
		var m := CharModel.new()
		_visual_root.add_child(m)
		m.setup(h["model"], h["height"], h["tint"])
		m.visible = i == 0
		_models.append(m)
	_model = _models[0]

	_tulpar_root = Node3D.new()
	_tulpar_root.name = "Tulpar"
	_tulpar_root.visible = false
	add_child(_tulpar_root)
	_build_horse()


func _build_horse() -> void:
	var horse: Node3D = (load("res://assets/models/tulpar.glb") as PackedScene).instantiate()
	_tulpar_root.add_child(horse)
	_tulpar_root.add_child(CharModel.make_shadow(1.8))
	var box := AABB()
	for node: Node in horse.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.name.begins_with("Icosphere"):
			mi.visible = false
			continue
		var xform := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != horse:
			xform = (cur as Node3D).transform * xform
			cur = cur.get_parent()
		box = xform * mi.get_aabb() if box.size == Vector3.ZERO else box.merge(xform * mi.get_aabb())
	var k: float = 2.2 / maxf(0.01, box.size.y)
	horse.scale = Vector3.ONE * k
	horse.position.y = -box.position.y * k
	horse.rotation.y = PI
	var players: Array[Node] = horse.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_horse_anim = players[0] as AnimationPlayer
		for clip: String in _horse_anim.get_animation_list():
			if clip.contains("Gallop") or clip.contains("Idle"):
				_horse_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


func _play_horse(moving: bool) -> void:
	if _horse_anim == null:
		return
	var wanted: String = "Gallop" if moving else "Idle"
	for clip: String in _horse_anim.get_animation_list():
		if clip.ends_with("|" + wanted + "_AnimalArmature") or clip == wanted:
			if _horse_anim.current_animation != clip:
				_horse_anim.play(clip, 0.2)
			return


func _make_slash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(13):
		var t: float = float(i) / 12.0
		var a: float = lerpf(-1.3, 1.3, t)
		var dir := Vector3(sin(a), 0.0, -cos(a))
		st.set_color(Color(0.75, 0.93, 1.0, 0.0))
		st.add_vertex(dir * 1.0)
		st.set_color(Color(0.85, 0.97, 1.0, sin(t * PI) * 0.85))
		st.add_vertex(dir * 2.3)
	return st.commit()


func _make_slash_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _build_vfx() -> void:
	# Akkılıç savurma izi
	var slash_mesh := _make_slash_mesh()
	_slash_arc = MeshInstance3D.new()
	_slash_arc.name = "AkkilicSlashFX"
	_slash_arc.mesh = slash_mesh
	_slash_arc.position = Vector3(0.0, 1.1, 0.0)
	_slash_arc.visible = false
	_slash_arc.material_override = _make_slash_material()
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
	var dust_material := _make_material(Color(0.55, 0.46, 0.32, 0.4), 1.0, 0.0)
	dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_particles.material_override = dust_material
	_dust_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust_particles)

	# Havada süzülen ışık tozları
	var mote := QuadMesh.new()
	mote.size = Vector2(0.1, 0.1)
	var glow := _make_slash_material()
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.vertex_color_use_as_albedo = false
	glow.albedo_color = Color(1.0, 0.95, 0.65, 0.75)
	# Kare değil yumuşak nokta görünsün
	var dot := GradientTexture2D.new()
	dot.gradient = Gradient.new()
	dot.gradient.set_color(0, Color.WHITE)
	dot.gradient.set_color(1, Color(1, 1, 1, 0))
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	glow.albedo_texture = dot
	mote.material = glow
	var motes := CPUParticles3D.new()
	motes.mesh = mote
	motes.amount = 45
	motes.lifetime = 6.0
	motes.preprocess = 6.0
	motes.local_coords = false
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(14.0, 3.0, 14.0)
	motes.position.y = 3.0
	motes.direction = Vector3(1.0, 0.2, 0.3)
	motes.spread = 60.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.3
	motes.initial_velocity_max = 0.9
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)

	# Süzülme kanadı
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var root := Vector3(0.12 * side, 1.55, 0.3)
		var tip := Vector3(1.9 * side, 2.15, 0.6)
		var low := Vector3(1.25 * side, 1.15, 0.75)
		var mid := Vector3(0.5 * side, 0.95, 0.55)
		for tri: Array in [[root, tip, low], [root, low, mid]]:
			for v: Vector3 in tri:
				st.set_color(Color(0.35, 0.85, 0.95, 0.85) if v == tip else Color(0.95, 0.97, 1.0, 0.8))
				st.add_vertex(v)
	_wings = MeshInstance3D.new()
	_wings.mesh = st.commit()
	_wings.material_override = _make_slash_material()
	_wings.visible = false
	_visual_root.add_child(_wings)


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
	if is_dead or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.keycode == KEY_SPACE and not k.echo:
		if k.pressed:
			jump()
		glide_held = k.pressed
	elif k.keycode == KEY_SHIFT and not k.echo:
		if k.pressed:
			dash()
		dash_held = k.pressed
	elif k.pressed and not k.echo:
		match k.keycode:
			KEY_R: toggle_mount()
			KEY_J: attack()
			KEY_E: use_skill()
			KEY_Q: use_burst()
			KEY_H: eat()
			KEY_1: switch_hero(0)
			KEY_2: switch_hero(1)
			KEY_3: switch_hero(2)


func jump() -> bool:
	if is_dead or is_mounted:
		return false
	if is_on_floor() or _swimming:
		velocity.y = JUMP_SPEED
	elif not _air_jumped and stamina >= 8.0:
		# Havada ikinci zıplama kanatları açar
		_air_jumped = true
		stamina -= 8.0
		velocity.y = JUMP_SPEED * 0.9
	else:
		return false
	Sfx.play("savur", -12.0, 0.2)
	return true


func dash() -> bool:
	if is_dead or _dash_timer > 0.0 or stamina < DASH_COST:
		return false
	stamina -= DASH_COST
	_dash_timer = DASH_TIME
	_dash_dir = -_visual_root.global_transform.basis.z
	var input_vec: Vector2 = _input_vector()
	if input_vec.length_squared() > 0.01:
		_dash_dir = (Basis(Vector3.UP, _camera_yaw) * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
		_face(_dash_dir)
	_invulnerable_timer = maxf(_invulnerable_timer, 0.35)
	_model.act("Dodge_Forward", 0.35)
	Sfx.play("savur", -6.0, 0.2)
	Fx.sparks(get_parent(), global_position + Vector3(0.0, 0.5, 0.0), Heroes.COLORS[Heroes.LIST[active]["element"]], 10, 3.0)
	return true


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector3(0.0, velocity.y - GRAVITY * delta, 0.0)
		move_and_slide()
		return
	_update_timers(delta)
	_invulnerable_timer = maxf(0.0, _invulnerable_timer - delta)
	_since_hit += delta
	if _since_hit > 5.0 and health < max_health:
		health = minf(max_health, health + max_health * 0.03 * delta)
		_emit_stats()
	_update_movement(delta)
	_update_camera(delta)


func _update_timers(delta: float) -> void:
	_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	_switch_timer = maxf(0.0, _switch_timer - delta)
	_eat_timer = maxf(0.0, _eat_timer - delta)
	for h: Dictionary in party:
		h["skill"] = maxf(0.0, float(h["skill"]) - delta)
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


func _input_vector() -> Vector2:
	if _move_touch_vector.length_squared() >= 0.01:
		return _move_touch_vector
	var kx: float = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var ky: float = float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	return Vector2(kx, ky).limit_length(1.0)


func _face(dir: Vector3) -> void:
	_visual_root.rotation.y = atan2(-dir.x, -dir.z)
	_tulpar_root.rotation.y = _visual_root.rotation.y


func _update_movement(delta: float) -> void:
	var on_floor: bool = is_on_floor()
	if on_floor:
		_air_jumped = false
	else:
		velocity.y -= GRAVITY * delta

	# Derin suda yüzer
	_swimming = global_position.y < -2.2
	if _swimming:
		velocity.y = (-2.3 - global_position.y) * 5.0 if velocity.y < 3.0 else velocity.y
		_air_jumped = false
		_splash_timer -= delta
		if _splash_timer <= 0.0 and Vector2(velocity.x, velocity.z).length() > 1.0:
			_splash_timer = 0.3
			Fx.shock_ring(get_parent(), Vector3(global_position.x, -1.9, global_position.z), 1.3, Color(0.85, 0.97, 1.0, 0.7))

	_gliding = not on_floor and _air_jumped and glide_held and velocity.y < 0.0 and stamina > 0.0
	if _gliding:
		velocity.y = maxf(velocity.y, -1.8)
		stamina = maxf(0.0, stamina - 9.0 * delta)
	_wings.visible = _gliding

	var input_vec: Vector2 = _input_vector()
	var move_dir: Vector3 = (Basis(Vector3.UP, _camera_yaw) * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var is_moving: bool = move_dir.length_squared() > 0.01
	if is_moving:
		Progress.tutorial_hint("move", "Sol çubuğu sürükleyerek hareket et.")
	var sprinting: bool = dash_held and is_moving and on_floor and not is_mounted and stamina > 1.0
	var speed: float = MOUNTED_SPEED if is_mounted else FOOT_SPEED
	if _swimming:
		speed = 4.6
	elif _gliding:
		speed = WING_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
		stamina = maxf(0.0, stamina - 9.0 * delta)
	if not sprinting and not _gliding:
		stamina = minf(max_stamina, stamina + MAX_STAMINA_REGEN * delta)

	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_dir.x * DASH_SPEED
		velocity.z = _dash_dir.z * DASH_SPEED
	elif is_moving:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
		var turn: float = MOUNTED_TURN_SPEED if is_mounted else FOOT_TURN_SPEED
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-move_dir.x, -move_dir.z), minf(1.0, turn * delta))
		_tulpar_root.rotation.y = _visual_root.rotation.y
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 6.0 * delta)

	var clip: String = "Running_A" if is_moving and not is_mounted else "Idle"
	if not on_floor and not is_mounted:
		clip = "Jump_Idle"
	_model.set_locomotion(clip)
	_step_timer -= delta
	if is_moving and on_floor and _step_timer <= 0.0:
		_step_timer = 0.22 if is_mounted or sprinting else 0.3
		Sfx.play("adim", -6.0 if is_mounted else -12.0, 0.15)
	if is_mounted:
		_play_horse(is_moving)
	if _dust_particles != null:
		_dust_particles.emitting = is_moving and on_floor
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
	_cine = maxf(0.0, _cine - _delta)
	var zoom: float = 1.0 - 0.45 * clampf(_cine / 0.6, 0.0, 1.0)
	_camera.position = Vector3(0.0, 0.0, (camera_distance + (2.5 if is_mounted else 0.0)) * zoom) + shake_offset
	var worlds: Array[Node] = get_tree().get_nodes_in_group("world_bootstrap")
	if not worlds.is_empty() and worlds[0].has_method("get_terrain_height"):
		var cam_pos: Vector3 = _camera.global_position
		var min_y: float = float(worlds[0].call("get_terrain_height", cam_pos.x, cam_pos.z)) + 1.2
		if cam_pos.y < min_y:
			cam_pos.y = min_y
			_camera.global_position = cam_pos
	# Sur ya da ev araya girerse kamera yaklaşır
	var head: Vector3 = global_position + Vector3(0.0, 1.8, 0.0)
	var query := PhysicsRayQueryParameters3D.create(head, _camera.global_position, 0xFFFFFFFF, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] is StaticBody3D:
		_camera.global_position = (hit["position"] as Vector3).move_toward(head, 0.5)
	_camera.look_at(global_position + Vector3(0.0, 1.35, 0.0), Vector3.UP)


func add_camera_shake(amount: float) -> void:
	_shake_intensity = maxf(_shake_intensity, clampf(amount, 0.0, 0.45))


func toggle_mount() -> void:
	is_mounted = not is_mounted
	_tulpar_root.visible = is_mounted
	_visual_root.position.y = 1.05 if is_mounted else 0.0
	mount_state_changed.emit(is_mounted)


func _damage(mult: float = 1.0) -> int:
	var h: Dictionary = Heroes.LIST[active]
	var base: float = float(h["damage"])
	if _game_data != null:
		# Demircide bileme ve ongunlar bütün takıma işler
		base += float(_game_data.call("get_akkilic_total_damage")) - 24.0
	return int(base * Progress.power() * Progress.weapon_power(h["id"]) * mult)


func gain_energy(amount: float) -> void:
	party[active]["energy"] = minf(100.0, float(party[active]["energy"]) + amount)


func _hit(enemy: Node3D, damage: int, push: Vector3, element: String, energy: float = 6.0) -> void:
	if is_instance_valid(enemy) and enemy.is_in_group("enemies"):
		enemy.call("take_damage", damage, push, element)
		gain_energy(energy)


func _hit_area(center: Vector3, radius: float, damage: int, element: String, push: float, energy: float = 4.0) -> void:
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node3D
		var offset: Vector3 = enemy.global_position - center
		offset.y = 0.0
		if offset.length() <= radius + float(enemy.call("reach_bonus")):
			_hit(enemy, damage, offset.normalized() * push, element, energy)


func _aim(max_distance: float) -> Node3D:
	var enemy: Node3D = _find_nearest_enemy(max_distance)
	if enemy != null:
		var to: Vector3 = enemy.global_position - global_position
		_face(Vector3(to.x, 0.0, to.z).normalized())
	return enemy


func attack() -> bool:
	if is_dead or _attack_cooldown_timer > 0.0:
		return false
	Progress.tutorial_hint("attack", "Kılıç simgesine dokunarak saldır; art arda vuruşlar kombodur.")
	var h: Dictionary = Heroes.LIST[active]
	_attack_cooldown_timer = float(h["cooldown"])
	_combo_step = (_combo_step % COMBO_MAX) + 1
	_combo_reset_timer = COMBO_RESET_TIME
	var mult: float = 1.0 + 0.25 * float(_combo_step - 1)
	if not bool(h["ranged"]):
		const SWINGS: Array[String] = ["1H_Melee_Attack_Slice_Diagonal", "1H_Melee_Attack_Slice_Horizontal", "1H_Melee_Attack_Chop"]
		_model.act(SWINGS[_combo_step - 1], _attack_cooldown_timer)
		Sfx.play("savur")
		_aim(MELEE_RANGE + 1.8)
		_slash_arc.visible = true
		_slash_arc.rotation_degrees = Vector3(0.0, float(_combo_step - 2) * 18.0, float(_combo_step) * 12.0)
		_slash_fx_timer = 0.16
		add_camera_shake(0.08 + float(_combo_step) * 0.03)
		var forward: Vector3 = -_visual_root.global_transform.basis.z
		for node: Node in get_tree().get_nodes_in_group("enemies"):
			var enemy := node as Node3D
			var offset: Vector3 = enemy.global_position - global_position
			if offset.length() <= MELEE_RANGE + float(enemy.call("reach_bonus")) and forward.dot(offset.normalized()) >= -0.25:
				_hit(enemy, _damage(mult), offset.normalized() * 6.5, "")
		return true
	var fire: bool = h["element"] == "od"
	_model.act("Spellcast_Shoot" if fire else "2H_Ranged_Shoot", _attack_cooldown_timer)
	Sfx.play("firtina" if fire else "ok", -14.0 if fire else -4.0)
	var target: Node3D = _aim(RANGED_RANGE)
	var origin: Vector3 = global_position + Vector3(0.0, 1.4, 0.0)
	var goal: Vector3 = origin - _visual_root.global_transform.basis.z * RANGED_RANGE
	if target != null:
		goal = target.global_position + Vector3(0.0, 1.1, 0.0)
	_shoot(origin, goal, target, _damage(mult), "od" if fire else "")
	return true


func _shoot(origin: Vector3, goal: Vector3, target: Node3D, damage: int, element: String) -> void:
	var mesh: Mesh
	if element == "od":
		var ball := SphereMesh.new()
		ball.radius = 0.22
		ball.height = 0.44
		mesh = ball
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.08, 0.08, 0.9)
		mesh = box
	var tone: Color = Color(1.0, 0.55, 0.15) if element == "od" else Color(1.0, 0.85, 0.45)
	var shot := MeshInstance3D.new()
	shot.mesh = mesh
	shot.material_override = _make_material(tone, 0.4, 0.0, tone, 2.0)
	shot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(shot)
	shot.look_at_from_position(origin, goal, Vector3.UP)
	var tween := shot.create_tween()
	tween.tween_property(shot, "global_position", goal, origin.distance_to(goal) / 45.0)
	tween.tween_callback(func() -> void:
		if target != null and is_instance_valid(target):
			_hit(target, damage, (goal - origin).normalized() * 3.0, element)
		shot.queue_free())


func use_skill() -> bool:
	if is_dead or float(party[active]["skill"]) > 0.0:
		return false
	Progress.tutorial_hint("skill", "Yetenek simgesi dolunca dokun; her kahramanın gücü farklıdır.")
	var h: Dictionary = Heroes.LIST[active]
	party[active]["skill"] = h["skill_cd"]
	var target: Node3D = _aim(14.0)
	var spot: Vector3 = global_position - _visual_root.global_transform.basis.z * 5.0
	if target != null:
		spot = target.global_position
	notice.emit(str(h["skill"]))
	match h["element"]:
		"gok":
			# İleri atılıp yıldırımla vurur
			_dash_dir = -_visual_root.global_transform.basis.z
			_dash_timer = 0.16
			_invulnerable_timer = maxf(_invulnerable_timer, 0.4)
			_model.act("1H_Melee_Attack_Chop", 0.5)
			Fx.lightning(get_parent(), spot)
			Fx.shock_ring(get_parent(), spot, 4.5, Heroes.COLORS["gok"])
			_hit_area(spot, 4.5, _damage(1.9), "gok", 9.0, 9.0)
		"od":
			_model.act("Spellcast_Raise", 0.6)
			Fx.shock_ring(get_parent(), spot, 5.0, Heroes.COLORS["od"])
			Fx.sparks(get_parent(), spot + Vector3(0.0, 0.4, 0.0), Heroes.COLORS["od"], 30, 9.0)
			_hit_area(spot, 5.0, _damage(1.9), "od", 4.0, 9.0)
		"yel":
			_model.act("2H_Ranged_Shoot", 0.5)
			for i: int in range(3):
				Fx.shock_ring(get_parent(), spot + Vector3(0.0, i * 0.8, 0.0), 6.0 - i * 1.4, Heroes.COLORS["yel"])
			# Düşmanları merkeze çeker
			_hit_area(spot, 7.0, _damage(1.3), "yel", -11.0, 9.0)
	Sfx.play("firtina", -6.0, 0.1)
	add_camera_shake(0.2)
	return true


func use_burst() -> bool:
	if is_dead or float(party[active]["energy"]) < 100.0:
		return false
	party[active]["energy"] = 0.0
	var h: Dictionary = Heroes.LIST[active]
	var element: String = h["element"]
	burst_started.emit(str(h["name"]), str(h["burst"]))
	# Kısa ağır çekim ve yakın kamera
	_cine = 0.9
	Engine.time_scale = 0.35
	get_tree().create_timer(0.45, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)
	_invulnerable_timer = maxf(_invulnerable_timer, 1.2)
	_model.act("Spellcast_Raise", 0.9)
	Sfx.play("firtina", 0.0, 0.03)
	add_camera_shake(0.4)
	var target: Node3D = _find_nearest_enemy(18.0)
	var spot: Vector3 = target.global_position if target != null else global_position
	match element:
		"gok":
			Fx.shock_ring(get_parent(), global_position, 11.0, Heroes.COLORS["gok"])
			for i: int in range(4):
				var a: float = randf() * TAU
				Fx.lightning(get_parent(), global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(3.0, 9.0))
			for node: Node in get_tree().get_nodes_in_group("enemies"):
				if (node as Node3D).global_position.distance_to(global_position) <= 11.0:
					Fx.lightning(get_parent(), (node as Node3D).global_position)
			_hit_area(global_position, 11.0, _damage(3.6), "gok", 10.0, 0.0)
		"od":
			for i: int in range(5):
				var offset := Vector3.ZERO if i == 0 else Vector3(cos(i * TAU / 4.0), 0.0, sin(i * TAU / 4.0)) * 4.5
				get_tree().create_timer(0.18 * i).timeout.connect(_meteor.bind(spot + offset))
		"yel":
			for i: int in range(6):
				get_tree().create_timer(0.25 * i).timeout.connect(_arrow_rain.bind(spot))
	_emit_stats()
	return true


func _meteor(at: Vector3) -> void:
	_shoot(at + Vector3(2.0, 14.0, 2.0), at, null, 0, "od")
	get_tree().create_timer(0.33).timeout.connect(func() -> void:
		Fx.shock_ring(get_parent(), at, 4.5, Heroes.COLORS["od"])
		Fx.sparks(get_parent(), at + Vector3(0.0, 0.4, 0.0), Heroes.COLORS["od"], 24, 10.0)
		Sfx.play("toprak", -6.0)
		_hit_area(at, 4.5, _damage(2.0), "od", 5.0, 0.0))


func _arrow_rain(at: Vector3) -> void:
	for i: int in range(5):
		var p: Vector3 = at + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))
		_shoot(p + Vector3(0.0, 12.0, 0.0), p + Vector3(0.0, 0.05, 0.0), null, 0, "")
	Fx.shock_ring(get_parent(), at, 7.5, Heroes.COLORS["yel"])
	Sfx.play("ok")
	_hit_area(at, 7.5, _damage(0.9), "yel", 2.0, 0.0)


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO) -> void:
	if is_dead or _invulnerable_timer > 0.0:
		return
	_since_hit = 0.0
	health = maxf(0.0, health - amount)
	_model.flash(Color(1.0, 0.28, 0.2, 0.75))
	Sfx.play("yara")
	velocity += knockback
	add_camera_shake(0.28)
	if health <= 0.0:
		# Sıradaki sağlam kahraman devreye girer
		for i: int in range(party.size()):
			if float(party[i]["hp"]) > 0.0:
				notice.emit("%s düştü, %s savaşıyor!" % [Heroes.LIST[active]["name"], Heroes.LIST[i]["name"]])
				_show_hero(i)
				_invulnerable_timer = 1.5
				return
		is_dead = true
		_move_touch_vector = Vector2.ZERO
		dash_held = false
		glide_held = false
		_wings.visible = false
		_dust_particles.emitting = false
		_model.hold("Death_A")
		_emit_stats()
		player_defeated.emit()
		return
	_emit_stats()


func _find_nearest_enemy(max_distance: float) -> Node3D:
	var nearest: Node3D = null
	var nearest_dist: float = max_distance
	for enemy_node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := enemy_node as Node3D
		var dist: float = global_position.distance_to(enemy.global_position)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest = enemy
	return nearest
