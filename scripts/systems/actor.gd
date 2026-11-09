class_name Actor
extends Node2D
## A stylised character drawn with vector shapes (no sprite assets needed). Used for the
## detective and the four suspects; `outfit` changes colours, hats and accessories.
##
## Position is kept in GRID coordinates (gpos); the node's screen position is derived.

var gpos: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2(1, 1)      # grid direction the character looks toward
var moving: bool = false
var outfit: Dictionary = {}
var actor_name: String = ""
var _phase: float = 0.0
var _anim_time: float = 0.0


func setup(pos: Vector2, new_outfit: Dictionary, face: Vector2 = Vector2(1, 1)) -> void:
	outfit = new_outfit
	facing = face.normalized()
	set_gpos(pos)


func set_gpos(p: Vector2) -> void:
	gpos = p
	position = Iso.to_screen(p)


func face_toward(target: Vector2) -> void:
	var d: Vector2 = target - gpos
	if d.length() > 0.01:
		facing = d.normalized()
		queue_redraw()


func _process(delta: float) -> void:
	_anim_time += delta
	if moving:
		_phase += delta * 9.0
		queue_redraw()
	elif _phase != 0.0:
		_phase = 0.0
		queue_redraw()


func _col(key: String, fallback: Color) -> Color:
	return outfit.get(key, fallback)


func _draw() -> void:
	var coat: Color = _col("coat", Color(0.5, 0.4, 0.3))
	var pants: Color = _col("pants", Color(0.2, 0.2, 0.25))
	var skin: Color = _col("skin", Color(0.85, 0.7, 0.55))
	var hair: Color = _col("hair", Color(0.15, 0.1, 0.08))
	var accent: Color = _col("accent", Color(0.9, 0.8, 0.3))
	var hat: String = outfit.get("hat", "none")
	var long_coat: bool = outfit.get("long_coat", false)

	# screen-space facing: towards the viewer (down), away (up), left or right
	var fs: Vector2 = Vector2((facing.x - facing.y), (facing.x + facing.y) * 0.5)
	var toward: bool = fs.y > -0.15
	var side: float = signf(fs.x) if absf(fs.x) > 0.25 else 0.0

	var bob: float = -absf(sin(_phase)) * 1.6 if moving else sin(_anim_time * 2.0) * 0.4
	var swing: float = sin(_phase) * 4.5 if moving else 0.0

	# soft ground shadow
	draw_colored_polygon(_ellipse(Vector2(0, 1), 13.0, 5.5), Color(0, 0, 0, 0.34))

	# legs
	var hip_y: float = -17.0 + bob * 0.5
	for i in 2:
		var s: float = -1.0 if i == 0 else 1.0
		var foot_dx: float = swing * s * 0.8
		draw_line(Vector2(s * 3.5, hip_y), Vector2(s * 3.5 + foot_dx, -1.0), pants, 5.0)
		draw_colored_polygon(_ellipse(Vector2(s * 3.5 + foot_dx + side * 1.5, -0.5), 4.2, 2.2), Color(0.08, 0.07, 0.07))

	# body
	var top_y: float = -40.0 + bob
	var bottom_y: float = (-9.0 if long_coat else -16.0) + bob * 0.5
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9.5, top_y), Vector2(9.5, top_y), Vector2(11.0, bottom_y), Vector2(-11.0, bottom_y)]), coat)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9.5, top_y), Vector2(-3.0, top_y), Vector2(-4.0, bottom_y), Vector2(-11.0, bottom_y)]), Iso.tint(coat, 0.84))
	draw_line(Vector2(-10.0, bottom_y - 8.0 if not long_coat else bottom_y - 14.0), Vector2(10.0, bottom_y - 8.0 if not long_coat else bottom_y - 14.0), accent, 1.6)
	if toward:
		draw_line(Vector2(0, top_y + 1), Vector2(0, bottom_y), Iso.tint(coat, 0.7), 1.2)
		draw_colored_polygon(PackedVector2Array([Vector2(-3, top_y), Vector2(3, top_y), Vector2(0, top_y + 7)]), accent)

	# arms
	for i in 2:
		var s2: float = -1.0 if i == 0 else 1.0
		var hand: Vector2 = Vector2(s2 * 12.0 - swing * s2 * 0.6, -21.0 + bob)
		draw_line(Vector2(s2 * 9.5, top_y + 3.0), hand, Iso.tint(coat, 0.92), 4.2)
		draw_circle(hand, 2.2, skin)

	# head
	var head: Vector2 = Vector2(side * 1.2, -48.5 + bob)
	draw_circle(head, 8.2, skin)
	if toward:
		var ex: float = side * 2.4
		draw_circle(head + Vector2(-3.0 + ex, 0.5), 1.1, Color(0.1, 0.1, 0.12))
		draw_circle(head + Vector2(3.0 + ex, 0.5), 1.1, Color(0.1, 0.1, 0.12))
		draw_line(head + Vector2(-2.0 + ex, 4.5), head + Vector2(2.0 + ex, 4.5), Iso.tint(skin, 0.6), 1.0)
		if outfit.get("glasses", false):
			draw_arc(head + Vector2(-3.0 + ex, 0.5), 2.8, 0, TAU, 10, Color(0.15, 0.1, 0.1), 1.0)
			draw_arc(head + Vector2(3.0 + ex, 0.5), 2.8, 0, TAU, 10, Color(0.15, 0.1, 0.1), 1.0)
			draw_line(head + Vector2(-0.2 + ex, 0.5), head + Vector2(0.2 + ex, 0.5), Color(0.15, 0.1, 0.1), 1.0)
	else:
		draw_colored_polygon(_ellipse(head + Vector2(0, -0.5), 8.4, 8.0), hair)

	# hair and hats
	if hat != "cap" and hat != "fedora" and hat != "homburg" and hat != "beanie":
		draw_colored_polygon(PackedVector2Array([
			head + Vector2(-8.2, -1.0), head + Vector2(-6.0, -7.5), head + Vector2(0, -9.0),
			head + Vector2(6.0, -7.5), head + Vector2(8.2, -1.0), head + Vector2(5.0, -4.0), head + Vector2(-5.0, -4.0)]), hair)
	match hat:
		"fedora", "homburg":
			var brim: Color = Color(0.26, 0.2, 0.15) if hat == "fedora" else Color(0.18, 0.18, 0.2)
			draw_colored_polygon(_ellipse(head + Vector2(0, -6.0), 12.5, 4.0), Iso.tint(brim, 0.85))
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-7.0, -6.0), head + Vector2(-6.0, -14.0), head + Vector2(6.0, -14.0), head + Vector2(7.0, -6.0)]), brim)
			draw_line(head + Vector2(-7.0, -8.5), head + Vector2(7.0, -8.5), accent, 2.0)
		"cap":
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-8.4, -3.0), head + Vector2(-6.0, -11.0), head + Vector2(6.0, -11.0), head + Vector2(8.4, -3.0)]), Color(0.12, 0.18, 0.34))
			draw_colored_polygon(_ellipse(head + Vector2(side * 4.0 + 0.0, -3.0), 9.0, 2.4), Color(0.08, 0.1, 0.2))
			draw_circle(head + Vector2(0, -7.0), 1.6, accent)
		"beanie":
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-8.4, -2.0), head + Vector2(-6.5, -10.0), head + Vector2(6.5, -10.0), head + Vector2(8.4, -2.0)]), Color(0.2, 0.2, 0.24))
			draw_line(head + Vector2(-8.4, -3.0), head + Vector2(8.4, -3.0), accent, 2.2)


func _ellipse(center: Vector2, rx: float, ry: float, steps: int = 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps:
		var a: float = TAU * float(i) / steps
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts
