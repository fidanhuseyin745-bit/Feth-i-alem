extends Control

## Yuvarlak oyun butonu: kendi çizdiği simge, bekleme dilimi ve dolum halkası.
## Dokunuşları HUD yönetir (çoklu dokunma), bu yüzden fare olaylarını yok sayar.

signal pressed
signal released

var radius: float = 40.0
var icon: String = ""
var tone: Color = Color(0.9, 0.85, 0.7)
var caption: String = "":
	set(v):
		if v != caption:
			caption = v
			queue_redraw()
var cooldown: float = 0.0:
	set(v):
		if not is_equal_approx(v, cooldown):
			cooldown = v
			queue_redraw()
var charge: float = -1.0:
	set(v):
		if not is_equal_approx(v, charge):
			charge = v
			queue_redraw()
var held: bool = false
var wide: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func place(anchor: Vector2, offset: Vector2, r: float) -> void:
	radius = r
	anchor_left = anchor.x
	anchor_right = anchor.x
	anchor_top = anchor.y
	anchor_bottom = anchor.y
	var half := Vector2(maxf(r, wide * 0.5), r)
	offset_left = offset.x - half.x
	offset_top = offset.y - half.y
	offset_right = offset.x + half.x
	offset_bottom = offset.y + half.y


func contains(point: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	if wide > 0.0:
		return get_global_rect().grow(6.0).has_point(point)
	return point.distance_to(get_global_rect().get_center()) <= radius + 6.0


func press() -> void:
	held = true
	queue_redraw()
	pressed.emit()


func release() -> void:
	if not held:
		return
	held = false
	queue_redraw()
	released.emit()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var font: Font = ThemeDB.fallback_font
	var back := Color(0.07, 0.09, 0.14, 0.78 if held else 0.55)
	if wide > 0.0:
		var box := StyleBoxFlat.new()
		box.bg_color = back
		box.border_color = Color(tone, 0.95)
		box.set_border_width_all(2)
		box.set_corner_radius_all(int(radius))
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		draw_string(font, Vector2(0.0, c.y + 7.0), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color(1.0, 0.97, 0.9))
		return
	draw_circle(c, radius, back)
	if held:
		draw_circle(c, radius - 5.0, Color(tone, 0.28))
	draw_arc(c, radius - 1.5, 0.0, TAU, 48, Color(0.95, 0.93, 0.86, 0.6), 2.0, true)
	if charge >= 0.0:
		draw_arc(c, radius - 6.0, -PI * 0.5, -PI * 0.5 + TAU * charge, 48, tone, 5.0, true)
		if charge >= 1.0:
			draw_circle(c, radius - 10.0, Color(tone, 0.35))
	_draw_icon(c, radius * 0.5)
	if cooldown > 0.0:
		var points := PackedVector2Array([c])
		var steps: int = maxi(2, int(32.0 * cooldown))
		for i: int in range(steps + 1):
			var a: float = -PI * 0.5 - TAU * cooldown * float(i) / steps
			points.append(c + Vector2(cos(a), sin(a)) * (radius - 3.0))
		draw_colored_polygon(points, Color(0.0, 0.0, 0.0, 0.55))
	if caption != "":
		draw_string_outline(font, Vector2(c.x - 60.0, c.y + radius - 5.0), caption, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 13, 5, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(c.x - 60.0, c.y + radius - 5.0), caption, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 13, Color(1.0, 0.97, 0.9))


func _draw_icon(c: Vector2, s: float) -> void:
	var w: float = maxf(2.5, s * 0.16)
	var light: Color = tone.lightened(0.35)
	match icon:
		"sword":
			draw_line(c + Vector2(-0.6, 0.6) * s, c + Vector2(0.75, -0.75) * s, light, w * 1.7, true)
			draw_line(c + Vector2(-0.75, 0.15) * s, c + Vector2(-0.15, 0.75) * s, tone, w, true)
		"bow":
			draw_arc(c + Vector2(-0.25, 0.0) * s, s * 0.85, -1.2, 1.2, 20, light, w, true)
			draw_line(c + Vector2(-0.7, 0.0) * s, c + Vector2(0.9, 0.0) * s, tone, w * 0.8, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(1.0, 0.0) * s, c + Vector2(0.6, -0.25) * s, c + Vector2(0.6, 0.25) * s]), light)
		"bolt":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0.15, -1.0) * s, c + Vector2(-0.5, 0.15) * s, c + Vector2(-0.02, 0.15) * s, c + Vector2(-0.2, 1.0) * s, c + Vector2(0.55, -0.2) * s, c + Vector2(0.05, -0.2) * s]), light)
		"fire":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0.05, -1.0) * s, c + Vector2(0.65, 0.05) * s, c + Vector2(0.55, 0.65) * s, c + Vector2(0.0, 0.95) * s, c + Vector2(-0.55, 0.65) * s, c + Vector2(-0.6, 0.0) * s, c + Vector2(-0.25, -0.25) * s]), light)
		"wind":
			for i: int in range(3):
				var y: float = (i - 1) * 0.55
				draw_arc(c + Vector2(0.25, y - 0.2) * s, s * 0.28, -PI, PI * 0.5, 14, light, w, true)
				draw_line(c + Vector2(-0.85, y + 0.08) * s, c + Vector2(0.25, y + 0.08) * s, light, w, true)
		"star":
			var star := PackedVector2Array()
			for i: int in range(16):
				var a: float = TAU * i / 16.0 - PI * 0.5
				star.append(c + Vector2(cos(a), sin(a)) * s * (1.05 if i % 2 == 0 else 0.45))
			draw_colored_polygon(star, light)
		"jump":
			for y: float in [-0.35, 0.3]:
				draw_polyline(PackedVector2Array([c + Vector2(-0.65, y + 0.45) * s, c + Vector2(0.0, y - 0.2) * s, c + Vector2(0.65, y + 0.45) * s]), light, w * 1.2, true)
		"dash":
			for x: float in [-0.45, 0.25]:
				draw_polyline(PackedVector2Array([c + Vector2(x - 0.2, -0.65) * s, c + Vector2(x + 0.45, 0.0) * s, c + Vector2(x - 0.2, 0.65) * s]), light, w * 1.2, true)
		"horse":
			draw_arc(c, s * 0.7, PI * 0.75, PI * 2.25, 24, light, w * 2.0, true)
		"food":
			draw_circle(c + Vector2(0.0, 0.1) * s, s * 0.6, tone)
			draw_line(c + Vector2(0.0, -0.5) * s, c + Vector2(0.3, -0.9) * s, light, w, true)
		"menu":
			for y: float in [-0.55, 0.0, 0.55]:
				draw_line(c + Vector2(-0.75, y) * s, c + Vector2(0.75, y) * s, light, w, true)
		"hero":
			draw_string(ThemeDB.fallback_font, c + Vector2(-radius, radius * 0.22), str(get_meta("letter", "")), HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(radius * 0.75), light)
