class_name IsoWorld
extends Node2D
## Turns a layout dictionary (see Level1Layout) into a playable isometric scene.
##
## * Floors, rugs, footprints and soft shadows are drawn once on a single layer.
## * Walls, furniture and glass panels are split into per-cell IsoPieces whose z_index is
##   (cell.x + cell.y) * 4 + 1. Characters get the same scale, so anything nearer the
##   camera is drawn on top. Characters standing in the same cell as a solid object use
##   their position relative to its footprint to decide.
## * Collision is done in grid space with circles against axis-aligned rectangles.
## * Tall objects between the camera and the player fade out.

const Z_FLOOR := -1000
const Z_MARKERS := 450
const Z_LIGHTS := 500
const SLAB_DEPTH := 16.0

var data: Dictionary = {}
var floor_cells: Dictionary = {}
var marker_layer: Node2D
var _floor_layer: Node2D
var _light_layer: Node2D
var _solids: Dictionary = {}
var _fade: Array = []
var _wall_cells: Dictionary = {}
var _font: Font = ThemeDB.fallback_font
var _glass_h: float = 74.0


func build(d: Dictionary) -> void:
	data = d
	_glass_h = d["glass_height"]
	for r in d["rooms"]:
		var rect: Rect2i = r["rect"]
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				floor_cells[Vector2i(x, y)] = r["id"]
	for c in d["wall_cells"]:
		_wall_cells[c] = true

	_floor_layer = Node2D.new()
	_floor_layer.z_index = Z_FLOOR
	_floor_layer.z_as_relative = false
	add_child(_floor_layer)
	_floor_layer.draw.connect(_paint_floor)

	_build_walls()
	_build_partitions()
	_build_props()

	_light_layer = Node2D.new()
	_light_layer.z_index = Z_LIGHTS
	_light_layer.z_as_relative = false
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light_layer.material = mat
	add_child(_light_layer)
	_light_layer.draw.connect(_paint_lights)

	marker_layer = Node2D.new()
	marker_layer.z_index = Z_MARKERS
	marker_layer.z_as_relative = false
	add_child(marker_layer)


# ==================================================================== queries
func room_at(g: Vector2) -> String:
	return floor_cells.get(Vector2i(floori(g.x), floori(g.y)), "")


func room_name(room_id: String) -> String:
	for r in data["rooms"]:
		if r["id"] == room_id:
			return r["name"]
	return ""


func screen_bounds() -> Rect2:
	var w: float = data["width"]
	var h: float = data["height"]
	var left: float = Iso.pt(0, h).x - 120.0
	var right: float = Iso.pt(w, 0).x + 120.0
	var top: float = -float(data["wall_height"]) - 120.0
	var bottom: float = Iso.pt(w, h).y + 120.0
	return Rect2(left, top, right - left, bottom - top)


# ==================================================================== collision
func _add_solid(r: Rect2) -> void:
	var x0: int = floori(r.position.x)
	var y0: int = floori(r.position.y)
	var x1: int = floori(r.end.x - 0.0001)
	var y1: int = floori(r.end.y - 0.0001)
	for cx in range(x0, x1 + 1):
		for cy in range(y0, y1 + 1):
			var k := Vector2i(cx, cy)
			if not _solids.has(k):
				_solids[k] = []
			_solids[k].append(r)


func _circle_hits_rect(p: Vector2, radius: float, r: Rect2) -> bool:
	var nx: float = clampf(p.x, r.position.x, r.end.x)
	var ny: float = clampf(p.y, r.position.y, r.end.y)
	var dx: float = p.x - nx
	var dy: float = p.y - ny
	return dx * dx + dy * dy < radius * radius


func blocked(p: Vector2, radius: float) -> bool:
	for off in [Vector2.ZERO, Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		if not floor_cells.has(Vector2i(floori(p.x + off.x), floori(p.y + off.y))):
			return true
	for cx in range(floori(p.x - radius), floori(p.x + radius) + 1):
		for cy in range(floori(p.y - radius), floori(p.y + radius) + 1):
			var list: Array = _solids.get(Vector2i(cx, cy), [])
			for r in list:
				if _circle_hits_rect(p, radius, r):
					return true
	return false


func move(pos: Vector2, delta: Vector2, radius: float, others: Array = []) -> Vector2:
	## Moves a circle, sliding along obstacles (axes resolved separately).
	var np: Vector2 = pos
	var tx := Vector2(pos.x + delta.x, pos.y)
	if not blocked(tx, radius) and not _hits_actor(tx, radius, others):
		np = tx
	var ty := Vector2(np.x, np.y + delta.y)
	if not blocked(ty, radius) and not _hits_actor(ty, radius, others):
		np = ty
	return np


func _hits_actor(p: Vector2, radius: float, others: Array) -> bool:
	for o in others:
		if p.distance_to(o) < radius + 0.38:
			return true
	return false


## Walkable reachability for tests: flood fill over a coarse grid.
func reachable_from(start: Vector2, radius: float, step: float = 0.25) -> Dictionary:
	var seen: Dictionary = {}
	var queue: Array = [Vector2i(roundi(start.x / step), roundi(start.y / step))]
	seen[queue[0]] = true
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in dirs:
			var n: Vector2i = c + d
			if seen.has(n):
				continue
			var p := Vector2(n.x * step, n.y * step)
			if blocked(p, radius):
				continue
			seen[n] = true
			queue.append(n)
	return seen


# ==================================================================== depth
func depth_for(g: Vector2) -> int:
	var cx: int = floori(g.x)
	var cy: int = floori(g.y)
	var sub: int = 2
	for r in _solids.get(Vector2i(cx, cy), []):
		var behind: bool = g.x <= r.position.x or g.y <= r.position.y
		var front: bool = g.x >= r.end.x or g.y >= r.end.y
		if behind and not front:
			sub = 0
	return (cx + cy) * 4 + sub


func update_fade(player_g: Vector2, delta: float) -> void:
	var pk: int = floori(player_g.x) + floori(player_g.y)
	var ps: Vector2 = Iso.to_screen(player_g)
	for f in _fade:
		var node: Node2D = f["node"]
		var target: float = 1.0
		if f["key"] > pk:
			var dx: float = absf(f["sx"] - ps.x)
			if dx < 80.0 and f["sy"] > ps.y - 12.0 and f["sy"] - f["h"] < ps.y:
				target = 0.32
		node.modulate.a = move_toward(node.modulate.a, target, delta * 4.0)


# ==================================================================== piece creation
func _add_piece(cell: Vector2i, painter: Callable, sub: int = 1) -> IsoPiece:
	var p := IsoPiece.new()
	p.z_index = (cell.x + cell.y) * 4 + sub
	p.painter = painter
	add_child(p)
	return p


func _register_fade(piece: IsoPiece, cell: Vector2i, h: float) -> void:
	if h < 40.0:
		return
	var c: Vector2 = Iso.pt(cell.x + 0.5, cell.y + 0.5)
	_fade.append({"node": piece, "key": cell.x + cell.y, "sx": c.x, "sy": c.y, "h": h})


func _build_walls() -> void:
	var wh: float = data["wall_height"]
	var st_y: Dictionary = Iso.style(data["wall_y_color"])
	var st_x: Dictionary = Iso.style(data["wall_x_color"])
	for c in data["wall_cells"]:
		var cell: Vector2i = c
		var is_row: bool = cell.y == 0
		var fx: bool = not _wall_cells.has(Vector2i(cell.x + 1, cell.y))
		var fy: bool = not _wall_cells.has(Vector2i(cell.x, cell.y + 1))
		var decors: Array = []
		for d in data["wall_decor"]:
			if (d["axis"] == "y") == is_row:
				decors.append(d)
		var info := {
			"r": [float(cell.x), float(cell.y), float(cell.x + 1), float(cell.y + 1)],
			"z": 0.0, "h": wh, "st": st_y if is_row else st_x, "fx": fx, "fy": fy,
			"decor": decors, "kind": "wall", "row": is_row,
		}
		_add_piece(cell, Callable(self, "_paint_piece").bind(info))
		_add_solid(Rect2(cell.x, cell.y, 1, 1))


func _build_partitions() -> void:
	var posts: Dictionary = {}
	var gh: float = _glass_h
	for p in data["partitions"]:
		var a: float = p["from"]
		var b: float = p["to"]
		var at: float = p["at"]
		var rect: Array
		if p["axis"] == "v":
			rect = [at - 0.08, a, at + 0.08, b]
			posts[Vector2(at, a)] = true
			posts[Vector2(at, b)] = true
		else:
			rect = [a, at - 0.08, b, at + 0.08]
			posts[Vector2(a, at)] = true
			posts[Vector2(b, at)] = true
		_add_solid(Rect2(rect[0], rect[1], rect[2] - rect[0], rect[3] - rect[1]))
		_split_box(rect, 0.0, gh, {"kind": "glass"})
	for pp in posts:
		var v: Vector2 = pp
		var pr: Array = [v.x - 0.11, v.y - 0.11, v.x + 0.11, v.y + 0.11]
		_add_solid(Rect2(pr[0], pr[1], 0.22, 0.22))
		_split_box(pr, 0.0, gh, {"kind": "post"})


func _build_props() -> void:
	for pr in data["props"]:
		var kind: String = pr["kind"]
		if kind == "rope":
			var a: Array = pr["a"]
			var b: Array = pr["b"]
			var cell := Vector2i(floori(maxf(a[0], b[0]) - 0.001), floori(maxf(a[1], b[1]) - 0.001))
			_add_piece(cell, Callable(self, "_paint_rope").bind(pr), 2)
			var rr := Rect2(minf(a[0], b[0]) - 0.06, minf(a[1], b[1]) - 0.06, absf(a[0] - b[0]) + 0.12, absf(a[1] - b[1]) + 0.12)
			_add_solid(rr)
			continue
		var r: Array = pr["r"]
		if pr.get("solid", false):
			_add_solid(Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]))
		if kind == "glass_open":
			var cell2 := Vector2i(floori(r[2] - 0.001), floori(r[3] - 0.001))
			_add_piece(cell2, Callable(self, "_paint_glass_frame").bind(pr), 3)
			continue
		var extra: Dictionary = {"kind": kind, "decor": pr.get("decor", [])}
		_split_box(r, pr["z"], pr["h"], extra, Iso.style(pr["base"]))


## Splits a box into one IsoPiece per grid cell so depth sorting stays correct.
func _split_box(r: Array, z0: float, h: float, extra: Dictionary, st: Dictionary = {}) -> void:
	var x0: float = r[0]
	var y0: float = r[1]
	var x1: float = r[2]
	var y1: float = r[3]
	for cx in range(floori(x0), floori(x1 - 0.0001) + 1):
		for cy in range(floori(y0), floori(y1 - 0.0001) + 1):
			var sx0: float = maxf(x0, cx)
			var sy0: float = maxf(y0, cy)
			var sx1: float = minf(x1, cx + 1)
			var sy1: float = minf(y1, cy + 1)
			var info: Dictionary = extra.duplicate()
			info["r"] = [sx0, sy0, sx1, sy1]
			info["z"] = z0
			info["h"] = h
			info["st"] = st
			info["fx"] = is_equal_approx(sx1, x1)
			info["fy"] = is_equal_approx(sy1, y1)
			info["full"] = [x0, y0, x1, y1]
			var cell := Vector2i(cx, cy)
			var piece := _add_piece(cell, Callable(self, "_paint_piece").bind(info))
			_register_fade(piece, cell, h + z0)


# ==================================================================== painting: pieces
func _paint_piece(ci: CanvasItem, info: Dictionary) -> void:
	var r: Array = info["r"]
	var kind: String = info["kind"]
	var h: float = info["h"]
	var z0: float = info["z"]
	match kind:
		"glass":
			_paint_glass_panel(ci, info)
			return
		"post":
			Iso.box(ci, r[0], r[1], r[2], r[3], 0.0, h, Iso.style(Color(0.35, 0.4, 0.48)), info["fx"], info["fy"])
			return
		"wall":
			_paint_wall(ci, info)
			return
		_:
			pass
	var st: Dictionary = info["st"]
	Iso.box(ci, r[0], r[1], r[2], r[3], z0, h, st, info["fx"], info["fy"])
	if kind == "plant":
		var cx: float = (r[0] + r[2]) * 0.5
		var cy: float = (r[1] + r[3]) * 0.5
		var base: Vector2 = Iso.pt(cx, cy, 14.0)
		for i in 7:
			var a: float = TAU * i / 7.0
			var tip: Vector2 = base + Vector2(cos(a) * 11.0, -16.0 - 9.0 * absf(sin(a * 1.7)) + sin(a) * 3.0)
			ci.draw_colored_polygon(PackedVector2Array([base + Vector2(-2, 0), tip, base + Vector2(2, 0)]), Color(0.18, 0.45 + 0.05 * (i % 3), 0.26))
		ci.draw_circle(base + Vector2(0, -10), 6.0, Color(0.2, 0.5, 0.3))
	var decor: Array = info.get("decor", [])
	if not decor.is_empty():
		_paint_decors(ci, decor, r)


func _paint_wall(ci: CanvasItem, info: Dictionary) -> void:
	var r: Array = info["r"]
	var h: float = info["h"]
	var st: Dictionary = info["st"]
	Iso.box(ci, r[0], r[1], r[2], r[3], 0.0, h, st, info["fx"], info["fy"], Color(0, 0, 0, 0.22))
	var row: bool = info["row"]
	# skirting board and crown moulding on the visible face
	if row:
		Iso.plane_rect(ci, "y", r[3], r[0], r[2], 0.0, 7.0, Iso.tint(st["left"], 0.6))
		Iso.plane_rect(ci, "y", r[3], r[0], r[2], h - 7.0, h, Iso.tint(st["left"], 1.25))
	else:
		Iso.plane_rect(ci, "x", r[2], r[1], r[3], 0.0, 7.0, Iso.tint(st["right"], 0.6))
		Iso.plane_rect(ci, "x", r[2], r[1], r[3], h - 7.0, h, Iso.tint(st["right"], 1.3))
	_paint_decors(ci, info["decor"], r)


func _paint_glass_panel(ci: CanvasItem, info: Dictionary) -> void:
	var r: Array = info["r"]
	var gh: float = info["h"]
	var fx: bool = info["fx"]
	var fy: bool = info["fy"]
	var glass := {"top": Color(0.7, 0.9, 1.0, 0.30), "left": Color(0.6, 0.85, 1.0, 0.13), "right": Color(0.5, 0.75, 1.0, 0.10)}
	Iso.box(ci, r[0], r[1], r[2], r[3], 5.0, gh - 9.0, glass, fx, fy, Color(0, 0, 0, 0))
	var rail := Iso.style(Color(0.32, 0.38, 0.46))
	Iso.box(ci, r[0], r[1], r[2], r[3], 0.0, 5.0, rail, fx, fy, Color(0, 0, 0, 0.3))
	Iso.box(ci, r[0], r[1], r[2], r[3], gh - 4.0, 4.0, rail, fx, fy, Color(0, 0, 0, 0.3))
	# a soft diagonal reflection on the long faces
	var along_x: bool = (r[2] - r[0]) >= (r[3] - r[1])
	if along_x:
		var m: float = (r[0] + r[2]) * 0.5
		Iso.plane_line(ci, "y", r[3], m - 0.2, 12.0, m + 0.1, gh - 10.0, Color(1, 1, 1, 0.16), 2.0)
	else:
		var m2: float = (r[1] + r[3]) * 0.5
		Iso.plane_line(ci, "x", r[2], m2 - 0.2, 12.0, m2 + 0.1, gh - 10.0, Color(1, 1, 1, 0.16), 2.0)


func _paint_glass_frame(ci: CanvasItem, pr: Dictionary) -> void:
	## The (open, empty) glass frame of the display case: edges only, so it reads as open.
	var r: Array = pr["r"]
	var z0: float = pr["z"]
	var z1: float = z0 + pr["h"]
	var col := Color(0.75, 0.92, 1.0, 0.85)
	var corners: Array = [Vector2(r[0], r[1]), Vector2(r[2], r[1]), Vector2(r[2], r[3]), Vector2(r[0], r[3])]
	for c in corners:
		ci.draw_line(Iso.pt(c.x, c.y, z0), Iso.pt(c.x, c.y, z1), col, 1.5)
	var top := PackedVector2Array()
	for c in corners:
		top.append(Iso.pt(c.x, c.y, z1))
	top.append(top[0])
	ci.draw_polyline(top, col, 1.5)
	var base := PackedVector2Array()
	for c in corners:
		base.append(Iso.pt(c.x, c.y, z0))
	base.append(base[0])
	ci.draw_polyline(base, Color(0.75, 0.92, 1.0, 0.5), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([top[0], top[1], top[2], top[3]]), Color(0.7, 0.9, 1.0, 0.06))


func _paint_rope(ci: CanvasItem, pr: Dictionary) -> void:
	var a: Array = pr["a"]
	var b: Array = pr["b"]
	var z: float = pr["z"]
	var p0: Vector2 = Iso.pt(a[0], a[1], z)
	var p1: Vector2 = Iso.pt(b[0], b[1], z)
	var pts := PackedVector2Array()
	for i in 9:
		var t: float = i / 8.0
		pts.append(p0.lerp(p1, t) + Vector2(0, 3.0 * sin(PI * t)))
	ci.draw_polyline(pts, Color(0.62, 0.1, 0.16), 2.5)


# ==================================================================== painting: wall decor
func _paint_decors(ci: CanvasItem, decors: Array, rect: Array) -> void:
	for d in decors:
		var lo: float = rect[0] if d["axis"] == "y" else rect[1]
		var hi: float = rect[2] if d["axis"] == "y" else rect[3]
		var a: float = d["a"]
		var b: float = d["b"]
		var u0: float = (maxf(lo, a) - a) / (b - a)
		var u1: float = (minf(hi, b) - a) / (b - a)
		if u1 <= u0:
			continue
		var clip := Vector2(u0, u1)
		match d["kind"]:
			"window": _d_window(ci, d, clip)
			"painting": _d_painting(ci, d, clip)
			"door": _d_door(ci, d, clip)
			"lockers": _d_lockers(ci, d, clip)
			"board": _d_board(ci, d, clip)
			"screens": _d_screens(ci, d, clip)
			"screen": _d_screen(ci, d, clip)
			"clock": _d_clock(ci, d, clip)
			"poster": _d_poster(ci, d, clip)
			"shutter": _d_shutter(ci, d, clip)
			"main_door": _d_main_door(ci, d, clip)
			"panel": _d_panel(ci, d, clip)
			"steel": _d_steel(ci, d, clip)


func _wr(ci: CanvasItem, d: Dictionary, clip: Vector2, u0: float, u1: float, v0: float, v1: float, col: Color) -> void:
	var lo: float = maxf(u0, clip.x)
	var hi: float = minf(u1, clip.y)
	if hi <= lo:
		return
	var a: float = d["a"]
	var b: float = d["b"]
	var z0: float = d["z0"]
	var z1: float = d["z1"]
	Iso.plane_rect(ci, d["axis"], d["plane"], a + (b - a) * lo, a + (b - a) * hi, z0 + (z1 - z0) * v0, z0 + (z1 - z0) * v1, col)


func _wt(ci: CanvasItem, d: Dictionary, clip: Vector2, u: float, v: float, text: String, size: int, col: Color) -> void:
	if clip.y < 0.999:
		return  # text is drawn by the LAST piece of the decor so later cells can't overpaint it
	var a: float = d["a"]
	var b: float = d["b"]
	var z0: float = d["z0"]
	var z1: float = d["z1"]
	var pos: Vector2
	var pa: float = a + (b - a) * u
	var pz: float = z0 + (z1 - z0) * v
	pos = Iso.pt(pa, d["plane"], pz) if d["axis"] == "y" else Iso.pt(d["plane"], pa, pz)
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string(_font, pos + Vector2(-w * 0.5, size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _d_window(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	var frame := Color(0.2, 0.15, 0.11)
	_wr(ci, d, clip, 0, 1, 0, 1, frame)
	_wr(ci, d, clip, 0.05, 0.95, 0.06, 0.94, Color(0.05, 0.09, 0.2))
	_wr(ci, d, clip, 0.05, 0.95, 0.06, 0.42, Color(0.09, 0.15, 0.31))
	_wr(ci, d, clip, 0.62, 0.8, 0.62, 0.8, Color(0.88, 0.92, 1.0))
	_wr(ci, d, clip, 0.67, 0.84, 0.6, 0.84, Color(0.05, 0.09, 0.2))
	_wr(ci, d, clip, 0.485, 0.515, 0.06, 0.94, frame)
	_wr(ci, d, clip, 0.05, 0.95, 0.5, 0.54, frame)
	_wr(ci, d, clip, 0, 1, 0, 0.05, Color(0.45, 0.4, 0.33))


func _d_painting(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.72, 0.55, 0.22))
	_wr(ci, d, clip, 0.05, 0.95, 0.06, 0.94, d["c3"])
	_wr(ci, d, clip, 0.14, 0.55, 0.2, 0.72, d["c1"])
	_wr(ci, d, clip, 0.5, 0.86, 0.3, 0.8, d["c2"])
	_wr(ci, d, clip, 0.3, 0.7, 0.1, 0.3, Iso.tint(d["c1"], 0.6))
	_wr(ci, d, clip, 0.3, 0.7, 0.94, 1.0, Color(0.95, 0.85, 0.5, 0.4))


func _d_door(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	var col: Color = d["color"]
	_wr(ci, d, clip, 0, 1, 0, 1, Iso.tint(col, 0.55))
	_wr(ci, d, clip, 0.08, 0.92, 0.04, 0.96, col)
	_wr(ci, d, clip, 0.18, 0.82, 0.58, 0.88, Iso.tint(col, 0.8))
	_wr(ci, d, clip, 0.18, 0.82, 0.12, 0.5, Iso.tint(col, 0.8))
	_wr(ci, d, clip, 0.74, 0.84, 0.42, 0.48, Color(0.85, 0.7, 0.3))
	_wr(ci, d, clip, 0.0, 1.0, 1.08, 1.3, Color(0.82, 0.68, 0.3))
	_wt(ci, d, clip, 0.5, 1.19, d["label"], 7, Color(0.1, 0.08, 0.04))
	if d.get("label", "") == "GENERATOR":
		_wr(ci, d, clip, 0.02, 0.12, 0.5, 0.56, Color(0.15, 0.15, 0.18))  # empty coat hook beside the door


func _d_lockers(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	for i in 3:
		var u0: float = 0.03 + i * 0.33
		_wr(ci, d, clip, u0, u0 + 0.3, 0, 1, Color(0.33, 0.4, 0.5))
		_wr(ci, d, clip, u0 + 0.03, u0 + 0.27, 0.05, 0.95, Color(0.4, 0.48, 0.58))
		for k in 3:
			_wr(ci, d, clip, u0 + 0.07, u0 + 0.23, 0.78 + k * 0.045, 0.795 + k * 0.045, Color(0.15, 0.18, 0.24))
		_wr(ci, d, clip, u0 + 0.2, u0 + 0.24, 0.45, 0.5, Color(0.85, 0.85, 0.9))


func _d_board(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.3, 0.24, 0.18))
	_wr(ci, d, clip, 0.05, 0.95, 0.05, 0.95, Color(0.55, 0.4, 0.26))
	_wr(ci, d, clip, 0.12, 0.62, 0.3, 0.9, Color(0.93, 0.93, 0.88))
	for k in 6:
		_wr(ci, d, clip, 0.17, 0.57, 0.36 + k * 0.08, 0.4 + k * 0.08, Color(0.3, 0.3, 0.34))
	_wr(ci, d, clip, 0.66, 0.9, 0.5, 0.86, Color(0.95, 0.85, 0.4))
	_wr(ci, d, clip, 0.66, 0.88, 0.12, 0.4, Color(0.9, 0.9, 0.95))
	_wr(ci, d, clip, 0.34, 0.4, 0.88, 0.95, Color(0.8, 0.1, 0.1))


func _d_screens(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.08, 0.09, 0.12))
	for i in 3:
		var u0: float = 0.02 + i * 0.33
		_wr(ci, d, clip, u0, u0 + 0.3, 0.06, 0.94, Color(0.03, 0.04, 0.06))
		var glow := Color(0.2, 0.55 + i * 0.1, 0.62, 0.9)
		_wr(ci, d, clip, u0 + 0.02, u0 + 0.28, 0.1, 0.9, glow)
		_wr(ci, d, clip, u0 + 0.05, u0 + 0.25, 0.55, 0.6, Color(0.7, 1.0, 1.0, 0.4))
		_wr(ci, d, clip, u0 + 0.06, u0 + 0.14, 0.2, 0.4, Color(0.08, 0.2, 0.25))
		_wr(ci, d, clip, u0 + 0.16, u0 + 0.24, 0.65, 0.8, Color(0.08, 0.2, 0.25))


func _d_screen(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	var glow: Color = d["glow"]
	_wr(ci, d, clip, 0, 1, 0, 1, Color(glow.r * 0.7, glow.g * 0.7, glow.b * 0.7))
	_wr(ci, d, clip, 0.08, 0.92, 0.15, 0.85, glow)
	_wr(ci, d, clip, 0.15, 0.6, 0.3, 0.38, Color(1, 1, 1, 0.45))
	_wr(ci, d, clip, 0.15, 0.85, 0.5, 0.56, Color(1, 1, 1, 0.25))


func _d_clock(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	if clip.x > 0.01 or clip.y < 0.99:
		return
	var a: float = d["a"]
	var b: float = d["b"]
	var z0: float = d["z0"]
	var z1: float = d["z1"]
	var cu: float = (a + b) * 0.5
	var cz: float = (z0 + z1) * 0.5
	Iso.plane_ellipse(ci, d["axis"], d["plane"], cu, cz, (b - a) * 0.5, (z1 - z0) * 0.5, Color(0.2, 0.18, 0.16))
	Iso.plane_ellipse(ci, d["axis"], d["plane"], cu, cz, (b - a) * 0.42, (z1 - z0) * 0.42, Color(0.9, 0.9, 0.85))
	Iso.plane_line(ci, d["axis"], d["plane"], cu, cz, cu, cz + (z1 - z0) * 0.32, Color(0.1, 0.1, 0.1), 1.5)
	Iso.plane_line(ci, d["axis"], d["plane"], cu, cz, cu + (b - a) * 0.28, cz - (z1 - z0) * 0.05, Color(0.1, 0.1, 0.1), 1.5)


func _d_poster(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.92, 0.9, 0.82))
	_wr(ci, d, clip, 0.0, 1.0, 0.72, 1.0, Color(0.72, 0.16, 0.14))
	for k in 4:
		_wr(ci, d, clip, 0.12, 0.88 - (k % 2) * 0.2, 0.15 + k * 0.1, 0.19 + k * 0.1, Color(0.3, 0.3, 0.34))
	_wt(ci, d, clip, 0.5, 0.86, d.get("title", ""), 8, Color(1, 1, 1))


func _d_shutter(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.25, 0.27, 0.3))
	_wr(ci, d, clip, 0.04, 0.96, 0.0, 0.96, Color(0.45, 0.48, 0.52))
	for k in 12:
		_wr(ci, d, clip, 0.04, 0.96, 0.1 + k * 0.07, 0.115 + k * 0.07, Color(0.3, 0.33, 0.37))
	_wr(ci, d, clip, 0.04, 0.96, 0.0, 0.07, Color(1.0, 0.85, 0.4, 0.9))
	for k in 5:
		_wr(ci, d, clip, 0.0 + k * 0.2, 0.1 + k * 0.2, 0.0, 0.04, Color(0.9, 0.75, 0.1) if k % 2 == 0 else Color(0.1, 0.1, 0.1))


func _d_main_door(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.22, 0.16, 0.1))
	_wr(ci, d, clip, 0.05, 0.47, 0.05, 0.85, Color(0.55, 0.72, 0.85))
	_wr(ci, d, clip, 0.53, 0.95, 0.05, 0.85, Color(0.55, 0.72, 0.85))
	_wr(ci, d, clip, 0.05, 0.47, 0.05, 0.4, Color(0.4, 0.55, 0.68))
	_wr(ci, d, clip, 0.53, 0.95, 0.05, 0.4, Color(0.4, 0.55, 0.68))
	_wr(ci, d, clip, 0.4, 0.44, 0.35, 0.55, Color(0.9, 0.75, 0.3))
	_wr(ci, d, clip, 0.56, 0.6, 0.35, 0.55, Color(0.9, 0.75, 0.3))
	_wr(ci, d, clip, 0.0, 1.0, 1.0, 1.18, Color(0.82, 0.68, 0.3))
	_wt(ci, d, clip, 0.5, 1.09, d.get("label", ""), 9, Color(0.1, 0.08, 0.04))


func _d_panel(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.12, 0.13, 0.17))
	_wr(ci, d, clip, 0.1, 0.9, 0.55, 0.9, Color(0.1, 0.25, 0.2))
	_wr(ci, d, clip, 0.15, 0.3, 0.2, 0.4, Color(0.2, 0.9, 0.4))
	_wr(ci, d, clip, 0.4, 0.55, 0.2, 0.4, Color(0.95, 0.7, 0.2))
	_wr(ci, d, clip, 0.65, 0.8, 0.2, 0.4, Color(0.9, 0.2, 0.2))
	_wr(ci, d, clip, 0.25, 0.75, -0.7, 0.0, Color(0.93, 0.93, 0.88))
	for k in 3:
		_wr(ci, d, clip, 0.32, 0.68, -0.55 + k * 0.17, -0.5 + k * 0.17, Color(0.35, 0.35, 0.4))


func _d_steel(ci: CanvasItem, d: Dictionary, clip: Vector2) -> void:
	_wr(ci, d, clip, 0, 1, 0, 1, Color(0.2, 0.22, 0.26))
	_wr(ci, d, clip, 0.04, 0.96, 0.03, 0.97, Color(0.3, 0.33, 0.38))
	_wr(ci, d, clip, 0.04, 0.96, 0.55, 0.58, Color(0.2, 0.22, 0.26))
	_wr(ci, d, clip, 0.1, 0.3, 0.38, 0.5, Color(0.05, 0.06, 0.08))
	_wr(ci, d, clip, 0.15, 0.25, 0.42, 0.46, Color(0.95, 0.25, 0.2))
	_wr(ci, d, clip, 0.3, 0.7, 0.72, 0.92, Color(0.9, 0.78, 0.2))
	_wt(ci, d, clip, 0.5, 0.82, "SC-2", 9, Color(0.1, 0.08, 0.02))


# ==================================================================== painting: floor layer
func _paint_floor() -> void:
	var ci: CanvasItem = _floor_layer
	var floors: Dictionary = data["floors"]
	# slab edges (the thickness of the floor on the two visible, open sides)
	for k in floor_cells:
		var c: Vector2i = k
		var dark := Color(0.06, 0.06, 0.09)
		if not floor_cells.has(Vector2i(c.x + 1, c.y)):
			ci.draw_colored_polygon(PackedVector2Array([Iso.pt(c.x + 1, c.y), Iso.pt(c.x + 1, c.y + 1), Iso.pt(c.x + 1, c.y + 1, -SLAB_DEPTH), Iso.pt(c.x + 1, c.y, -SLAB_DEPTH)]), Color(0.09, 0.09, 0.13))
		if not floor_cells.has(Vector2i(c.x, c.y + 1)):
			ci.draw_colored_polygon(PackedVector2Array([Iso.pt(c.x, c.y + 1), Iso.pt(c.x + 1, c.y + 1), Iso.pt(c.x + 1, c.y + 1, -SLAB_DEPTH), Iso.pt(c.x, c.y + 1, -SLAB_DEPTH)]), dark)
	# floor tiles
	for r in data["rooms"]:
		var rect: Rect2i = r["rect"]
		var pair: Array = floors[r["floor"]]
		var style: String = r["floor"]
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				var base: Color = pair[(x + y) % 2]
				var jitter: float = 1.0 + (float((x * 7 + y * 13) % 5) - 2.0) * 0.012
				Iso.floor_cell(ci, x, y, Iso.tint(base, jitter))
				match style:
					"wood":
						for k in 2:
							var yy: float = y + (k + 1) / 3.0
							ci.draw_line(Iso.pt(x, yy), Iso.pt(x + 1, yy), Color(0, 0, 0, 0.16), 1.0)
					"marble", "tile", "concrete":
						Iso.floor_outline(ci, x, y, x + 1, y + 1, Color(0, 0, 0, 0.12))
					"carpet":
						Iso.floor_rect(ci, x + 0.12, y + 0.12, x + 0.88, y + 0.88, Color(0, 0, 0, 0.06))
	# soft contact shadow along the base of the two back walls
	for c in data["wall_cells"]:
		var w: Vector2i = c
		if w.y == 0 and w.x >= 1:
			Iso.floor_rect(ci, w.x, 1.0, w.x + 1, 1.45, Color(0, 0, 0, 0.30))
		elif w.x == 0 and w.y >= 1:
			Iso.floor_rect(ci, 1.0, w.y, 1.45, w.y + 1, Color(0, 0, 0, 0.30))
	# rugs, mats, footprints
	for dec in data["decals"]:
		if dec["kind"] == "rect":
			var rr: Array = dec["r"]
			Iso.floor_rect(ci, rr[0], rr[1], rr[2], rr[3], dec["color"])
			Iso.floor_outline(ci, rr[0], rr[1], rr[2], rr[3], dec["border"], 2.0)
			Iso.floor_outline(ci, rr[0] + 0.25, rr[1] + 0.25, rr[2] - 0.25, rr[3] - 0.25, Color(dec["border"].r, dec["border"].g, dec["border"].b, 0.35), 1.0)
		elif dec["kind"] == "prints":
			_paint_prints(ci, dec)
	# drop shadows of furniture
	for pr in data["props"]:
		if pr["kind"] == "rope" or pr["kind"] == "glass_open":
			continue
		if pr["z"] > 0.0 or pr["h"] < 10.0:
			continue
		var r: Array = pr["r"]
		var o: float = clampf(float(pr["h"]) / 100.0, 0.12, 0.55)
		ci.draw_colored_polygon(PackedVector2Array([
			Iso.pt(r[0], r[3]), Iso.pt(r[0] + o, r[3] + o), Iso.pt(r[2] + o, r[3] + o),
			Iso.pt(r[2] + o, r[1] + o), Iso.pt(r[2], r[1]), Iso.pt(r[2], r[3])]), Color(0, 0, 0, 0.30))


func _paint_prints(ci: CanvasItem, dec: Dictionary) -> void:
	var pts: Array = dec["pts"]
	var col: Color = dec["color"]
	var boot: bool = dec["shoe"] == "boot"
	for i in pts.size():
		var p: Vector2 = pts[i]
		var nxt: Vector2 = pts[mini(i + 1, pts.size() - 1)] if i < pts.size() - 1 else p + (p - pts[i - 1])
		var dir: Vector2 = (nxt - p).normalized()
		var ang: float = dir.angle()
		var side: float = 0.11 if i % 2 == 0 else -0.11
		var c: Vector2 = p + Vector2(-dir.y, dir.x) * side
		if boot:
			Iso.floor_ellipse(ci, c.x, c.y, 0.2, 0.095, col, ang)
			var heel: Vector2 = c - dir * 0.26
			Iso.floor_ellipse(ci, heel.x, heel.y, 0.085, 0.085, col, ang)
			for k in 3:
				var tp: Vector2 = c + dir * (-0.08 + 0.08 * k)
				Iso.floor_ellipse(ci, tp.x, tp.y, 0.018, 0.07, Color(0, 0, 0, 0.5), ang)
		else:
			Iso.floor_ellipse(ci, c.x, c.y, 0.17, 0.075, col, ang)
			var heel2: Vector2 = c - dir * 0.2
			Iso.floor_ellipse(ci, heel2.x, heel2.y, 0.06, 0.06, col, ang)


# ==================================================================== painting: lights
func _paint_lights() -> void:
	## Light pools are painted per floor sub-tile, so they can never glow outside the building.
	var sub: int = 3
	var step: float = 1.0 / sub
	for l in data["lights"]:
		var pos: Vector2 = l["pos"]
		var col: Color = l["color"]
		var radius: float = l["r"]
		var peak: float = float(l["a"]) * 1.25
		for cx in range(floori(pos.x - radius), ceili(pos.x + radius)):
			for cy in range(floori(pos.y - radius), ceili(pos.y + radius)):
				if not floor_cells.has(Vector2i(cx, cy)):
					continue
				for sx in sub:
					for sy in sub:
						var x0: float = cx + sx * step
						var y0: float = cy + sy * step
						var dist: float = Vector2(x0 + step * 0.5, y0 + step * 0.5).distance_to(pos) / radius
						if dist >= 1.0:
							continue
						var alpha: float = peak * pow(1.0 - dist, 1.7)
						Iso.floor_rect(_light_layer, x0, y0, x0 + step, y0 + step, Color(col.r, col.g, col.b, alpha))
