extends Node3D

const KEYS := {
	"idle": ["idle", "idle_loop", "idle_sword"],
	"walk": ["walk", "walk_loop", "walking_a"],
	"run": ["run", "running_a", "jog_fwd_loop"],
	"attack": ["sword_slash", "sword_attack", "attack", "slash", "punch"],
	"hit": ["hitrecieve", "hitreact", "hit_a", "hit"],
	"death": ["death", "death_a", "death01"],
}

var anim: AnimationPlayer
var clips := {}
var meshes: Array[MeshInstance3D] = []
var busy := false
var dead := false

# hide_root: eski kutu/silindirlerin bulundugu dugum
# foot_y: ayaklarin yerel yuksekligi (govde merkezi orijinse orn. -0.9)
func setup(path: String, height: float, hide_root: Node, yaw := 180.0,
		foot_y := 0.0, hide_parts: Array = []) -> bool:
	var scene := load(path) as PackedScene
	if scene == null:
		push_warning("Model yuklenemedi: " + path)
		return false

	_hide_old(hide_root)
	_hide_old.call_deferred(hide_root)
	get_tree().create_timer(0.5).timeout.connect(_hide_old.bind(hide_root))

	var model := scene.instantiate() as Node3D
	add_child(model)
	rotation_degrees.y = yaw

	var box := AABB()
	var first := true
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if String(m.name) in hide_parts:
			m.visible = false
			continue
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meshes.append(m)
		var xf := Transform3D.IDENTITY
		var n: Node = m
		while n != model:
			if n is Node3D:
				xf = n.transform * xf
			n = n.get_parent()
		var b: AABB = xf * m.get_aabb()
		box = b if first else box.merge(b)
		first = false

	if box.size.y > 0.001:
		var s := height / box.size.y
		model.scale = Vector3.ONE * s
		model.position.y = foot_y - box.position.y * s

	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		anim = players[0]
		for key in KEYS:
			clips[key] = _find_clip(KEYS[key])
		for key in ["idle", "walk", "run"]:
			if clips[key] != "":
				anim.get_animation(clips[key]).loop_mode = Animation.LOOP_LINEAR
		anim.animation_finished.connect(_on_finished)
		_play("idle")
	return true

func _hide_old(hide_root: Node) -> void:
	if not is_instance_valid(hide_root):
		return
	for m in hide_root.find_children("*", "MeshInstance3D", true, false):
		if m in meshes or m.is_in_group("keep_visible"):
			continue
		m.layers = 0
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _find_clip(keys: Array) -> String:
	var list := anim.get_animation_list()
	for k in keys:
		for a in list:
			if a.to_lower().get_slice("|", a.get_slice_count("|") - 1) == k:
				return a
	for k in keys:
		for a in list:
			if k in a.to_lower():
				return a
	return ""

func _play(key: String, speed := 1.0) -> void:
	if anim and clips.get(key, "") != "":
		anim.play(clips[key], 0.15, speed)

func update_locomotion(speed: float, run_at := 3.5) -> void:
	if busy or dead:
		return
	_play("run" if speed > run_at else ("walk" if speed > 0.2 else "idle"))

# duration > 0 ise animasyon mevcut saldiri suresine uydurulur
func play_once(key: String, duration := 0.0) -> void:
	if dead or anim == null or clips.get(key, "") == "":
		return
	busy = true
	var speed := 1.0
	if duration > 0.0:
		speed = anim.get_animation(clips[key]).length / duration
	anim.stop()
	_play(key, speed)

func die() -> void:
	play_once("death")
	dead = true

func _on_finished(_name: StringName) -> void:
	busy = false

func flash() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 0.2, 0.2, 0.5)
	for m in meshes:
		m.material_overlay = mat
	await get_tree().create_timer(0.1).timeout
	for m in meshes:
		if is_instance_valid(m):
			m.material_overlay = null

func attach_weapon(path: String, bone: String) -> void:
	var found := find_children("*", "Skeleton3D", true, false)
	if found.is_empty() or found[0].find_bone(bone) < 0:
		return
	var hand := BoneAttachment3D.new()
	found[0].add_child(hand)
	hand.bone_name = bone
	hand.add_child(load(path).instantiate())
