extends Node3D

## Gök Taşı: dokununca açılır, haritadan buraya ışınlanılır ve takım iyileşir.

var waypoint_id: String
var title: String
var reach: float = 3.5
var _crystal: MeshInstance3D
var _material: StandardMaterial3D
var _time: float = 0.0


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("waypoints")
	var base := CylinderMesh.new()
	base.top_radius = 0.75
	base.bottom_radius = 1.05
	base.height = 0.5
	base.radial_segments = 8
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.32, 0.34, 0.44)
	stone.roughness = 1.0
	var plinth := MeshInstance3D.new()
	plinth.mesh = base
	plinth.material_override = stone
	plinth.position.y = 0.25
	plinth.visibility_range_end = 180.0
	add_child(plinth)
	var shard := SphereMesh.new()
	shard.radius = 0.45
	shard.height = 1.7
	shard.radial_segments = 4
	shard.rings = 2
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crystal = MeshInstance3D.new()
	_crystal.mesh = shard
	_crystal.material_override = _material
	_crystal.position.y = 2.1
	_crystal.visibility_range_end = 220.0
	add_child(_crystal)
	_paint()


func unlocked() -> bool:
	return Progress.waypoints.has(waypoint_id)


func _paint() -> void:
	_material.albedo_color = Color(0.35, 0.92, 1.0) if unlocked() else Color(0.85, 0.3, 0.35)


func _process(delta: float) -> void:
	_time += delta
	_crystal.rotation.y = _time * 1.2
	_crystal.position.y = 2.1 + sin(_time * 2.0) * 0.14


func prompt() -> String:
	return "Dinlen" if unlocked() else "Taşı Uyandır"


func interact(hud: Node) -> void:
	var player: Node = get_tree().get_first_node_in_group("player")
	if not unlocked():
		Progress.waypoints.append(waypoint_id)
		Progress.add_xp(30)
		_paint()
		Sfx.play("zafer", -6.0, 0.0)
		hud.call("show_message", "%s taşı uyandı: haritadan ışınlanabilirsin." % title)
	else:
		player.call("full_heal")
		Sfx.play("altin")
		hud.call("show_message", "Takım dinlendi, can doldu.")
