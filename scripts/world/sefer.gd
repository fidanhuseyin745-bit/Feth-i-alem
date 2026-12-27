extends Node3D

const ASKER_SAYISI := 0  # FPS duserse azalt
const TOP_YERLERI := [Vector2(-6, -39), Vector2(6, -39)]

class Asker extends CharacterBody3D:
    const Gorsel = preload("res://scripts/common/character_visual.gd")
    var sira := Vector3.ZERO
    var gorsel: Node3D
    var pivot: Node3D
    var bekle := 0.0
    var hasar := 8.0

    func _ready() -> void:
        add_to_group("allies")
        collision_layer = 0
        var cs := CollisionShape3D.new()
        var k := CapsuleShape3D.new()
        k.radius = 0.4
        k.height = 1.8
        cs.shape = k
        cs.position.y = 0.9
        add_child(cs)
        pivot = Node3D.new()
        add_child(pivot)
        gorsel = Gorsel.new()
        pivot.add_child(gorsel)
        gorsel.setup("res://assets/models/hero_knight.glb", 1.7, gorsel, 180.0, 0.0,
            ["1H_Sword_Offhand", "2H_Sword", "Badge_Shield", "Rectangle_Shield", "Spike_Shield"])

    func _physics_process(delta: float) -> void:
        var oyuncu := get_tree().get_first_node_in_group("player") as Node3D
        if oyuncu == null:
            return
        bekle = maxf(0.0, bekle - delta)
        if global_position.distance_to(oyuncu.global_position) > 30.0:
            global_position = oyuncu.global_position + sira

        var hedef: Node3D = null
        var en := 12.0
        for d in get_tree().get_nodes_in_group("enemies"):
            var uzak: float = global_position.distance_to(d.global_position)
            if uzak < en:
                en = uzak
                hedef = d

        var nokta := oyuncu.global_position + sira
        var dur := 0.6
        if hedef:
            nokta = hedef.global_position
            dur = 2.6
        var yol := nokta - global_position
        yol.y = 0.0
        var hiz := Vector3.ZERO
        if yol.length() > dur:
            hiz = yol.normalized() * (6.0 if yol.length() > 4.0 else 3.0)
        elif hedef and bekle <= 0.0:
            bekle = 1.5
            gorsel.play_once("attack", 0.6)
            hedef.take_damage(hasar, Vector3.ZERO)
        if yol.length() > 0.3:
            pivot.rotation.y = lerp_angle(pivot.rotation.y, atan2(-yol.x, -yol.z), minf(1.0, 10.0 * delta))

        velocity.x = hiz.x
        velocity.z = hiz.z
        velocity.y = 0.0 if is_on_floor() else velocity.y - 24.0 * delta
        move_and_slide()
        var dunya := get_tree().get_first_node_in_group("world_bootstrap")
        if dunya and dunya.has_method("get_terrain_height"):
            var y := float(dunya.call("get_terrain_height", global_position.x, global_position.z))
            if global_position.y < y:
                global_position.y = y
                velocity.y = 0.0
        gorsel.update_locomotion(Vector2(velocity.x, velocity.z).length())

class Top extends Node3D:
    var namlu: Node3D
    var bekle := 0.0

    func _parca(ust: Node3D, r: float, boy: float, yer: Vector3, aci: Vector3, renk: Color) -> void:
        var mi := MeshInstance3D.new()
        var c := CylinderMesh.new()
        c.top_radius = r
        c.bottom_radius = r
        c.height = boy
        c.radial_segments = 8
        mi.mesh = c
        var m := StandardMaterial3D.new()
        m.albedo_color = renk
        mi.material_override = m
        mi.position = yer
        mi.rotation_degrees = aci
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        ust.add_child(mi)

    func _ready() -> void:
        namlu = Node3D.new()
        namlu.position.y = 0.8
        add_child(namlu)
        _parca(namlu, 0.3, 1.8, Vector3(0, 0, -0.3), Vector3(90, 0, 0), Color(0.15, 0.15, 0.17))
        for x in [-0.5, 0.5]:
            _parca(self, 0.5, 0.15, Vector3(x, 0.5, 0), Vector3(0, 0, 90), Color(0.3, 0.18, 0.08))

    func _process(delta: float) -> void:
        bekle = maxf(0.0, bekle - delta)
        var oyuncu := get_tree().get_first_node_in_group("player") as Node3D
        if bekle > 0.0 or oyuncu == null or global_position.distance_to(oyuncu.global_position) > 15.0:
            return
        var hedef: Node3D = null
        var en := 30.0
        for d in get_tree().get_nodes_in_group("enemies"):
            var uzak: float = global_position.distance_to(d.global_position)
            if uzak < en:
                en = uzak
                hedef = d
        if hedef == null:
            return
        bekle = 4.0
        var son := hedef.global_position
        namlu.look_at(Vector3(son.x, namlu.global_position.y, son.z), Vector3.UP)
        var gulle := MeshInstance3D.new()
        var s := SphereMesh.new()
        s.radius = 0.25
        s.height = 0.5
        s.radial_segments = 8
        s.rings = 4
        gulle.mesh = s
        add_child(gulle)
        gulle.global_position = namlu.global_position
        var t := gulle.create_tween()
        t.tween_property(gulle, "global_position", son + Vector3.UP, 0.6)
        t.tween_callback(func() -> void:
            for d in get_tree().get_nodes_in_group("enemies"):
                if d.global_position.distance_to(son) < 3.0:
                    d.take_damage(40.0, Vector3.ZERO)
            gulle.queue_free())

func _ready() -> void:
    var oyuncu: Node3D = null
    while oyuncu == null:
        await get_tree().create_timer(0.5).timeout
        oyuncu = get_tree().get_first_node_in_group("player") as Node3D
    for i in ASKER_SAYISI:
        var a := Asker.new()
        a.sira = Vector3((i % 3 - 1) * 1.8, 0.2, 2.5 + floorf(i / 3.0) * 1.8)
        a.position = oyuncu.global_position + a.sira
        add_child(a)
    var dunya := get_tree().get_first_node_in_group("world_bootstrap")
    for p in TOP_YERLERI:
        var top := Top.new()
        var y := 0.0
        if dunya and dunya.has_method("get_terrain_height"):
            y = float(dunya.call("get_terrain_height", p.x, p.y))
        top.position = Vector3(p.x, y, p.y)
        add_child(top)
