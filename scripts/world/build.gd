extends RefCounted

## Bina yerleştirme yardımcıları: modeli tabanı yerde ve ortalanmış koyar, çarpışma ekler.

const SEE: float = 230.0
const DUNYA: String = "res://assets/dunya/%s.glb"

# Bütün yapılar ve eşyalar tek malzemeyi paylaşır: köşe rengi (pişmiş gölge dahil) + tek desen örneği
const SHADER: String = """
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

uniform sampler2D pattern : filter_linear_mipmap_anisotropic, repeat_enable;

varying flat int kind;

void vertex() {
	kind = int(UV2.x + 0.5);
}

void fragment() {
	// 0 taş, 1 ahşap, 2 kiremit, 3 sıva, 4 düz
	vec4 t = texture(pattern, UV);
	float d = kind < 4 ? t[kind] : 0.5;
	ALBEDO = COLOR.rgb * max(0.0, 1.0 + (d - 0.5) * 1.35);
	ROUGHNESS = 1.0;
}
"""

static var _shared: ShaderMaterial


static func material() -> ShaderMaterial:
	if _shared == null:
		var shader := Shader.new()
		shader.code = SHADER
		_shared = ShaderMaterial.new()
		_shared.shader = shader
		_shared.set_shader_parameter("pattern", load("res://assets/dunya/yapi.res"))
	return _shared


static func model(name: String) -> Node3D:
	var own: bool = ResourceLoader.exists(DUNYA % name)
	var inst: Node3D = (load(DUNYA % name if own else "res://assets/kk/%s.glb" % name) as PackedScene).instantiate()
	for node: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for i: int in range(mesh.get_surface_count()):
			if own:
				mesh.surface_set_material(i, material())
				continue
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


static func batch_placed(parent: Node3D, name: String, placements: Array[Array], solid: bool = true) -> MultiMeshInstance3D:
	var mesh: Mesh = mesh_of(name)
	var box: AABB = mesh.get_aabb()
	var offset: Vector3 = -Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var transforms: Array[Transform3D] = []
	for placement: Array in placements:
		var at: Vector3 = placement[0]
		var scale_f: float = placement[1]
		var yaw: float = placement[2]
		var rotation := Basis(Vector3.UP, yaw)
		transforms.append(Transform3D(rotation * Basis.from_scale(Vector3.ONE * scale_f), at + rotation * (offset * scale_f)))
		if solid:
			var holder := Node3D.new()
			holder.position = at
			holder.rotation.y = yaw
			parent.add_child(holder)
			solid_box(holder, box.size * scale_f * 0.85)
	return multi(parent, mesh, transforms)


# Köşesi (0,0,0) olan hazır düzen: ortalamadan, olduğu gibi konur
static func prop(parent: Node3D, name: String, at: Vector3, yaw: float = 0.0, see: float = 120.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh_of(name)
	node.position = at
	node.rotation.y = yaw
	node.visibility_range_end = see
	parent.add_child(node)
	return node


# Eşyanın içinden yürünmesin: yerel konum ve boyutla kutu çarpışması
static func blocker(parent: Node3D, at: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	parent.add_child(holder)
	solid_box(holder, size)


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
