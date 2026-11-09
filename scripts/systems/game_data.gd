extends Node
## Autoload "GameData": loads the static data files (clues, suspects, CSP model labels)
## and registers the input actions in code so the project file stays simple.

const CLUES_PATH := "res://data/clues.json"
const SUSPECTS_PATH := "res://data/suspects.json"
const MODEL_PATH := "res://data/csp_model.json"

## Level scene registry. Levels 2 and 3 will be added here when they exist.
const LEVELS := {
	1: "res://scenes/levels/level_1_crime_scene.tscn",
	2: "res://scenes/levels/level_2_investigation.tscn",
	3: "res://scenes/levels/level_3_final_deduction.tscn",
}

var clue_classes: Dictionary = {}
var rooms: Dictionary = {}
var clues: Dictionary = {}
var clue_order: Array = []
var suspects: Dictionary = {}
var suspect_order: Array = []
var statements: Dictionary = {}
var model: Dictionary = {}
var variables: Dictionary = {}
var var_order: Array = []
var level_rules: Dictionary = {"min_clues": 7, "min_suspects": 3}
var load_ok: bool = false
var load_error: String = ""


func _init() -> void:
	_setup_input()
	_load_all()


# ------------------------------------------------------------------ loading
func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		load_error = "Missing data file: " + path
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		load_error = "Cannot open " + path
		return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed == null:
		load_error = "Invalid JSON in " + path
	return parsed


func _load_all() -> void:
	var c: Variant = _read_json(CLUES_PATH)
	var s: Variant = _read_json(SUSPECTS_PATH)
	var m: Variant = _read_json(MODEL_PATH)
	if not (c is Dictionary and s is Dictionary and m is Dictionary):
		load_ok = false
		return
	clue_classes = c["classes"]
	rooms = c["rooms"]
	for clue in c["clues"]:
		clues[clue["id"]] = clue
		clue_order.append(clue["id"])
	for sus in s["suspects"]:
		suspects[sus["id"]] = sus
		suspect_order.append(sus["id"])
	statements = s["statements"]
	model = m
	variables = m["variables"]
	var_order = variables.keys()
	level_rules = m.get("level_rules", level_rules)
	load_ok = true


# ------------------------------------------------------------------ lookups
func is_clue(id: String) -> bool:
	return clues.has(id)


func is_statement(id: String) -> bool:
	return statements.has(id)


func evidence_title(id: String) -> String:
	if clues.has(id):
		return clues[id]["name"]
	if model.get("evidence", {}).has(id):
		return model["evidence"][id]["title"]
	return id


func evidence_class(id: String) -> String:
	if clues.has(id):
		return clues[id]["class"]
	return "statement" if statements.has(id) else "unverified"


func class_label(cls: String) -> String:
	return clue_classes.get(cls, {}).get("label", cls)


func class_short(cls: String) -> String:
	return clue_classes.get(cls, {}).get("short", cls)


func class_color(cls: String) -> Color:
	return Color.html(clue_classes.get(cls, {}).get("color", "#ffffff"))


func class_hex(cls: String) -> String:
	return clue_classes.get(cls, {}).get("color", "#ffffff")


func var_question(v: String) -> String:
	return variables.get(v, {}).get("question", v)


func var_short(v: String) -> String:
	return variables.get(v, {}).get("short", v)


func value_label(v: String, value: String) -> String:
	for d in variables.get(v, {}).get("domain", []):
		if d["id"] == value:
			return d["label"]
	return value


func room_name(room_id: String) -> String:
	return rooms.get(room_id, room_id)


func level_path(level: int) -> String:
	return LEVELS.get(level, "")


# ------------------------------------------------------------------ input
func _key(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code as Key
	return ev


func _add_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		InputMap.action_add_event(action, _key(k))


func _setup_input() -> void:
	_add_action("move_up", [KEY_W, KEY_UP])
	_add_action("move_down", [KEY_S, KEY_DOWN])
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("interact", [KEY_E])
	_add_action("journal", [KEY_J])
	_add_action("board", [KEY_B, KEY_TAB])
	_add_action("pause", [KEY_ESCAPE, KEY_P])
	_add_action("advance", [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
