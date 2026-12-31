extends Node3D

## Surlu kale: kapısı Han Otağı'na bakar. Fethedilince mavi sancağa geçer.

const Build = preload("res://scripts/world/build.gd")
const SEGMENT: float = 8.0

var center: Vector2
var radius: float
var gate: Vector3
var _owned: Array[Node3D] = []


func build(world: Node, at: Vector2, size: float, friendly: bool) -> void:
	center = at
	radius = size
	var to_home: Vector2 = -at.normalized()
	var gate_angle: float = to_home.angle()
	var gate_xz: Vector2 = at + to_home * size
	gate = Vector3(gate_xz.x, _ground(world, gate_xz), gate_xz.y)

	var count: int = int(round(TAU * size / SEGMENT))
	var step: float = TAU / count
	var mesh: Mesh = Build.mesh_of("sur")
	var box: AABB = mesh.get_aabb()
	var scale_v := Vector3((size * step + 0.5) / box.size.x, 4.0, 2.4)
	var offset := -Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var walls: Array[Transform3D] = []
	for i: int in range(count):
		var a: float = gate_angle + step * i
		# Kapı için boşluk
		if i == 0:
			continue
		var p: Vector2 = at + Vector2(cos(a), sin(a)) * size
		var basis := Basis(Vector3.UP, -a - PI * 0.5) * Basis.from_scale(scale_v)
		var pos := Vector3(p.x, _ground(world, p) - 0.3, p.y)
		walls.append(Transform3D(basis, pos + basis * offset))
		var holder := Node3D.new()
		holder.position = pos
		holder.rotation.y = -a - PI * 0.5
		add_child(holder)
		Build.solid_box(holder, Vector3(size * step + 0.5, 4.4, 1.9))
	Build.multi(self, mesh, walls)

	# Kapı kuleleri ve köşe kuleleri aynı örgüyü paylaşır.
	var towers: Array[Array] = []
	for a: float in [gate_angle - step * 0.75, gate_angle + step * 0.75, gate_angle + PI * 0.5, gate_angle - PI * 0.5]:
		var p: Vector2 = at + Vector2(cos(a), sin(a)) * size
		towers.append([Vector3(p.x, _ground(world, p) - 0.3, p.y), 4.6, 0.0])
	_owned.append(Build.batch_placed(self, "kule", towers))
	# İç kale, kapının karşısında
	var back: Vector2 = at - to_home * (size - 6.5)
	_owned.append(Build.place(self, "kale_al", Vector3(back.x, _ground(world, back), back.y), 4.2, atan2(to_home.x, to_home.y)))
	# Sur içi ve kapı önü eşyaları
	var yaw: float = atan2(to_home.x, to_home.y)
	var yard := Node3D.new()
	yard.position = Vector3(at.x, _ground(world, at), at.y)
	yard.rotation.y = yaw
	add_child(yard)
	Build.prop(yard, "kale_avlu", Vector3.ZERO)
	Build.blocker(yard, Vector3(-11.0, 0.0, 4.0), Vector3(2.4, 1.8, 3.0), 1.3)
	Build.blocker(yard, Vector3(-11.5, 0.0, -3.0), Vector3(2.4, 1.8, 3.0), 1.9)
	Build.blocker(yard, Vector3(9.0, 0.0, -9.0), Vector3(2.2, 1.2, 1.4), 2.3)
	Build.prop(self, "kapi", gate, yaw)
	for side: float in [-3.1, 3.1]:
		Build.blocker(self, gate + Basis(Vector3.UP, yaw) * Vector3(side, 0.0, 1.8), Vector3(0.9, 2.0, 0.9), yaw)
	if friendly:
		set_friendly()


func _ground(world: Node, p: Vector2) -> float:
	return float(world.call("get_terrain_height", p.x, p.y))


# Kırmızı binaları mavi ikizleriyle değiştirir
func set_friendly() -> void:
	for holder: Node3D in _owned:
		if holder is MultiMeshInstance3D:
			(holder as MultiMeshInstance3D).multimesh.mesh = Build.mesh_of("kule_gok")
			continue
		var mi := holder.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var blue: String = "kale" if mi.mesh.get_aabb().size.y > 3.0 else "kule_gok"
		mi.mesh = Build.mesh_of(blue)
