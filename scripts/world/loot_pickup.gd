extends Node3D

## Yerde kalan, dokunularak alınabilen düşman ganimeti.

var loot_kind: String = "gold"
var amount: int = 1
var reach: float = 3.5
var _life: float = 75.0
var _taken: bool = false


func _ready() -> void:
	add_to_group("interactables")
	var mesh := SphereMesh.new()
	mesh.radius = 0.32 if loot_kind == "gold" else 0.28
	mesh.height = mesh.radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.12) if loot_kind == "gold" else Color(0.35, 0.82, 0.28)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 0.8
	mesh.material = mat
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position.y = 0.48
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	var label := Label3D.new()
	label.text = "✦" if loot_kind == "gold" else "+"
	label.font_size = 32
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.95
	label.modulate = mat.albedo_color
	add_child(label)


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()


func prompt() -> String:
	return "Altını al" if loot_kind == "gold" else "Yiyeceği al"


func interact(hud: Node) -> void:
	if _taken:
		return
	_taken = true
	if loot_kind == "gold":
		GameData.add_resource(GameData.ResourceType.ALTIN, amount)
		hud.call("show_message", "+%d altın" % amount)
	else:
		var added: int = mini(amount, maxi(0, Progress.BAG_MAX - int(Progress.goods.get("bugday", 0))))
		Progress.goods["bugday"] = int(Progress.goods.get("bugday", 0)) + added
		if added > 0:
			Progress.changed.emit()
			Progress.toast.emit("Yiyecek bulundu: +%d buğday." % added)
		else:
			hud.call("show_message", "Çanta dolu; yiyecek alınamadı.")
			_taken = false
			return
	Sfx.play("altin")
	queue_free()
