extends Node
## Autoload "GameState": everything about the investigation that must survive between
## levels and between sessions: discovered evidence, interview records, the player's own
## deductions, the preliminary theory and progression flags.
##
## Levels 2 and 3 will read this same object, so keep it level-agnostic.

signal evidence_added(id: String)
signal snapshot_changed()
signal marks_changed()
signal progress_changed()
signal notice(text: String, kind: String)
signal delta_ready(id: String, delta: Dictionary)   # what a new piece of evidence changed on the board

const SAVE_PATH := "user://lost_diamond_save.json"
const SAVE_VERSION := 1

var discovered: Array = []          # evidence ids in the order they were found
var interviews: Dictionary = {}     # suspect id -> {"met": bool, "topics": [topic ids]}
var marks: Dictionary = {}          # "variable:value" -> "suspect" | "ruled_out"  (player's OWN deductions)
var theory: Dictionary = {}         # last submitted preliminary theory
var progress: Dictionary = {}
var snapshot: Dictionary = {}       # latest board state from the Python engine
var last_player_pos: Vector2 = Vector2.ZERO
var has_player_pos: bool = false


func _init() -> void:
	_reset_fields()


func _reset_fields() -> void:
	discovered = []
	interviews = {}
	marks = {}
	theory = {}
	snapshot = {}
	has_player_pos = false
	progress = {
		"level": 1,
		"level1_theory_submitted": false,
		"level1_complete": false,
		"next_level": 2,
		"seen_briefing": false,
	}


# ------------------------------------------------------------------ evidence
func has(id: String) -> bool:
	return discovered.has(id)


func discover(id: String) -> Dictionary:
	## Records evidence and asks the Python engine what changed. Returns the delta
	## ({} if already known or the engine failed).
	if discovered.has(id):
		return {}
	discovered.append(id)
	evidence_added.emit(id)
	progress_changed.emit()
	var delta: Dictionary = {}
	var resp: Dictionary = await CSPBridge.call_engine("discover", {"evidence_id": id})
	if resp.get("ok", false):
		delta = resp["data"]["delta"]
		snapshot = resp["data"]["snapshot"]
		snapshot_changed.emit()
		delta_ready.emit(id, delta)
	else:
		notice.emit("CSP engine problem: " + str(resp.get("error", {}).get("message", "unknown")), "error")
	save_game()
	return delta


func clue_count() -> int:
	var n := 0
	for id in discovered:
		if GameData.is_clue(id):
			n += 1
	return n


func statement_count() -> int:
	var n := 0
	for id in discovered:
		if GameData.is_statement(id):
			n += 1
	return n


func statements_by(suspect_id: String) -> Array:
	var out: Array = []
	for id in discovered:
		if GameData.is_statement(id) and GameData.statements[id]["suspect"] == suspect_id:
			out.append(id)
	return out


# ------------------------------------------------------------------ interviews
func suspect_met(suspect_id: String) -> bool:
	return interviews.get(suspect_id, {}).get("met", false)


func mark_met(suspect_id: String) -> void:
	if not interviews.has(suspect_id):
		interviews[suspect_id] = {"met": true, "topics": []}
	interviews[suspect_id]["met"] = true
	progress_changed.emit()


func topic_done(suspect_id: String, topic_id: String) -> bool:
	return interviews.get(suspect_id, {}).get("topics", []).has(topic_id)


func record_topic(suspect_id: String, topic_id: String) -> void:
	mark_met(suspect_id)
	if not interviews[suspect_id]["topics"].has(topic_id):
		interviews[suspect_id]["topics"].append(topic_id)
	save_game()


func suspects_met_count() -> int:
	var n := 0
	for id in GameData.suspect_order:
		if suspect_met(id):
			n += 1
	return n


func topic_available(topic: Dictionary) -> bool:
	for req in topic.get("requires", []):
		if not discovered.has(req):
			return false
	return true


func new_topics_count(suspect_id: String) -> int:
	## Unlocked topics the player hasn't asked about yet.
	var n := 0
	for t in GameData.suspects[suspect_id]["topics"]:
		if topic_available(t) and not topic_done(suspect_id, t["id"]):
			n += 1
	return n


# ------------------------------------------------------------------ requirements
func requirements() -> Dictionary:
	var need_c: int = int(GameData.level_rules.get("min_clues", 7))
	var need_s: int = int(GameData.level_rules.get("min_suspects", 3))
	var have_c: int = clue_count()
	var have_s: int = suspects_met_count()
	return {
		"clues_have": have_c, "clues_need": need_c,
		"suspects_have": have_s, "suspects_need": need_s,
		"met": have_c >= need_c and have_s >= need_s,
	}


# ------------------------------------------------------------------ the player's own deductions
func get_mark(variable: String, value: String) -> String:
	return marks.get(variable + ":" + value, "")


func set_mark(variable: String, value: String, mark: String) -> void:
	var key := variable + ":" + value
	if mark == "" or marks.get(key, "") == mark:
		marks.erase(key)
	else:
		marks[key] = mark
	marks_changed.emit()
	save_game()


# ------------------------------------------------------------------ theory / progression
func submit_theory(t: Dictionary) -> void:
	theory = t.duplicate(true)
	progress["level1_theory_submitted"] = true
	progress_changed.emit()
	save_game()


func complete_level(level: int) -> void:
	progress["level%d_complete" % level] = true
	progress["next_level"] = level + 1
	progress_changed.emit()
	save_game()


# ------------------------------------------------------------------ restart / persistence
func new_game() -> void:
	_reset_fields()
	var resp: Dictionary = await CSPBridge.call_engine("reset")
	if resp.get("ok", false):
		snapshot = resp["data"]["snapshot"]
	snapshot_changed.emit()
	progress_changed.emit()
	marks_changed.emit()


func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"discovered": discovered,
		"interviews": interviews,
		"marks": marks,
		"theory": theory,
		"progress": progress,
		"player_pos": [last_player_pos.x, last_player_pos.y] if has_player_pos else [],
	}


func from_dict(d: Dictionary) -> void:
	_reset_fields()
	discovered = Array(d.get("discovered", []))
	interviews = d.get("interviews", {})
	marks = d.get("marks", {})
	theory = d.get("theory", {})
	var p: Dictionary = d.get("progress", {})
	for k in p:
		progress[k] = p[k]
	var pos: Array = d.get("player_pos", [])
	if pos.size() == 2:
		last_player_pos = Vector2(float(pos[0]), float(pos[1]))
		has_player_pos = true
	# drop anything the current data files don't know about
	var known: Array = []
	for id in discovered:
		if GameData.clues.has(id) or GameData.statements.has(id):
			known.append(id)
	discovered = known


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_dict(), "\t"))


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return false
	from_dict(parsed)
	var resp: Dictionary = await CSPBridge.call_engine("load_evidence", {"evidence_ids": discovered})
	if resp.get("ok", false):
		snapshot = resp["data"]["snapshot"]
	else:
		return false
	snapshot_changed.emit()
	progress_changed.emit()
	marks_changed.emit()
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
