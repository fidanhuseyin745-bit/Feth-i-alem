extends Node

const Sefer = preload("res://scripts/world/sefer.gd")
const KAYIT := "user://devlet.json"
const YERLER := {
    "otag": {"ad": "Han Otağı", "yer": Vector2(0, 0)},
    "tarla": {"ad": "Tarla", "yer": Vector2(20, 14)},
    "gok": {"ad": "Gök Oba", "yer": Vector2(-70, 20)},
    "kizil": {"ad": "Kızıl Oba", "yer": Vector2(70, 10)},
}
# [alis, satis]
const FIYAT := {
    "gok": {"bugday": [8, 6], "demir": [40, 34]},
    "kizil": {"bugday": [18, 15], "demir": [22, 18]},
}
const UNVAN := ["Alp", "Bey", "Han", "Kağan"]
const SINIR := [3, 6, 9, 12]
const RUTBE := ["Er", "Onbaşı", "Yüzbaşı"]
const HASAR := [8.0, 14.0, 22.0]

var akce := 100
var bugday := 0
var demir := 0
var unvan := 0
var fethedildi := false
var askerler: Array = []  # her askerin rutbesi
var birlikler: Array = []

var oyuncu: Node3D
var tarlalar: Array = []
var yakin := ""
var kapi_goruldu := false
var sayac := 0.0
var vergi := 0.0
var kayit_sayac := 0.0
var durum: Label
var panel: VBoxContainer

func _ready() -> void:
    var ui := CanvasLayer.new()
    ui.layer = 6
    add_child(ui)
    durum = Label.new()
    durum.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
    durum.offset_top = -40
    durum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    durum.add_theme_font_size_override("font_size", 20)
    durum.add_theme_color_override("font_outline_color", Color.BLACK)
    durum.add_theme_constant_override("outline_size", 8)
    ui.add_child(durum)
    panel = VBoxContainer.new()
    panel.position = Vector2(20, 165)
    ui.add_child(panel)
    while oyuncu == null:
        await get_tree().create_timer(0.5).timeout
        oyuncu = get_tree().get_first_node_in_group("player") as Node3D
    _yukle()
    for id in ["gok", "kizil"]:
        _oba_kur(id)
    _tarla_kur()
    for i in askerler.size():
        _asker_cikar(i)

func _yer(p: Vector2) -> Vector3:
    var d := get_tree().get_first_node_in_group("world_bootstrap")
    var y := 0.0
    if d and d.has_method("get_terrain_height"):
        y = float(d.call("get_terrain_height", p.x, p.y))
    return Vector3(p.x, y, p.y)

func _kutu(boyut: Vector3, yer: Vector3, renk: Color) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var b := BoxMesh.new()
    b.size = boyut
    mi.mesh = b
    var m := StandardMaterial3D.new()
    m.albedo_color = renk
    mi.material_override = m
    mi.position = yer
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    get_parent().add_child(mi)
    return mi

func _tabela(metin: String, yer: Vector3) -> void:
    var l := Label3D.new()
    l.text = metin
    l.font_size = 120
    l.outline_size = 24
    l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    l.position = yer
    get_parent().add_child(l)

func _oba_kur(id: String) -> void:
    var p: Vector2 = YERLER[id]["yer"]
    _tabela(YERLER[id]["ad"], _yer(p) + Vector3.UP * 7.0)
    var sahne := load("res://assets/models/otag.glb") as PackedScene
    if sahne == null:
        return
    for o in [Vector2(-9, -4), Vector2(9, -4), Vector2(0, -11)]:
        var cadir := sahne.instantiate() as Node3D
        get_parent().add_child(cadir)
        var kutu := AABB()
        var ilk := true
        for n in cadir.find_children("*", "MeshInstance3D", true, false):
            var b: AABB = cadir.global_transform.affine_inverse() * n.global_transform * n.get_aabb()
            kutu = b if ilk else kutu.merge(b)
            ilk = false
            n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            n.visibility_range_end = 120.0
        var s := 4.5 / maxf(kutu.size.y, 0.1)
        cadir.scale = Vector3.ONE * s
        cadir.position = _yer(p + o) - Vector3.UP * kutu.position.y * s

func _tarla_kur() -> void:
    var merkez: Vector2 = YERLER["tarla"]["yer"]
    _tabela("Tarla", _yer(merkez) + Vector3.UP * 3.5)
    for o in [Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
        var y := _yer(merkez + o)
        _kutu(Vector3(3.4, 0.2, 3.4), y + Vector3.UP * 0.05, Color(0.25, 0.14, 0.07))
        var ekin := _kutu(Vector3(2.8, 1.0, 2.8), y, Color(0.85, 0.68, 0.2))
        ekin.visible = false
        tarlalar.append({"ekin": ekin, "boy": -1.0, "taban": y.y})

func _asker_cikar(i: int) -> void:
    var a := Sefer.Asker.new()
    a.sira = Vector3((i % 4 - 1.5) * 1.6, 0.2, 2.5 + floorf(i / 4.0) * 1.6)
    a.position = oyuncu.global_position + a.sira
    a.hasar = HASAR[askerler[i]]
    get_parent().add_child(a)
    var l := Label3D.new()
    l.font_size = 40
    l.outline_size = 10
    l.position.y = 2.2
    l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    l.visibility_range_end = 15.0
    a.add_child(l)
    birlikler.append({"dugum": a, "yazi": l})
    _rutbe_goster(i)

func _rutbe_goster(i: int) -> void:
    var r: int = askerler[i]
    birlikler[i]["yazi"].text = RUTBE[r]
    birlikler[i]["dugum"].hasar = HASAR[r]
    birlikler[i]["dugum"].pivot.scale = Vector3.ONE * (1.0 + r * 0.08)

func _asker_tut() -> void:
    if akce < 60 or askerler.size() >= SINIR[unvan]:
        return
    akce -= 60
    askerler.append(0)
    _asker_cikar(askerler.size() - 1)

func _terfi() -> void:
    var en := -1
    for i in askerler.size():
        if askerler[i] < 2 and (en < 0 or askerler[i] < askerler[en]):
            en = i
    if en < 0:
        return
    var ucret: int = [100, 250][askerler[en]]
    var cevher: int = [2, 5][askerler[en]]
    if akce < ucret or demir < cevher:
        return
    akce -= ucret
    demir -= cevher
    askerler[en] += 1
    _rutbe_goster(en)

func _sart() -> String:
    match unvan:
        0: return "Bey ol: 3 asker, 400 akçe"
        1: return "Han ol: kale fethi, 1000 akçe"
        2: return "Kağan ol: 9 asker, 2500 akçe"
    return ""

func _yuksel() -> void:
    var bedel: int = [400, 1000, 2500, 0][unvan]
    var uygun := false
    match unvan:
        0: uygun = askerler.size() >= 3
        1: uygun = fethedildi
        2: uygun = askerler.size() >= 9
    if uygun and akce >= bedel:
        akce -= bedel
        unvan += 1

func _al(mal: String) -> void:
    var f: int = FIYAT[yakin][mal][0]
    if akce >= f:
        akce -= f
        set(mal, get(mal) + 1)

func _sat(mal: String) -> void:
    if get(mal) > 0:
        akce += FIYAT[yakin][mal][1]
        set(mal, get(mal) - 1)

func _ek() -> void:
    for t in tarlalar:
        if t["boy"] < 0.0 and akce >= 10:
            akce -= 10
            t["boy"] = 0.0
            t["ekin"].visible = true

func _bic() -> void:
    for t in tarlalar:
        if t["boy"] >= 1.0:
            bugday += 4
            t["boy"] = -1.0
            t["ekin"].visible = false

func _dugme(metin: String, is_: Callable) -> void:
    var b := Button.new()
    b.text = metin
    b.focus_mode = Control.FOCUS_NONE
    b.custom_minimum_size = Vector2(290, 54)
    b.pressed.connect(func() -> void:
        is_.call()
        _kaydet()
        _menu())
    panel.add_child(b)

func _menu() -> void:
    for c in panel.get_children():
        c.queue_free()
    if yakin == "otag":
        _dugme("Asker tut (60) %d/%d" % [askerler.size(), SINIR[unvan]], _asker_tut)
        _dugme("Terfi (100+2 / 250+5 demir)", _terfi)
        if unvan < 3:
            _dugme(_sart(), _yuksel)
    elif yakin == "tarla":
        _dugme("Ek (tarla başı 10 akçe)", _ek)
        _dugme("Hasat et", _bic)
    elif FIYAT.has(yakin):
        for mal in ["bugday", "demir"]:
            var ad: String = "buğday" if mal == "bugday" else "demir"
            _dugme("Al: %s (%d)" % [ad, FIYAT[yakin][mal][0]], _al.bind(mal))
            _dugme("Sat: %s (%d)" % [ad, FIYAT[yakin][mal][1]], _sat.bind(mal))

func _process(delta: float) -> void:
    if oyuncu == null or tarlalar.is_empty():
        return
    for t in tarlalar:
        if t["boy"] >= 0.0:
            t["boy"] = minf(1.0, t["boy"] + delta / 60.0)
            var h: float = 0.1 + t["boy"] * 0.8
            t["ekin"].scale.y = h
            t["ekin"].position.y = t["taban"] + h * 0.5
    if fethedildi:
        vergi += delta
        if vergi >= 60.0:
            vergi = 0.0
            akce += 25
    kayit_sayac += delta
    if kayit_sayac >= 10.0:
        kayit_sayac = 0.0
        _kaydet()
    sayac -= delta
    if sayac > 0.0:
        return
    sayac = 0.3
    _tara()
    var yeni := ""
    var konum := Vector2(oyuncu.global_position.x, oyuncu.global_position.z)
    for id in YERLER:
        if konum.distance_to(YERLER[id]["yer"]) < 9.0:
            yeni = id
    if yeni != yakin:
        yakin = yeni
        _menu()
    durum.text = "%s  |  Akçe %d  Buğday %d  Demir %d  |  Gök Oba %dm (batı)  Kızıl Oba %dm (doğu)" % [
        UNVAN[unvan], akce, bugday, demir,
        int(konum.distance_to(YERLER["gok"]["yer"])), int(konum.distance_to(YERLER["kizil"]["yer"]))]

func _tara() -> void:
    var kale := Vector3(0, 0, -65)
    var kalan := 0
    var kapi: Node = null
    for e in get_tree().get_nodes_in_group("enemies"):
        if e.has_signal("kirildi"):
            kapi = e
        elif e.global_position.distance_to(kale) < 30.0:
            kalan += 1
        if e.has_signal("enemy_defeated") and not e.has_meta("odul"):
            e.set_meta("odul", true)
            e.enemy_defeated.connect(func(_tur, _xp, altin) -> void: akce += altin)
    if kapi:
        kapi_goruldu = true
        if fethedildi:
            kapi.queue_free()
    elif kapi_goruldu and kalan == 0 and not fethedildi:
        fethedildi = true
        _kaydet()

func _kaydet() -> void:
    var f := FileAccess.open(KAYIT, FileAccess.WRITE)
    if f:
        f.store_string(JSON.stringify({"akce": akce, "bugday": bugday, "demir": demir,
            "unvan": unvan, "fethedildi": fethedildi, "askerler": askerler}))

func _yukle() -> void:
    if not FileAccess.file_exists(KAYIT):
        return
    var v = JSON.parse_string(FileAccess.get_file_as_string(KAYIT))
    if not v is Dictionary:
        return
    akce = int(v.get("akce", 100))
    bugday = int(v.get("bugday", 0))
    demir = int(v.get("demir", 0))
    unvan = clampi(int(v.get("unvan", 0)), 0, 3)
    fethedildi = bool(v.get("fethedildi", false))
    askerler = v.get("askerler", []).map(func(r): return clampi(int(r), 0, 2))

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_PAUSED and oyuncu:
        _kaydet()
