extends Node3D

const M := "res://assets/models/"
const BOLGE := 30.0

var rng := RandomNumberGenerator.new()
var sesler := {}
var oyuncu: Node3D
var can := 0.0
var adim := 0.0
var tara := 0.0

func _ready() -> void:
    rng.seed = 1071
    for ad in ["CommonTree_1", "CommonTree_2", "CommonTree_3", "Pine_1", "Pine_2"]:
        _sacil(ad, 12, 5.0, 8.0, 80.0)
    _sacil("DeadTree_1", 6, 4.0, 5.5, 70.0)
    for ad in ["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"]:
        _sacil(ad, 16, 0.5, 1.6, 55.0)
    _sacil("Bush_Common", 50, 0.6, 1.1, 45.0)
    _sacil("Grass_Common_Short", 350, 0.3, 0.5, 30.0)
    _sacil("Grass_Wispy_Short", 250, 0.3, 0.55, 30.0)
    _oba(Vector2(-70, 20))
    _oba(Vector2(70, 10))

func _yer(x: float, z: float) -> float:
    var w := get_parent()
    if w.has_method("get_terrain_height"):
        return w.get_terrain_height(x, z)
    return 0.0

func _bos(p: Vector2) -> bool:
    if p.length() < 14.0 or p.distance_to(Vector2(0, -65)) < 24.0:
        return false
    if p.distance_to(Vector2(-70, 20)) < 13.0 or p.distance_to(Vector2(70, 10)) < 13.0:
        return false
    if p.distance_to(Vector2(20, 14)) < 10.0:
        return false
    return not (absf(p.x) < 7.0 and p.y < 0.0 and p.y > -65.0)

func _parcalar(n: Node, t: Transform3D, liste: Array) -> void:
    if n is Node3D:
        t = t * n.transform
    if n is MeshInstance3D and n.mesh:
        liste.append([n.mesh, t])
    for c in n.get_children():
        _parcalar(c, t, liste)

func _kutu(liste: Array) -> AABB:
    var k: AABB = liste[0][1] * liste[0][0].get_aabb()
    for e in liste:
        k = k.merge(e[1] * e[0].get_aabb())
    return k

func _sacil(ad: String, adet: int, kisa: float, uzun: float, menzil: float) -> void:
    var yol := M + "doga/" + ad + ".gltf"
    if not ResourceLoader.exists(yol):
        return
    var ornek: Node = load(yol).instantiate()
    var liste: Array = []
    _parcalar(ornek, Transform3D.IDENTITY, liste)
    ornek.free()
    if liste.is_empty():
        return
    var kutu := _kutu(liste)
    var bolgeler := {}
    var n := 0
    var deneme := 0
    while n < adet and deneme < adet * 4:
        deneme += 1
        var p := Vector2(rng.randf_range(-85, 85), rng.randf_range(-90, 70))
        if not _bos(p):
            continue
        n += 1
        var s := rng.randf_range(kisa, uzun) / maxf(kutu.size.y, 0.01)
        var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
        var yer := Vector3(p.x, _yer(p.x, p.y) - kutu.position.y * s, p.y)
        var anahtar := Vector2i((p / BOLGE).floor())
        if not bolgeler.has(anahtar):
            bolgeler[anahtar] = []
        bolgeler[anahtar].append(Transform3D(b, yer))
    for anahtar in bolgeler:
        var orta := Vector3((anahtar.x + 0.5) * BOLGE, 0, (anahtar.y + 0.5) * BOLGE)
        for e in liste:
            var mm := MultiMesh.new()
            mm.transform_format = MultiMesh.TRANSFORM_3D
            mm.mesh = e[0]
            mm.instance_count = bolgeler[anahtar].size()
            for i in mm.instance_count:
                var x: Transform3D = bolgeler[anahtar][i]
                x.origin -= orta
                mm.set_instance_transform(i, x * e[1])
            var mi := MultiMeshInstance3D.new()
            mi.multimesh = mm
            mi.position = orta
            mi.visibility_range_end = menzil
            mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            add_child(mi)

func _koy(dosya: String, p: Vector2, boy: float, aci: float) -> void:
    for uz in [".glb", ".gltf"]:
        var yol: String = M + dosya + uz
        if not ResourceLoader.exists(yol):
            continue
        var o: Node3D = load(yol).instantiate()
        var liste: Array = []
        _parcalar(o, Transform3D.IDENTITY, liste)
        if not liste.is_empty():
            var kutu := _kutu(liste)
            var s := boy / maxf(kutu.size.y, 0.01)
            o.scale *= s
            o.rotation.y = aci
            o.position = Vector3(p.x, _yer(p.x, p.y) - kutu.position.y * s, p.y)
        add_child(o)
        return

func _oba(m: Vector2) -> void:
    _koy("oba/tent", m + Vector2(-7, -4), 2.8, 0.9)
    _koy("oba/tent", m + Vector2(7, -4), 2.8, -0.9)
    _koy("oba/tent", m + Vector2(0, -9), 3.0, 0.0)
    _koy("oba/campfire-pit", m + Vector2(3, 3), 0.4, 0.0)
    _koy("oba/barrel", m + Vector2(-5, 2), 1.0, 0.0)
    _koy("oba/chest", m + Vector2(-4, -6), 0.7, 0.5)
    _koy("oba/workbench-anvil", m + Vector2(6, 2), 1.0, -0.6)
    _koy("oba/signpost", m + Vector2(2, 9), 2.0, 3.14)
    _koy("yapi/Prop_Wagon", m + Vector2(-8, 5), 1.8, 0.7)
    _koy("yapi/Prop_Crate", m + Vector2(-6, 7), 0.9, 0.3)
    for i in 4:
        _koy("yapi/Prop_WoodenFence_Single", m + Vector2(-9 + i * 2.2, 11), 1.0, 0.0)

func _cal(ad: String, db: float = 0.0) -> void:
    if not sesler.has(ad):
        var yol := "res://assets/audio/" + ad + ".ogg"
        if not ResourceLoader.exists(yol):
            return
        var a := AudioStreamPlayer.new()
        a.stream = load(yol)
        add_child(a)
        sesler[ad] = a
    sesler[ad].volume_db = db
    sesler[ad].pitch_scale = randf_range(0.92, 1.08)
    sesler[ad].play()

func _bagla() -> void:
    for d in get_tree().get_nodes_in_group("enemies"):
        if d.has_meta("sesli"):
            continue
        d.set_meta("sesli", true)
        if d.has_signal("enemy_damaged"):
            d.enemy_damaged.connect(func(_a, _b): _cal("impactMetal_medium_00" + str(randi() % 2), -4.0))
        if d.has_signal("enemy_defeated"):
            d.enemy_defeated.connect(func(_a, _b, _c): _cal("handleCoins"))
        if d.has_signal("kirildi"):
            d.kirildi.connect(func(): _cal("impactWood_heavy_000", 3.0))

func _process(delta: float) -> void:
    tara -= delta
    if tara <= 0.0:
        tara = 1.0
        _bagla()
    if not is_instance_valid(oyuncu):
        oyuncu = get_tree().get_first_node_in_group("player")
        if oyuncu:
            can = oyuncu.health
        return
    var simdi: float = oyuncu.health
    if simdi < can:
        _cal("impactPunch_medium_000")
    can = simdi
    var v: Vector3 = oyuncu.velocity
    adim -= delta
    if Vector2(v.x, v.z).length() > 1.0 and adim <= 0.0:
        adim = 0.36
        _cal("footstep_grass_00" + str(randi() % 3), -10.0)
