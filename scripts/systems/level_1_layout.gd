class_name Level1Layout
extends RefCounted
## All level-specific content for Level 1 (Royal Museum) as plain data. IsoWorld turns it
## into floors, walls, furniture, collision and lighting. A future level only needs its own
## layout script with the same keys.
##
## Grid: x runs to the lower-right, y to the lower-left. One cell = one tile.
##
##   x:  0        8                 19   23      28
##   y=0 +--------+-----------------+----+--------+   back walls (drawn tall)
##       |Security|  Main Gallery   |Staff| Storage|
##       | Desk   |                 |Corr.|        |
##  y=11 +--door--+---archway-------+ (L) +--------+
##       |        Entrance Area     |    |
##  y=17 +--------------------------+----+


static func _b(x0: float, y0: float, x1: float, y1: float, h: float, col: Color, z0: float = 0.0, solid: bool = true, decor: Array = []) -> Dictionary:
	return {"kind": "box", "r": [x0, y0, x1, y1], "h": h, "z": z0, "base": col, "solid": solid, "decor": decor}


static func _plant(x: float, y: float) -> Dictionary:
	return {"kind": "plant", "r": [x, y, x + 0.8, y + 0.8], "h": 14.0, "z": 0.0, "base": Color(0.42, 0.27, 0.2), "solid": true, "decor": []}


static func _monitor(x0: float, y0: float, x1: float, y1: float, z0: float, glow: Color) -> Dictionary:
	var d := {"kind": "screen", "axis": "x", "plane": 0.0, "a": 0.0, "b": 1.0, "z0": 0.0, "z1": 1.0, "glow": glow}
	d["axis"] = "y"
	d["plane"] = y1
	d["a"] = x0 + 0.07
	d["b"] = x1 - 0.07
	d["z0"] = z0 + 4.0
	d["z1"] = z0 + 15.0
	return _b(x0, y0, x1, y1, 17.0, Color(0.12, 0.13, 0.17), z0, false, [d])


static func _wall_decor(kind: String, axis: String, a: float, b: float, z0: float, z1: float, extra: Dictionary = {}) -> Dictionary:
	var d := {"kind": kind, "axis": axis, "plane": 1.0, "a": a, "b": b, "z0": z0, "z1": z1}
	for k in extra:
		d[k] = extra[k]
	return d


static func data() -> Dictionary:
	var rooms: Array = [
		{"id": "security", "name": "Security Desk", "rect": Rect2i(1, 1, 7, 10), "floor": "tile"},
		{"id": "gallery", "name": "Main Gallery", "rect": Rect2i(8, 1, 11, 10), "floor": "marble"},
		{"id": "entrance", "name": "Entrance Area", "rect": Rect2i(1, 11, 18, 6), "floor": "wood"},
		{"id": "corridor", "name": "Staff Corridor", "rect": Rect2i(19, 1, 4, 16), "floor": "carpet"},
		{"id": "storage", "name": "Storage Room", "rect": Rect2i(23, 1, 5, 9), "floor": "concrete"},
	]
	var floors := {
		"marble": [Color(0.47, 0.49, 0.58), Color(0.42, 0.44, 0.53)],
		"tile": [Color(0.26, 0.38, 0.43), Color(0.23, 0.34, 0.39)],
		"wood": [Color(0.44, 0.30, 0.19), Color(0.40, 0.27, 0.17)],
		"carpet": [Color(0.38, 0.15, 0.22), Color(0.35, 0.13, 0.20)],
		"concrete": [Color(0.32, 0.33, 0.36), Color(0.29, 0.30, 0.33)],
	}

	# ---- opaque back walls (cells). Row y=0 and column x=0 are the two walls the camera sees.
	var wall_cells: Array = []
	for x in range(0, 28):
		wall_cells.append(Vector2i(x, 0))
	for y in range(1, 17):
		wall_cells.append(Vector2i(0, y))

	# Decor on the y=0 wall is painted on the +y face (plane y = 1); on the x=0 wall on the +x face (plane x = 1).
	var wall_decor: Array = [
		# Security Desk
		_wall_decor("screens", "y", 2.2, 6.4, 36.0, 72.0),
		_wall_decor("clock", "y", 7.0, 7.7, 58.0, 78.0),
		_wall_decor("poster", "x", 3.0, 4.6, 34.0, 70.0, {"title": "SECURITY"}),
		_wall_decor("poster", "x", 6.3, 7.5, 44.0, 70.0, {"title": "EXIT"}),
		# Main Gallery
		_wall_decor("window", "y", 10.0, 12.2, 24.0, 80.0),
		_wall_decor("painting", "y", 13.6, 15.2, 36.0, 76.0, {"c1": Color(0.7, 0.3, 0.25), "c2": Color(0.9, 0.75, 0.4), "c3": Color(0.2, 0.3, 0.5)}),
		_wall_decor("painting", "y", 16.2, 17.9, 36.0, 76.0, {"c1": Color(0.2, 0.45, 0.4), "c2": Color(0.85, 0.85, 0.7), "c3": Color(0.5, 0.25, 0.4)}),
		# Staff Corridor
		_wall_decor("lockers", "y", 19.05, 19.95, 4.0, 78.0),
		_wall_decor("door", "y", 20.1, 20.9, 0.0, 70.0, {"label": "ARCHIVE", "color": Color(0.36, 0.26, 0.2)}),
		_wall_decor("door", "y", 21.1, 21.9, 0.0, 70.0, {"label": "GENERATOR", "color": Color(0.3, 0.32, 0.36)}),
		_wall_decor("board", "y", 22.05, 22.95, 24.0, 74.0),
		# Storage Room
		_wall_decor("shutter", "y", 25.5, 27.5, 0.0, 74.0),
		# Entrance Area (x = 0 wall)
		_wall_decor("main_door", "x", 13.0, 15.0, 0.0, 80.0, {"label": "ROYAL MUSEUM"}),
		_wall_decor("panel", "x", 15.9, 16.7, 34.0, 62.0),
	]

	# ---- glass partitions between rooms. axis "v": x = at, from y..to. axis "h": y = at, from x..to.
	var partitions: Array = [
		{"axis": "v", "at": 8.0, "from": 1.0, "to": 11.0},
		{"axis": "h", "at": 11.0, "from": 1.0, "to": 3.0},
		{"axis": "h", "at": 11.0, "from": 5.0, "to": 8.0},
		{"axis": "h", "at": 11.0, "from": 8.0, "to": 11.0},
		{"axis": "h", "at": 11.0, "from": 16.0, "to": 19.0},
		{"axis": "v", "at": 19.0, "from": 1.0, "to": 4.0},
		{"axis": "v", "at": 19.0, "from": 6.0, "to": 11.0},
		{"axis": "v", "at": 19.0, "from": 11.0, "to": 13.0},
		{"axis": "v", "at": 19.0, "from": 15.0, "to": 17.0},
		{"axis": "v", "at": 23.0, "from": 1.0, "to": 3.0},
		{"axis": "v", "at": 23.0, "from": 5.0, "to": 10.0},
	]

	var steel_decor: Array = [
		{"kind": "steel", "axis": "x", "plane": 19.15, "a": 4.0, "b": 6.0, "z0": 0.0, "z1": 82.0},
	]
	var gold := Color(0.85, 0.7, 0.3)

	var props: Array = []
	# --- Security Desk
	props.append(_b(2.0, 1.0, 6.8, 2.3, 24.0, Color(0.3, 0.2, 0.14)))
	props.append(_monitor(2.5, 1.2, 3.5, 1.75, 24.0, Color(0.45, 0.9, 1.0)))
	props.append(_monitor(3.7, 1.2, 4.7, 1.75, 24.0, Color(0.45, 0.9, 1.0)))
	props.append(_monitor(4.9, 1.2, 5.9, 1.75, 24.0, Color(0.6, 1.0, 0.65)))
	props.append(_b(4.25, 2.55, 4.85, 3.1, 14.0, Color(0.15, 0.16, 0.2), 0.0, false))
	props.append(_b(1.2, 5.0, 2.3, 6.4, 20.0, Color(0.4, 0.28, 0.18)))
	props.append(_b(1.45, 5.3, 2.0, 5.85, 2.0, Color(0.85, 0.82, 0.7), 20.0, false))
	props.append(_b(1.1, 8.0, 2.0, 9.0, 44.0, Color(0.34, 0.4, 0.46)))
	props.append(_b(1.1, 9.0, 2.0, 10.0, 44.0, Color(0.34, 0.4, 0.46)))
	props.append(_b(7.0, 1.2, 7.7, 1.9, 36.0, Color(0.5, 0.6, 0.7)))
	props.append(_plant(6.9, 9.3))
	# --- Main Gallery: display case (pedestal, velvet, open glass frame) and its rope barrier
	props.append(_b(12.4, 4.4, 13.6, 5.6, 24.0, Color(0.72, 0.72, 0.78)))
	props.append(_b(12.6, 4.6, 13.4, 5.4, 3.0, Color(0.6, 0.1, 0.18), 24.0, false))
	props.append({"kind": "glass_open", "r": [12.5, 4.5, 13.5, 5.5], "h": 30.0, "z": 27.0, "base": Color(0.7, 0.9, 1.0), "solid": false, "decor": []})
	var post := Color(0.8, 0.65, 0.25)
	props.append(_b(11.4, 3.4, 11.62, 3.62, 24.0, post))
	props.append(_b(14.38, 3.4, 14.6, 3.62, 24.0, post))
	props.append(_b(11.4, 6.38, 11.62, 6.6, 24.0, post))
	props.append(_b(14.38, 6.38, 14.6, 6.6, 24.0, post))
	props.append({"kind": "rope", "a": [11.51, 3.51], "b": [14.49, 3.51], "z": 20.0})
	props.append({"kind": "rope", "a": [11.51, 3.51], "b": [11.51, 6.49], "z": 20.0})
	props.append({"kind": "rope", "a": [14.49, 3.51], "b": [14.49, 6.49], "z": 20.0})
	props.append({"kind": "rope", "a": [11.51, 6.49], "b": [14.49, 6.49], "z": 20.0})
	props.append(_b(9.2, 2.3, 10.0, 3.1, 30.0, Color(0.7, 0.7, 0.76)))
	props.append(_b(9.4, 2.5, 9.8, 2.9, 14.0, Color(0.35, 0.55, 0.75), 30.0, false))
	props.append(_b(16.4, 8.4, 17.2, 9.2, 30.0, Color(0.7, 0.7, 0.76)))
	props.append(_b(16.6, 8.6, 17.0, 9.0, 26.0, Color(0.55, 0.4, 0.2), 30.0, false))
	props.append(_b(9.2, 8.4, 10.0, 9.2, 30.0, Color(0.7, 0.7, 0.76)))
	props.append(_b(9.4, 8.6, 9.8, 9.0, 18.0, Color(0.7, 0.65, 0.5), 30.0, false))
	props.append(_b(13.0, 9.0, 15.4, 9.7, 16.0, Color(0.2, 0.28, 0.45)))
	props.append(_b(18.85, 4.0, 19.15, 6.0, 82.0, Color(0.34, 0.37, 0.42), 0.0, true, steel_decor))
	# --- Entrance Area
	props.append(_b(3.0, 12.0, 6.4, 13.2, 26.0, Color(0.36, 0.24, 0.15)))
	props.append(_b(4.2, 12.4, 4.9, 12.9, 2.0, Color(0.9, 0.88, 0.75), 26.0, false))
	props.append(_b(8.5, 15.2, 11.5, 16.4, 22.0, Color(0.5, 0.16, 0.2)))
	props.append(_b(9.4, 13.4, 10.6, 14.2, 12.0, Color(0.38, 0.26, 0.17)))
	props.append(_b(12.2, 15.4, 13.2, 16.4, 22.0, Color(0.5, 0.16, 0.2)))
	props.append(_plant(1.2, 11.4))
	props.append(_plant(17.6, 11.4))
	props.append(_plant(17.6, 15.9))
	# --- Staff Corridor
	props.append(_b(19.2, 8.2, 20.2, 9.6, 20.0, Color(0.4, 0.45, 0.5)))
	props.append(_b(22.2, 9.2, 22.8, 9.8, 14.0, Color(0.2, 0.35, 0.6)))
	props.append(_b(22.4, 5.8, 22.8, 6.2, 26.0, Color(0.7, 0.15, 0.12)))
	props.append(_b(19.3, 11.2, 20.1, 12.0, 28.0, Color(0.55, 0.4, 0.22)))
	# --- Storage Room
	props.append(_b(24.2, 7.2, 25.4, 8.4, 34.0, Color(0.55, 0.4, 0.22)))
	props.append(_b(25.4, 7.2, 26.4, 8.2, 22.0, Color(0.5, 0.36, 0.2)))
	props.append(_b(24.2, 8.4, 25.2, 9.4, 22.0, Color(0.5, 0.36, 0.2)))
	props.append(_b(26.6, 8.6, 27.6, 9.6, 30.0, Color(0.55, 0.4, 0.22)))
	props.append(_b(27.0, 2.6, 27.8, 6.6, 26.0, Color(0.3, 0.34, 0.4)))
	props.append(_b(23.9, 5.6, 24.9, 6.6, 30.0, Color(0.58, 0.42, 0.24)))
	props.append(_b(26.2, 5.8, 26.85, 6.45, 24.0, Color(0.25, 0.3, 0.38)))

	var rug_edge := Color(0.7, 0.55, 0.25, 0.9)
	var decals: Array = [
		{"kind": "rect", "r": [10.5, 3.2, 16.5, 7.8], "color": Color(0.38, 0.1, 0.16), "border": rug_edge},
		{"kind": "rect", "r": [2.4, 4.0, 6.6, 8.2], "color": Color(0.16, 0.22, 0.34), "border": Color(0.4, 0.55, 0.7, 0.6)},
		{"kind": "rect", "r": [1.0, 13.0, 2.7, 15.0], "color": Color(0.12, 0.12, 0.14), "border": Color(0.3, 0.3, 0.33, 0.8)},
		{"kind": "rect", "r": [8.0, 12.6, 12.4, 15.0], "color": Color(0.22, 0.16, 0.3), "border": Color(0.6, 0.5, 0.7, 0.6)},
		{"kind": "prints", "shoe": "dress", "color": Color(0.16, 0.09, 0.05, 0.85),
			"pts": [Vector2(11.15, 1.9), Vector2(11.35, 2.55), Vector2(11.6, 3.2), Vector2(11.9, 3.8), Vector2(12.25, 4.3)]},
		{"kind": "prints", "shoe": "boot", "color": Color(0.12, 0.08, 0.05, 0.9),
			"pts": [Vector2(26.5, 1.5), Vector2(26.1, 2.2), Vector2(25.5, 2.9), Vector2(24.9, 3.5), Vector2(24.2, 3.95), Vector2(23.4, 4.1),
				Vector2(22.5, 4.4), Vector2(21.7, 4.7), Vector2(20.9, 4.9), Vector2(20.2, 5.0)]},
	]

	var lights: Array = [
		{"pos": Vector2(13.0, 5.0), "r": 3.4, "color": Color(1.0, 0.86, 0.55), "a": 0.40},
		{"pos": Vector2(15.0, 8.5), "r": 5.5, "color": Color(0.6, 0.7, 1.0), "a": 0.07},
		{"pos": Vector2(11.2, 3.2), "r": 2.4, "color": Color(0.6, 0.75, 1.0), "a": 0.12},
		{"pos": Vector2(4.3, 3.0), "r": 3.4, "color": Color(0.5, 0.9, 1.0), "a": 0.26},
		{"pos": Vector2(4.5, 7.5), "r": 3.6, "color": Color(1.0, 0.9, 0.7), "a": 0.10},
		{"pos": Vector2(21.0, 3.0), "r": 3.0, "color": Color(1.0, 0.85, 0.5), "a": 0.22},
		{"pos": Vector2(21.0, 9.0), "r": 3.0, "color": Color(1.0, 0.85, 0.5), "a": 0.18},
		{"pos": Vector2(21.0, 14.5), "r": 3.0, "color": Color(1.0, 0.85, 0.5), "a": 0.20},
		{"pos": Vector2(10.0, 13.8), "r": 5.0, "color": Color(1.0, 0.8, 0.5), "a": 0.20},
		{"pos": Vector2(4.5, 13.2), "r": 2.8, "color": Color(1.0, 0.85, 0.55), "a": 0.22},
		{"pos": Vector2(15.5, 13.5), "r": 3.0, "color": Color(1.0, 0.85, 0.6), "a": 0.10},
		{"pos": Vector2(25.5, 4.6), "r": 3.6, "color": Color(1.0, 0.9, 0.55), "a": 0.22},
		{"pos": Vector2(26.5, 1.8), "r": 1.8, "color": Color(1.0, 0.8, 0.3), "a": 0.16},
	]

	# Interact points: id matches clues.json (clues) or suspects.json (suspects).
	var interactables: Array = [
		{"id": "empty_case", "kind": "clue", "pos": Vector2(13.0, 5.0), "radius": 2.2, "label": "Inspect the display case", "lift": 70.0},
		{"id": "window_latch", "kind": "clue", "pos": Vector2(11.1, 1.8), "radius": 1.6, "label": "Inspect the window", "lift": 40.0},
		{"id": "footprints_gallery", "kind": "clue", "pos": Vector2(11.9, 3.4), "radius": 1.3, "label": "Examine the muddy prints", "lift": 14.0},
		{"id": "sc2_door", "kind": "clue", "pos": Vector2(18.4, 5.0), "radius": 1.6, "label": "Examine service door SC-2", "lift": 60.0},
		{"id": "camera_log", "kind": "clue", "pos": Vector2(3.6, 3.1), "radius": 1.5, "label": "Check the camera recorder", "lift": 48.0},
		{"id": "access_log", "kind": "clue", "pos": Vector2(5.4, 3.1), "radius": 1.4, "label": "Read the door access log", "lift": 48.0},
		{"id": "security_notes", "kind": "clue", "pos": Vector2(3.0, 5.7), "radius": 1.4, "label": "Read the patrol notebook", "lift": 34.0},
		{"id": "perimeter_log", "kind": "clue", "pos": Vector2(1.9, 16.1), "radius": 1.5, "label": "Read the entrance log", "lift": 60.0},
		{"id": "visitor_log", "kind": "clue", "pos": Vector2(4.6, 13.9), "radius": 1.5, "label": "Read the visitor book", "lift": 44.0},
		{"id": "footprints_storage", "kind": "clue", "pos": Vector2(25.7, 3.1), "radius": 1.6, "label": "Examine the boot prints", "lift": 14.0},
		{"id": "torn_fabric", "kind": "clue", "pos": Vector2(24.4, 5.2), "radius": 1.3, "label": "Examine the torn fabric", "lift": 46.0},
		{"id": "generator_report", "kind": "clue", "pos": Vector2(22.5, 1.9), "radius": 1.6, "label": "Read the generator printout", "lift": 56.0},
	]

	var npcs: Array = [
		{"id": "alex", "pos": Vector2(4.6, 6.8), "face": Vector2(1, 1),
			"outfit": {"coat": Color(0.18, 0.28, 0.5), "pants": Color(0.12, 0.16, 0.28), "skin": Color(0.85, 0.66, 0.52), "hair": Color(0.15, 0.1, 0.08), "accent": Color(0.9, 0.8, 0.3), "hat": "cap"}},
		{"id": "blair", "pos": Vector2(15.9, 6.0), "face": Vector2(-1, 1),
			"outfit": {"coat": Color(0.45, 0.12, 0.25), "pants": Color(0.2, 0.12, 0.16), "skin": Color(0.9, 0.74, 0.62), "hair": Color(0.72, 0.72, 0.76), "accent": Color(0.9, 0.9, 0.95), "hat": "none", "glasses": true}},
		{"id": "casey", "pos": Vector2(21.4, 3.3), "face": Vector2(1, 1),
			"outfit": {"coat": Color(0.9, 0.52, 0.12), "pants": Color(0.35, 0.36, 0.4), "skin": Color(0.62, 0.45, 0.34), "hair": Color(0.1, 0.08, 0.06), "accent": Color(0.95, 0.95, 0.4), "hat": "beanie"}},
		{"id": "drew", "pos": Vector2(9.6, 12.7), "face": Vector2(-1, 1),
			"outfit": {"coat": Color(0.3, 0.32, 0.38), "pants": Color(0.2, 0.2, 0.25), "skin": Color(0.88, 0.7, 0.58), "hair": Color(0.3, 0.3, 0.32), "accent": Color(0.9, 0.75, 0.2), "hat": "homburg", "long_coat": true}},
	]

	return {
		"width": 28, "height": 17,
		"rooms": rooms, "floors": floors,
		"wall_cells": wall_cells, "wall_decor": wall_decor,
		"wall_y_color": Color(0.30, 0.33, 0.46), "wall_x_color": Color(0.40, 0.42, 0.57),
		"wall_height": 96.0, "glass_height": 74.0,
		"partitions": partitions, "props": props, "decals": decals, "lights": lights,
		"interactables": interactables, "npcs": npcs,
		"spawn": Vector2(13.5, 13.2),
		"gold": gold,
	}
