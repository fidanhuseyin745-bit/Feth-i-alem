extends RefCounted

## Bina yerleştirme yardımcıları: modeli tabanı yerde ve ortalanmış koyar, çarpışma ekler.

const SEE: float = 230.0


static func model(name: String) -> Node3D:
	var inst: Node3D = (load("res://assets/kk/%s.glb" % name) as PackedScene).instantiate()
	for node: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for i: int in range(mesh.get_surface_count()):
			var mat := mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null:
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 1.0
		(node as MeshInstance3D).visibility_range_end = SEE
	return inst


static func mesh_of(name: String) -> Mesh:
	var inst: Node3D = model(name)
	var mesh: Mesh = (inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	inst.free()
	return mesh


static func place(parent: Node3D, name: String, at: Vector3, scale_f: float, yaw: float = 0.0, solid: bool = true) -> Node3D:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	var inst: Node3D = model(name)
	var box: AABB = mesh_of(name).get_aabb()
	inst.scale = Vector3.ONE * scale_f
	inst.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * scale_f
	holder.add_child(inst)
	parent.add_child(holder)
	if solid:
		solid_box(holder, Vector3(box.size.x, box.size.y, box.size.z) * scale_f * 0.85)
	return holder


static func solid_box(parent: Node3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = size.y * 0.5
	body.add_child(col)
	parent.add_child(body)


static func flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


static func multi(parent: Node3D, mesh: Mesh, items: Array[Transform3D], material: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i: int in range(items.size()):
		mm.set_instance_transform(i, items[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.visibility_range_end = SEE
	parent.add_child(node)
	return node
