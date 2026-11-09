class_name Iso
extends RefCounted
## Isometric (2:1 dimetric) projection helpers and drawing primitives.
##
## Grid space:   +x runs to the lower-right of the screen, +y to the lower-left.
## Screen space: sx = (gx - gy) * 32,  sy = (gx + gy) * 16 - height.
## The camera looks at the world from the +x/+y side, so the visible faces of a box are
## its top, its +x face ("right") and its +y face ("left").

const HW := 32.0
const HH := 16.0


static func pt(gx: float, gy: float, z: float = 0.0) -> Vector2:
	return Vector2((gx - gy) * HW, (gx + gy) * HH - z)


static func to_screen(g: Vector2) -> Vector2:
	return Vector2((g.x - g.y) * HW, (g.x + g.y) * HH)


static func to_grid(s: Vector2) -> Vector2:
	return Vector2((s.x / HW + s.y / HH) * 0.5, (s.y / HH - s.x / HW) * 0.5)


## Builds a face-shading set from one base colour. Light comes from the upper left.
static func style(base: Color) -> Dictionary:
	return {
		"top": Color(minf(base.r * 1.18, 1.0), minf(base.g * 1.18, 1.0), minf(base.b * 1.18, 1.0), base.a),
		"left": Color(base.r * 0.82, base.g * 0.82, base.b * 0.84, base.a),
		"right": Color(base.r * 0.60, base.g * 0.60, base.b * 0.66, base.a),
	}


static func tint(c: Color, f: float) -> Color:
	return Color(clampf(c.r * f, 0.0, 1.0), clampf(c.g * f, 0.0, 1.0), clampf(c.b * f, 0.0, 1.0), c.a)


static func floor_cell(ci: CanvasItem, x: float, y: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([pt(x, y), pt(x + 1.0, y), pt(x + 1.0, y + 1.0), pt(x, y + 1.0)]), col)


static func floor_rect(ci: CanvasItem, x0: float, y0: float, x1: float, y1: float, col: Color, z: float = 0.0) -> void:
	ci.draw_colored_polygon(PackedVector2Array([pt(x0, y0, z), pt(x1, y0, z), pt(x1, y1, z), pt(x0, y1, z)]), col)


static func floor_outline(ci: CanvasItem, x0: float, y0: float, x1: float, y1: float, col: Color, width: float = 1.0) -> void:
	ci.draw_polyline(PackedVector2Array([pt(x0, y0), pt(x1, y0), pt(x1, y1), pt(x0, y1), pt(x0, y0)]), col, width)


## Draws a floor-level ellipse (an isometric circle) centred on grid point (cx, cy).
static func floor_ellipse(ci: CanvasItem, cx: float, cy: float, rx: float, ry: float, col: Color, angle: float = 0.0, z: float = 0.0, steps: int = 14) -> void:
	var pts := PackedVector2Array()
	for i in steps:
		var a: float = TAU * float(i) / steps
		var lx: float = cos(a) * rx
		var ly: float = sin(a) * ry
		var gx: float = cx + lx * cos(angle) - ly * sin(angle)
		var gy: float = cy + lx * sin(angle) + ly * cos(angle)
		pts.append(pt(gx, gy, z))
	ci.draw_colored_polygon(pts, col)


## Draws one (sub-)box. fx / fy say whether its +x / +y faces are outer faces that should
## be drawn; pieces of a larger object suppress their interior faces.
static func box(ci: CanvasItem, x0: float, y0: float, x1: float, y1: float, z0: float, h: float, st: Dictionary, fx: bool = true, fy: bool = true, edge: Color = Color(0, 0, 0, 0.30)) -> void:
	var z1: float = z0 + h
	if fx:
		ci.draw_colored_polygon(PackedVector2Array([pt(x1, y0, z0), pt(x1, y1, z0), pt(x1, y1, z1), pt(x1, y0, z1)]), st["right"])
	if fy:
		ci.draw_colored_polygon(PackedVector2Array([pt(x0, y1, z0), pt(x1, y1, z0), pt(x1, y1, z1), pt(x0, y1, z1)]), st["left"])
	ci.draw_colored_polygon(PackedVector2Array([pt(x0, y0, z1), pt(x1, y0, z1), pt(x1, y1, z1), pt(x0, y1, z1)]), st["top"])
	if edge.a > 0.0:
		if fx and fy:
			ci.draw_line(pt(x1, y1, z0), pt(x1, y1, z1), edge, 1.0)
		if fy:
			ci.draw_line(pt(x0, y1, z1), pt(x1, y1, z1), edge, 1.0)
		if fx:
			ci.draw_line(pt(x1, y0, z1), pt(x1, y1, z1), edge, 1.0)


## Draws a rectangle lying on a vertical plane. axis "y": plane y = const, runs along x.
## axis "x": plane x = const, runs along y. (a0..a1) horizontal extent, (z0..z1) height.
static func plane_rect(ci: CanvasItem, axis: String, plane: float, a0: float, a1: float, z0: float, z1: float, col: Color) -> void:
	var pts: PackedVector2Array
	if axis == "y":
		pts = PackedVector2Array([pt(a0, plane, z0), pt(a1, plane, z0), pt(a1, plane, z1), pt(a0, plane, z1)])
	else:
		pts = PackedVector2Array([pt(plane, a0, z0), pt(plane, a1, z0), pt(plane, a1, z1), pt(plane, a0, z1)])
	ci.draw_colored_polygon(pts, col)


static func plane_ellipse(ci: CanvasItem, axis: String, plane: float, ca: float, cz: float, ra: float, rz: float, col: Color, steps: int = 16) -> void:
	var pts := PackedVector2Array()
	for i in steps:
		var a: float = TAU * float(i) / steps
		var u: float = ca + cos(a) * ra
		var v: float = cz + sin(a) * rz
		pts.append(pt(u, plane, v) if axis == "y" else pt(plane, u, v))
	ci.draw_colored_polygon(pts, col)


static func plane_line(ci: CanvasItem, axis: String, plane: float, a0: float, z0: float, a1: float, z1: float, col: Color, width: float = 1.0) -> void:
	if axis == "y":
		ci.draw_line(pt(a0, plane, z0), pt(a1, plane, z1), col, width)
	else:
		ci.draw_line(pt(plane, a0, z0), pt(plane, a1, z1), col, width)
