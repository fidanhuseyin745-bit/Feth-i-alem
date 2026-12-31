extends Node3D

## Tarım ve ticaret köyü: evler, değirmen, kuyu, pazar tezgâhı ve altı tarla.

const Build = preload("res://scripts/world/build.gd")
const Plot = preload("res://scripts/world/plot.gd")
const Stall = preload("res://scripts/world/stall.gd")


func build(world: Node, id: String, at: Vector2) -> void:
	Build.batch_placed(self, "ev_a", [
		[_on_ground(world, at + Vector2(-15, -5)), 5.5, 1.2],
		[_on_ground(world, at + Vector2(13, -11)), 5.5, -0.7],
	])
	Build.batch_placed(self, "ev_b", [
		[_on_ground(world, at + Vector2(-13, 13)), 5.0, 2.4],
		[_on_ground(world, at + Vector2(-4, -18)), 5.0, 0.0],
	])
	Build.batch_placed(self, "degirmen", [[_on_ground(world, at + Vector2(19, -4)), 6.5, -1.2]])
	Build.batch_placed(self, "kuyu", [[_on_ground(world, at + Vector2(-5, 5)), 2.8, 0.0]])

	# Meydan eşyaları (araba, saman, odun, çiçek tarhı, sıra, çit): tek çizim
	var base: Vector3 = _on_ground(world, at)
	Build.prop(self, "koy_esya", base)
	for box: Array in [
		[Vector2(-20.5, 3.5), Vector3(2.4, 1.3, 1.6), 1.1], [Vector2(5.0, -20.0), Vector3(2.4, 1.3, 1.6), -0.25],
		[Vector2(-9.5, -9.0), Vector3(1.2, 0.9, 1.5), 0.4], [Vector2(18.0, -13.0), Vector3(1.2, 0.9, 1.5), -0.7],
		[Vector2(21.2, 11.4), Vector3(1.2, 1.0, 2.2), 0.0],
	]:
		var p: Vector2 = box[0]
		Build.blocker(self, base + Vector3(p.x, 0.0, p.y), box[1], box[2])

	var stall := Stall.new()
	stall.village = id
	stall.position = _on_ground(world, at + Vector2(-10, 5))
	add_child(stall)
	Build.place(stall, "pazar", Vector3.ZERO, 3.0, PI * 0.5)

	var origin: Vector2 = at + Vector2(8, 4)
	for row: int in range(2):
		for col: int in range(3):
			var plot := Plot.new()
			plot.id = "%s:%d" % [id, row * 3 + col]
			plot.position = _on_ground(world, origin + Vector2(col * 3.8, row * 3.8))
			add_child(plot)

	# Tarla çiti (giriş tarafı açık)
	var mesh: Mesh = Build.mesh_of("cit")
	var box: AABB = mesh.get_aabb()
	var k: float = 1.9
	var piece: float = box.size.z * k
	var lo: Vector2 = origin + Vector2(-2.4, -2.4)
	var hi: Vector2 = origin + Vector2(10.0, 6.2)
	var fences: Array[Transform3D] = []
	for edge: Array in [[Vector2(lo.x, hi.y), hi], [Vector2(hi.x, lo.y), hi], [lo, Vector2(hi.x, lo.y)]]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var n: int = int(ceil(a.distance_to(b) / piece))
		var dir: Vector2 = (b - a).normalized()
		for i: int in range(n):
			var p: Vector2 = a + dir * (a.distance_to(b) / n) * (i + 0.5)
			var basis := Basis(Vector3.UP, atan2(dir.x, dir.y)) * Basis.from_scale(Vector3(k, k * 0.5, k))
			var offset := -Vector3(box.get_center().x, box.position.y, box.get_center().z)
			fences.append(Transform3D(basis, _on_ground(world, p) + basis * offset))
	Build.multi(self, mesh, fences)


func _on_ground(world: Node, p: Vector2) -> Vector3:
	return Vector3(p.x, float(world.call("get_terrain_height", p.x, p.y)), p.y)
