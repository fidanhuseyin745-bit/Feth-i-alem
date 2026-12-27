extends Node3D

const KEYS := {
    "idle": ["idle", "idle_loop", "idle_sword"],
    "walk": ["walking_a", "walk", "walk_loop"],
    "run": ["running_a", "run", "jog_fwd_loop"],
    "attack": ["1h_melee_attack_slice_diagonal", "sword_slash", "sword_attack", "attack", "slash", "punch"],
    "block": ["blocking", "block", "sword_block"],
    "hit": ["hit_a", "hitrecieve", "hitreact", "hit"],
    "death": ["death_a", "death", "death01"],
}

var anim: AnimationPlayer
var clips := {}
var meshes: Array[MeshInstance3D] = []
var busy := false
var dead := false
var blocking := false
var _body: CharacterBody3D
var _foot := 0.0
var _world: Node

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

    for node in model.find_children("*", "MeshInstance3D", true, false):
        var m := node as MeshInstance3D
        if String(m.name) in hide_parts:
            m.visible = false
            continue
        m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        meshes.append(m)

    # Boy olcumunde silahlar degil, iskelete bagli govde parcalari kullanilir
    var pool: Array = meshes.filter(func(x): return x.skin != null)
    if pool.is_empty():
        pool = meshes
    var box := AABB()
    var first := true
    for m in pool:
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

    _find_body()

    var players := model.find_children("*", "AnimationPlayer", true, false)
    if not players.is_empty():
        anim = players[0]
        for key in KEYS:
            clips[key] = _find_clip(KEYS[key])
        for key in ["idle", "walk", "run", "block"]:
            if clips[key] != "":
                anim.get_animation(clips[key]).loop_mode = Animation.LOOP_LINEAR
        anim.animation_finished.connect(_on_finished)
        _play("idle")
    return true

func _find_body() -> void:
    var n: Node = get_parent()
    while n and not n is CharacterBody3D:
        n = n.get_parent()
    _body = n as CharacterBody3D
    if _body == null:
        return
    for c in _body.get_children():
        var cs := c as CollisionShape3D
        if cs == null or cs.shape == null:
            continue
        if cs.shape is CapsuleShape3D or cs.shape is CylinderShape3D:
            _foot = cs.position.y - cs.shape.height * 0.5
        elif cs.shape is BoxShape3D:
            _foot = cs.position.y - cs.shape.size.y * 0.5
        elif cs.shape is SphereShape3D:
            _foot = cs.position.y - cs.shape.radius
        return

# Ayaklari zemine oturtur
func _physics_process(_delta: float) -> void:
    if _body == null:
        return
    if not is_instance_valid(_world):
        _world = get_tree().get_first_node_in_group("world_bootstrap")
    var offset := _foot
    if _world and _world.has_method("get_terrain_height"):
        var p := _body.global_position
        var diff: float = float(_world.call("get_terrain_height", p.x, p.z)) - (p.y + _foot)
        if absf(diff) < 0.8:
            offset += diff
    position.y = offset / (get_parent() as Node3D).global_transform.basis.get_scale().y

func _hide_old(root: Node) -> void:
    if not is_instance_valid(root):
        return
    for m in root.find_children("*", "MeshInstance3D", true, false):
        if is_ancestor_of(m) or m.is_in_group("keep_visible"):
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
    if busy or dead or blocking:
        return
    _play("run" if speed > run_at else ("walk" if speed > 0.2 else "idle"))

func play_once(key: String, duration := 0.0) -> void:
    if dead or anim == null or clips.get(key, "") == "":
        return
    if key == "hit" and busy:
        return
    busy = true
    var a := anim.get_animation(clips[key])
    a.loop_mode = Animation.LOOP_NONE
    var speed := a.length / duration if duration > 0.0 else 1.0
    anim.stop()
    _play(key, speed)

func set_block(on: bool) -> void:
    if dead or blocking == on:
        return
    blocking = on
    busy = false
    _play("block" if on else "idle")

func die() -> void:
    if dead:
        return
    blocking = false
    busy = false
    play_once("death", 1.2)
    dead = true

func revive() -> void:
    dead = false
    busy = false
    blocking = false
    _play("idle")

func _on_finished(_name: StringName) -> void:
    busy = false
    if blocking and not dead:
        _play("block")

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
