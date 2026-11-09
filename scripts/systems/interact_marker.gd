class_name InteractMarker
extends Node2D
## Floating marker that shows an interactable is there. Gold and bobbing while
## uninspected; a quiet green tick once inspected, so the two states are easy to tell apart.

var kind: String = "clue"            # "clue" | "suspect"
var target_id: String = ""
var lift: float = 40.0
var done: bool = false
var has_new: bool = false            # suspects: unlocked topics the player hasn't asked about
var highlighted: bool = false
var _t: float = randf() * 6.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_t * 3.0)
	var bob: float = sin(_t * 2.4) * 3.0
	if kind == "suspect":
		_draw_bubble(bob)
		return
	if done:
		var c := Color(0.45, 0.85, 0.6, 0.75 if highlighted else 0.5)
		_ring(26.0, 13.0, c, 1.5)
		var p := Vector2(0, -lift)
		draw_circle(p, 9.0, Color(0.1, 0.2, 0.16, 0.8))
		draw_polyline(PackedVector2Array([p + Vector2(-4.5, 0.5), p + Vector2(-1.0, 4.0), p + Vector2(5.0, -4.0)]), c, 2.0)
		return
	var gold := Color(1.0, 0.82, 0.3, 0.55 + 0.35 * pulse)
	_ring(28.0 + pulse * 5.0, 14.0 + pulse * 2.5, gold, 2.0)
	_ring(18.0, 9.0, Color(1.0, 0.82, 0.3, 0.25), 1.0)
	var p2 := Vector2(0, -lift + bob)
	draw_line(Vector2(0, -6), p2 + Vector2(0, 8), Color(1.0, 0.82, 0.3, 0.25), 1.0)
	var s: float = 1.0 + (0.18 if highlighted else 0.0)
	draw_colored_polygon(PackedVector2Array([p2 + Vector2(0, -9) * s, p2 + Vector2(7, 0) * s, p2 + Vector2(0, 9) * s, p2 + Vector2(-7, 0) * s]), Color(1.0, 0.82, 0.3))
	draw_colored_polygon(PackedVector2Array([p2 + Vector2(0, -9) * s, p2 + Vector2(7, 0) * s, p2 + Vector2(0, 0), p2 + Vector2(-7, 0) * s]), Color(1.0, 0.95, 0.7))
	draw_polyline(PackedVector2Array([p2 + Vector2(0, -9) * s, p2 + Vector2(7, 0) * s, p2 + Vector2(0, 9) * s, p2 + Vector2(-7, 0) * s, p2 + Vector2(0, -9) * s]), Color(0.4, 0.28, 0.05), 1.0)


func _ring(rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a: float = TAU * float(i) / 24.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width)


func _draw_bubble(bob: float) -> void:
	var fresh: bool = has_new or not done
	var col := Color(1.0, 0.82, 0.3) if fresh else Color(0.55, 0.62, 0.7)
	var c := Vector2(0, -lift + bob)
	var r := Rect2(c + Vector2(-14, -9), Vector2(28, 17))
	draw_rect(r, Color(0.06, 0.08, 0.14, 0.92))
	draw_rect(r, col, false, 1.5 if not highlighted else 2.5)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-4, 8), c + Vector2(4, 8), c + Vector2(0, 14)]), col)
	for i in 3:
		draw_circle(c + Vector2(-7 + i * 7, 0), 1.9, col)
	if has_new and done:
		draw_circle(c + Vector2(14, -9), 4.5, Color(0.95, 0.3, 0.3))
