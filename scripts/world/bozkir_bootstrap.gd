extends Node3D

## ÖTÜKEN: Kök Börü — Bozkır Başlangıç Sahnesi Oluşturucu
## Harici .glb/.png kullanmadan temel 3D şekiller ve StandardMaterial3D ile
## Compatibility/GLES3 uyumlu düşük poligon bozkır dünyasını kurar.

const GROUND_SIZE: float = 240.0
const MOUNTAIN_COUNT: int = 18
const MOUNTAIN_RING_RADIUS: float = 95.0
const BALBAL_RADIUS: float = 24.0
const BALBAL_COUNT: int = 6

@export var auto_build_on_ready: bool = true
@export var create_preview_camera: bool = true

var _world_root: Node3D


func _ready() -> void:
	if auto_build_on_ready:
		build_world()


func build_world() -> void:
	if _world_root != null:
		_world_root.queue_free()

	_world_root = Node3D.new()
	_world_root.name = "BozkirWorld"
	add_child(_world_root)

	_build_environment_and_sun()
	_build_ground()
	_build_distant_mountains()
	_build_otag(Vector3(0.0, 0.0, 6.0))
	_build_ulukayin(Vector3(-12.0, 0.0, -10.0))
	_build_balbal_points()

	if create_preview_camera:
		_build_camera()


func _make_material(albedo: Color, roughness: float = 0.9, metallic: float = 0.0, emission: Color = Color(0, 0, 0), emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


func _build_environment_and_sun() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.67, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.64)
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.72, 0.63)
	env.fog_density = 0.008
	env.fog_sky_affect = 0.4

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	_world_root.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Gunes"
	sun.light_color = Color(1.0, 0.93, 0.78)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	_world_root.add_child(sun)


func _build_ground() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "BozkirZemini"

	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	plane_mesh.subdivide_width = 16
	plane_mesh.subdivide_depth = 16

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = plane_mesh
	mesh_instance.material_override = _make_material(Color(0.52, 0.46, 0.28), 0.96, 0.0)
	ground_body.add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(GROUND_SIZE, 0.5, GROUND_SIZE)
	collision.shape = box_shape
	collision.position = Vector3(0.0, -0.25, 0.0)
	ground_body.add_child(collision)

	_world_root.add_child(ground_body)


func _build_distant_mountains() -> void:
	var mountains := Node3D.new()
	mountains.name = "UzakDaglar"

	var rock_mat := _make_material(Color(0.36, 0.35, 0.38), 0.95, 0.0)
	var snow_mat := _make_material(Color(0.86, 0.87, 0.90), 0.82, 0.0)

	for i: int in range(MOUNTAIN_COUNT):
		var angle: float = (TAU / float(MOUNTAIN_COUNT)) * float(i)
		var radial_offset: float = float((i % 3) * 8)
		var dist: float = MOUNTAIN_RING_RADIUS + radial_offset
		var height: float = 18.0 + float((i * 7) % 16)
		var radius: float = 14.0 + float((i * 5) % 9)

		var peak_root := Node3D.new()
		peak_root.name = "Dag_%d" % i
		peak_root.position = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)

		var cone := CylinderMesh.new()
		cone.top_radius = 1.2
		cone.bottom_radius = radius
		cone.height = height
		cone.radial_segments = 6

		var peak := MeshInstance3D.new()
		peak.mesh = cone
		peak.position = Vector3(0.0, height * 0.5, 0.0)
		peak.material_override = rock_mat
		peak_root.add_child(peak)

		if height > 24.0:
			var cap_height: float = height * 0.28
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = 0.6
			cap_mesh.bottom_radius = radius * 0.34
			cap_mesh.height = cap_height
			cap_mesh.radial_segments = 6

			var cap := MeshInstance3D.new()
			cap.mesh = cap_mesh
			cap.position = Vector3(0.0, height - cap_height * 0.5 + 0.1, 0.0)
			cap.material_override = snow_mat
			peak_root.add_child(cap)

		mountains.add_child(peak_root)

	_world_root.add_child(mountains)


func _build_otag(pos: Vector3) -> void:
	var otag := Node3D.new()
	otag.name = "Otag"
	otag.position = pos

	var wall_mat := _make_material(Color(0.86, 0.80, 0.68), 0.92, 0.0)
	var roof_mat := _make_material(Color(0.62, 0.20, 0.16), 0.88, 0.0)
	var wood_mat := _make_material(Color(0.32, 0.20, 0.11), 0.9, 0.0)
	var fire_mat := _make_material(Color(1.0, 0.55, 0.15), 0.4, 0.0, Color(1.0, 0.48, 0.10), 2.0)

	# Gövde silindiri
	var wall_mesh := CylinderMesh.new()
	wall_mesh.top_radius = 3.8
	wall_mesh.bottom_radius = 4.0
	wall_mesh.height = 2.4
	wall_mesh.radial_segments = 12

	var wall := MeshInstance3D.new()
	wall.mesh = wall_mesh
	wall.position = Vector3(0.0, 1.2, 0.0)
	wall.material_override = wall_mat
	otag.add_child(wall)

	# Konik çatı
	var roof_mesh := CylinderMesh.new()
	roof_mesh.top_radius = 0.7
	roof_mesh.bottom_radius = 4.35
	roof_mesh.height = 2.1
	roof_mesh.radial_segments = 12

	var roof := MeshInstance3D.new()
	roof.mesh = roof_mesh
	roof.position = Vector3(0.0, 3.45, 0.0)
	roof.material_override = roof_mat
	otag.add_child(roof)

	# Çatı tündük halkası
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.85
	crown_mesh.bottom_radius = 0.85
	crown_mesh.height = 0.3
	crown_mesh.radial_segments = 10

	var crown := MeshInstance3D.new()
	crown.mesh = crown_mesh
	crown.position = Vector3(0.0, 4.55, 0.0)
	crown.material_override = wood_mat
	otag.add_child(crown)

	# Kapı çerçevesi
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(1.3, 1.85, 0.45)

	var door := MeshInstance3D.new()
	door.mesh = door_mesh
	door.position = Vector3(0.0, 0.92, 3.9)
	door.material_override = wood_mat
	otag.add_child(door)

	# Otağ önü ocak ateşi
	var fire_mesh := SphereMesh.new()
	fire_mesh.radius = 0.42
	fire_mesh.height = 0.72
	fire_mesh.radial_segments = 8
	fire_mesh.rings = 4

	var fire := MeshInstance3D.new()
	fire.name = "OcakAtesi"
	fire.mesh = fire_mesh
	fire.position = Vector3(0.0, 0.35, 6.4)
	fire.material_override = fire_mat
	otag.add_child(fire)

	var fire_light := OmniLight3D.new()
	fire_light.position = Vector3(0.0, 1.0, 6.4)
	fire_light.light_color = Color(1.0, 0.62, 0.25)
	fire_light.light_energy = 2.0
	fire_light.omni_range = 10.0
	otag.add_child(fire_light)

	_world_root.add_child(otag)


func _build_ulukayin(pos: Vector3) -> void:
	var tree := Node3D.new()
	tree.name = "Ulukayin"
	tree.position = pos

	var bark_mat := _make_material(Color(0.30, 0.22, 0.14), 0.95, 0.0)
	var leaf_mat := _make_material(Color(0.22, 0.46, 0.24), 0.88, 0.0)
	var ribbon_mat := _make_material(Color(0.20, 0.65, 0.92), 0.6, 0.0, Color(0.18, 0.55, 0.85), 0.7)

	# Gövde
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.55
	trunk_mesh.bottom_radius = 1.05
	trunk_mesh.height = 7.5
	trunk_mesh.radial_segments = 8

	var trunk := MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.position = Vector3(0.0, 3.75, 0.0)
	trunk.material_override = bark_mat
	tree.add_child(trunk)

	# Katmanlı düşük poligon taç
	var crown_offsets: Array[Vector3] = [
		Vector3(0.0, 8.2, 0.0),
		Vector3(1.8, 7.2, 1.1),
		Vector3(-1.9, 7.4, -0.9),
		Vector3(0.2, 10.1, -0.4)
	]
	var crown_radii: Array[float] = [3.4, 2.3, 2.5, 2.1]

	for i: int in range(crown_offsets.size()):
		var sphere := SphereMesh.new()
		sphere.radius = crown_radii[i]
		sphere.height = crown_radii[i] * 1.65
		sphere.radial_segments = 8
		sphere.rings = 5

		var foliage := MeshInstance3D.new()
		foliage.mesh = sphere
		foliage.position = crown_offsets[i]
		foliage.material_override = leaf_mat
		tree.add_child(foliage)

	# Gök bez / dilek çaputları
	for r: int in range(4):
		var a: float = (TAU / 4.0) * float(r)
		var ribbon_mesh := BoxMesh.new()
		ribbon_mesh.size = Vector3(0.18, 1.2, 0.05)

		var ribbon := MeshInstance3D.new()
		ribbon.mesh = ribbon_mesh
		ribbon.position = Vector3(cos(a) * 1.3, 5.2, sin(a) * 1.3)
		ribbon.rotation_degrees = Vector3(0.0, -rad_to_deg(a), 8.0)
		ribbon.material_override = ribbon_mat
		tree.add_child(ribbon)

	_world_root.add_child(tree)


func _build_balbal_points() -> void:
	var balbal_root := Node3D.new()
	balbal_root.name = "BalbalNoktalari"

	var stone_mat := _make_material(Color(0.45, 0.44, 0.42), 0.94, 0.0)
	var rune_mat := _make_material(Color(0.22, 0.72, 0.88), 0.5, 0.0, Color(0.20, 0.65, 0.85), 0.8)

	for i: int in range(BALBAL_COUNT):
		var angle: float = (TAU / float(BALBAL_COUNT)) * float(i) + 0.35
		var pos := Vector3(cos(angle) * BALBAL_RADIUS, 0.0, sin(angle) * BALBAL_RADIUS)

		var marker := Node3D.new()
		marker.name = "Balbal_%d" % (i + 1)
		marker.position = pos
		marker.rotation.y = -angle + PI * 0.5

		var pillar_mesh := BoxMesh.new()
		var pillar_h: float = 2.6 + float(i % 3) * 0.55
		pillar_mesh.size = Vector3(0.75, pillar_h, 0.55)

		var pillar := MeshInstance3D.new()
		pillar.mesh = pillar_mesh
		pillar.position = Vector3(0.0, pillar_h * 0.5, 0.0)
		pillar.material_override = stone_mat
		marker.add_child(pillar)

		var head_mesh := SphereMesh.new()
		head_mesh.radius = 0.36
		head_mesh.height = 0.72
		head_mesh.radial_segments = 6
		head_mesh.rings = 4

		var head := MeshInstance3D.new()
		head.mesh = head_mesh
		head.position = Vector3(0.0, pillar_h + 0.32, 0.0)
		head.material_override = stone_mat
		marker.add_child(head)

		var rune_mesh := BoxMesh.new()
		rune_mesh.size = Vector3(0.18, 0.9, 0.08)

		var rune := MeshInstance3D.new()
		rune.mesh = rune_mesh
		rune.position = Vector3(0.0, pillar_h * 0.55, 0.28)
		rune.material_override = rune_mat
		marker.add_child(rune)

		balbal_root.add_child(marker)

	_world_root.add_child(balbal_root)


func _build_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "BozkirCamera"
	cam.position = Vector3(16.0, 9.5, 24.0)
	cam.fov = 58.0
	cam.far = 320.0
	cam.look_at(Vector3(-3.0, 2.5, -2.0), Vector3.UP)
	cam.current = true
	_world_root.add_child(cam)
