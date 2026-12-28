extends Node3D

## Tek tarla: ek, büyümesini bekle, biç.

const Build = preload("res://scripts/world/build.gd")
const SIDE: float = 3.2

var id: String
var reach: float = 2.6
var _crops: MultiMeshInstance3D
var _material: StandardMaterial3D
var _tick: float = 0.0


func _ready() -> void:
	add_to_group("interactables")
	var soil := BoxMesh.new()
	soil.size = Vector3(SIDE, 0.14, SIDE)
	var bed := MeshInstance3D.new()
	bed.mesh = soil
	bed.material_override = Build.flat_material(Color(0.33, 0.21, 0.12))
	bed.position.y = 0.05
	bed.visibility_range_end = 120.0
	add_child(bed)
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.19
	stalk.bottom_radius = 0.04
	stalk.height = 0.8
	stalk.radial_segments = 5
	stalk.rings = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	var items: Array[Transform3D] = []
	for x: int in range(4):
		for z: int in range(4):
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.15))
			items.append(Transform3D(basis, Vector3(-1.15 + x * 0.77, 0.4, -1.15 + z * 0.77)))
	_material = Build.flat_material(Color.WHITE)
	_crops = Build.multi(self, stalk, items, _material)
	_crops.visibility_range_end = 90.0
	_refresh()


func _process(delta: float) -> void:
	_tick += delta
	if _tick >= 1.0:
		_tick = 0.0
		_refresh()


func _refresh() -> void:
	var state: Dictionary = Progress.plot_state(id)
	_crops.visible = state["crop"] != ""
	if not _crops.visible:
		return
	var ratio: float = state["ratio"]
	_crops.scale.y = 0.2 + 0.8 * ratio
	var ripe: Color = Progress.CROPS[state["crop"]]["color"]
	_material.albedo_color = ripe if ratio >= 1.0 else Color(0.25, 0.55, 0.18).lerp(ripe, ratio * 0.4)


func prompt() -> String:
	var state: Dictionary = Progress.plot_state(id)
	if state["crop"] == "":
		return "Ek"
	if float(state["ratio"]) >= 1.0:
		return "Biç"
	return "%%%d" % int(float(state["ratio"]) * 100.0)


func interact(hud: Node) -> void:
	var state: Dictionary = Progress.plot_state(id)
	if state["crop"] == "":
		hud.call("open_planting", self)
	elif float(state["ratio"]) >= 1.0:
		var got: String = Progress.harvest(id)
		if got != "":
			Sfx.play("altin")
			hud.call("show_message", got)
			_refresh()
	else:
		hud.call("show_message", "%s büyüyor, biraz bekle." % Progress.CROPS[state["crop"]]["name"])


func plant(crop: String) -> bool:
	var ok: bool = Progress.plant(id, crop)
	_refresh()
	return ok
