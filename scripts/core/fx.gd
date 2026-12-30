extends RefCounted

## Kısa ömürlü vuruş efektleri: hasar sayısı, kıvılcım, yıldırım, toz halkası.


static func _glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func damage_number(parent: Node, at: Vector3, amount: int) -> void:
	var label := Label3D.new()
	label.text = "-%d" % amount
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 56 if amount >= 35 else 44
	label.outline_size = 12
	label.pixel_size = 0.011
	label.modulate = Color(1.0, 0.82, 0.25) if amount >= 35 else Color(1.0, 0.48, 0.38)
	parent.add_child(label)
	label.global_position = at + Vector3(randf_range(-0.4, 0.4), 0.0, 0.0)
	var tween := label.create_tween()
	tween.tween_property(label, "global_position", label.global_position + Vector3(0.0, 1.2, 0.0), 0.6)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	tween.tween_callback(label.queue_free)


static func floating_text(parent: Node, at: Vector3, text: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 52
	label.outline_size = 14
	label.pixel_size = 0.01
	label.modulate = color
	parent.add_child(label)
	label.global_position = at
	var tween := label.create_tween()
	tween.tween_property(label, "global_position", at + Vector3(0.0, 1.0, 0.0), 0.9)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tween.tween_callback(label.queue_free)


static func sparks(parent: Node, at: Vector3, color: Color, count: int = 10, speed: float = 5.0) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.09, 0.09, 0.09)
	box.material = _glow(color)
	var fx := CPUParticles3D.new()
	fx.mesh = box
	fx.one_shot = true
	fx.explosiveness = 1.0
	fx.amount = count
	fx.lifetime = 0.4
	fx.direction = Vector3.UP
	fx.spread = 90.0
	fx.initial_velocity_min = speed * 0.5
	fx.initial_velocity_max = speed
	fx.gravity = Vector3(0.0, -14.0, 0.0)
	parent.add_child(fx)
	fx.global_position = at
	fx.emitting = true
	fx.finished.connect(fx.queue_free)


static func lightning(parent: Node, at: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var x: float = 0.0
	for i: int in range(9):
		var y: float = 16.0 - i * 2.0
		x = 0.0 if i == 8 else randf_range(-0.7, 0.7)
		st.add_vertex(Vector3(x - 0.13, y, 0.0))
		st.add_vertex(Vector3(x + 0.13, y, 0.0))
	var mat := _glow(Color(0.85, 0.95, 1.0))
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var bolt := MeshInstance3D.new()
	bolt.mesh = st.commit()
	bolt.material_override = mat
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bolt)
	bolt.global_position = at
	var tween := bolt.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35).set_ease(Tween.EASE_IN)
	tween.tween_callback(bolt.queue_free)
	sparks(parent, at + Vector3(0.0, 0.3, 0.0), Color(0.6, 0.85, 1.0), 14, 7.0)


static func shock_ring(parent: Node, at: Vector3, radius: float, color: Color) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 4
	var mat := _glow(color)
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = at + Vector3(0.0, 0.3, 0.0)
	ring.scale = Vector3(0.5, 0.3, 0.5)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3(radius, 0.3, radius), 0.4).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tween.tween_callback(ring.queue_free)
