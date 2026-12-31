extends Node3D

## Nehir kıyısında bekleyerek balık tutulabilen etkileşim noktası.

var reach: float = 5.0
var _cooldown: float = 0.0


func _ready() -> void:
	add_to_group("interactables")
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.35, 0.24, 0.14)
	wood.roughness = 1.0
	var plank := BoxMesh.new()
	plank.size = Vector3(3.0, 0.18, 1.5)
	plank.material = wood
	var deck := MeshInstance3D.new()
	deck.mesh = plank
	deck.position.y = 0.12
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(deck)
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.035
	pole_mesh.bottom_radius = 0.055
	pole_mesh.height = 2.2
	pole_mesh.material = wood
	var pole := MeshInstance3D.new()
	pole.mesh = pole_mesh
	pole.position = Vector3(0.9, 1.2, 0.2)
	pole.rotation.z = -0.55
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pole)
	var marker := Label3D.new()
	marker.text = "BALIK"
	marker.font_size = 30
	marker.pixel_size = 0.006
	marker.outline_size = 10
	marker.visibility_range_end = 40.0
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = Color(0.65, 0.9, 1.0)
	marker.position.y = 2.7
	add_child(marker)


func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)


func prompt() -> String:
	return "Balık tut" if _cooldown <= 0.0 else "Balık tutuluyor..."


func interact(hud: Node) -> void:
	if _cooldown > 0.0:
		hud.call("show_message", "Balıkların dönmesi için biraz bekle.")
		return
	var added: int = Progress.add_goods("balik", randi_range(1, 2))
	if added <= 0:
		hud.call("show_message", "Balık çantası dolu; pazarda sat.")
		return
	_cooldown = 8.0
	Progress.toast.emit("Balık tutuldu: +%d." % added)
	Sfx.play("toprak", -8.0, 0.15)
