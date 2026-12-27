extends Node3D

const EnemyAI = preload("res://scripts/combat/enemy_ai.gd")
const KONUM := Vector2(0, -65)  # kalenin yeri (x, z)
const YARI := 14.0

class Kapi extends StaticBody3D:
    signal kirildi
    var can := 200.0
    var yazi: Label3D

    func take_damage(amount: float, _knockback: Vector3 = Vector3.ZERO) -> void:
        if can <= 0.0:
            return
        can -= amount
        yazi.text = "KAPI %d" % int(maxf(can, 0.0))
        if can > 0.0:
            return
        remove_from_group("enemies")
        collision_layer = 0
        yazi.visible = false
        var t := create_tween()
        t.tween_property(self, "position:y", position.y - 4.5, 1.2)
        t.tween_callback(queue_free)
        kirildi.emit()

var _dunya: Node
var _tas: StandardMaterial3D
var _disler: Array[Transform3D] = []

func _ready() -> void:
    position = Vector3(KONUM.x, 0, KONUM.y)
    _dunya = get_tree().get_first_node_in_group("world_bootstrap")
    _tas = _boya(Color(0.45, 0.40, 0.34))

    for i in range(-3, 4):
        var o := i * 4.0
        _duvar(Vector2(o, -YARI), 0.0)
        _duvar(Vector2(-YARI, o), 90.0)
        _duvar(Vector2(YARI, o), 90.0)
        if i != 0:
            _duvar(Vector2(o, YARI), 0.0)
    for x in [-YARI, YARI]:
        for z in [-YARI, YARI]:
            var h := _yer(x, z)
            _blok(self, Vector3(x, h + 2.5, z), Vector3(4, 9, 4), _tas)
    _mazgallar()
    _kapi_kur()

func _yer(x: float, z: float) -> float:
    if _dunya and _dunya.has_method("get_terrain_height"):
        return float(_dunya.call("get_terrain_height", KONUM.x + x, KONUM.y + z))
    return 0.0

func _boya(renk: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = renk
    m.roughness = 0.95
    return m

func _mesh(boyut: Vector3, mat: Material) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var b := BoxMesh.new()
    b.size = boyut
    mi.mesh = b
    mi.material_override = mat
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return mi

func _carpisma(govde: CollisionObject3D, boyut: Vector3) -> void:
    var cs := CollisionShape3D.new()
    var s := BoxShape3D.new()
    s.size = boyut
    cs.shape = s
    govde.add_child(cs)

func _blok(ust: Node, yer: Vector3, boyut: Vector3, mat: Material, aci := 0.0) -> void:
    var govde := StaticBody3D.new()
    govde.position = yer
    govde.rotation_degrees.y = aci
    govde.add_child(_mesh(boyut, mat))
    _carpisma(govde, boyut)
    ust.add_child(govde)

func _duvar(p: Vector2, aci: float) -> void:
    var h := _yer(p.x, p.y)
    _blok(self, Vector3(p.x, h + 1.0, p.y), Vector3(4, 6, 1.2), _tas, aci)
    var taban := Basis(Vector3.UP, deg_to_rad(aci))
    for d in [-1.0, 1.0]:
        var yer: Vector3 = Vector3(p.x, h + 4.4, p.y) + taban * Vector3(d, 0, 0)
        _disler.append(Transform3D(taban, yer))

func _mazgallar() -> void:
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    var b := BoxMesh.new()
    b.size = Vector3(1.0, 0.8, 1.2)
    mm.mesh = b
    mm.instance_count = _disler.size()
    for i in _disler.size():
        mm.set_instance_transform(i, _disler[i])
    var mi := MultiMeshInstance3D.new()
    mi.multimesh = mm
    mi.material_override = _tas
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mi)

func _kapi_kur() -> void:
    var kapi := Kapi.new()
    kapi.position = Vector3(0, _yer(0, YARI), YARI)
    var tahta := _mesh(Vector3(4, 4, 0.6), _boya(Color(0.30, 0.17, 0.08)))
    tahta.position.y = 2.0
    kapi.add_child(tahta)
    _carpisma(kapi, Vector3(4, 8, 0.8))
    kapi.yazi = Label3D.new()
    kapi.yazi.text = "KAPI 200"
    kapi.yazi.position.y = 5.0
    kapi.yazi.font_size = 96
    kapi.yazi.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    kapi.add_child(kapi.yazi)
    kapi.add_to_group("enemies")
    kapi.kirildi.connect(_garnizon)
    add_child(kapi)

func _garnizon() -> void:
    for p in [Vector2(-6, 4), Vector2(6, 4), Vector2(-6, -2), Vector2(6, -2)]:
        _dusman(p, EnemyAI.EnemyType.BOZKIR_HAYDUDU)
    _dusman(Vector2(0, -8), EnemyAI.EnemyType.TEPEGOZ_BOSS)

func _dusman(p: Vector2, tur: int) -> void:
    var d := EnemyAI.new()
    d.enemy_type = tur
    d.position = Vector3(p.x, _yer(p.x, p.y) + 0.3, p.y)
    add_child(d)
