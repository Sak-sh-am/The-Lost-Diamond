class_name LevelBase
extends Node2D
## Shared controller for every investigation level. A concrete level (Level1) only supplies
## its layout data; everything else (world, actors, interaction, journal, evidence board,
## dialogue, theory submission, saving) lives here so Levels 2 and 3 can reuse it.

signal request_title
signal request_restart

const CAMERA_ZOOM := 1.15
const PLAYER_OUTFIT := {
	"coat": Color(0.62, 0.5, 0.34), "pants": Color(0.2, 0.2, 0.26), "skin": Color(0.85, 0.7, 0.55),
	"hair": Color(0.2, 0.12, 0.08), "accent": Color(0.8, 0.2, 0.2), "hat": "fedora",
}

var layout: Dictionary = {}
var world: IsoWorld
var player: Player
var camera: Camera2D
var npcs: Dictionary = {}
var markers: Dictionary = {}
var targets: Array = []

var hud: Hud
var dialogue: DialogueBox
var inspect: InspectPanel
var journal: Journal
var board: EvidenceBoard
var theory_panel: TheoryPanel
var pause: PauseMenu
var briefing: Briefing
var complete: LevelComplete

var _ui_root: Control
var _current_target: Dictionary = {}
var _last_room: String = ""
var _pending_toasts: Array = []
var _prev_new_topics: Dictionary = {}
var _toast_cooldown: float = 0.0


# ---- to override ------------------------------------------------------------------
func get_layout() -> Dictionary:
	return {}


func level_number() -> int:
	return 1


# ---- setup ------------------------------------------------------------------------
func _ready() -> void:
	layout = get_layout()
	world = IsoWorld.new()
	add_child(world)
	world.build(layout)
	_spawn_actors()
	_spawn_markers()
	camera = Camera2D.new()
	camera.zoom = Vector2(CAMERA_ZOOM, CAMERA_ZOOM)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	var b: Rect2 = world.screen_bounds()
	camera.limit_left = int(b.position.x)
	camera.limit_right = int(b.end.x)
	camera.limit_top = int(b.position.y)
	camera.limit_bottom = int(b.end.y)
	add_child(camera)
	camera.position = player.position + Vector2(0, -30)
	camera.make_current()
	camera.reset_smoothing()
	_build_ui()
	_connect_signals()
	_snapshot_topic_counts()
	_refresh_all()
	Sfx.start_ambience()
	if not GameState.progress.get("seen_briefing", false):
		briefing.open()
	else:
		hud.toast("Back on the case. Your progress was restored.", "info", 3.5)


func _spawn_actors() -> void:
	player = (load("res://scenes/characters/player.tscn") as PackedScene).instantiate() as Player
	player.world = world
	player.others = Callable(self, "_npc_positions")
	var start: Vector2 = GameState.last_player_pos if GameState.has_player_pos else layout["spawn"]
	player.setup(start, PLAYER_OUTFIT, Vector2(1, 1))
	player.z_index = world.depth_for(player.gpos)
	for n in layout["npcs"]:
		var npc: Npc = (load("res://scenes/characters/suspect.tscn") as PackedScene).instantiate() as Npc
		npc.suspect_id = n["id"]
		npc.actor_name = GameData.suspects[n["id"]]["name"]
		npc.player = player
		npc.setup(n["pos"], n["outfit"], n["face"])
		npc.z_index = world.depth_for(npc.gpos)
		world.add_child(npc)
		npcs[n["id"]] = npc
	world.add_child(player)


func _npc_positions() -> Array:
	var out: Array = []
	for id in npcs:
		out.append(npcs[id].gpos)
	return out


func _spawn_markers() -> void:
	for it in layout["interactables"]:
		var m: InteractMarker = (load("res://scenes/interactables/clue_spot.tscn") as PackedScene).instantiate() as InteractMarker
		m.kind = "clue"
		m.target_id = it["id"]
		m.lift = it["lift"]
		m.position = Iso.to_screen(it["pos"])
		world.marker_layer.add_child(m)
		markers[it["id"]] = m
		targets.append({"id": it["id"], "kind": "clue", "pos": it["pos"], "radius": it["radius"], "label": it["label"]})
	for id in npcs:
		var npc: Npc = npcs[id]
		var m2: InteractMarker = (load("res://scenes/interactables/clue_spot.tscn") as PackedScene).instantiate() as InteractMarker
		m2.kind = "suspect"
		m2.target_id = id
		m2.lift = 82.0
		m2.position = npc.position
		world.marker_layer.add_child(m2)
		markers[id] = m2
		targets.append({"id": id, "kind": "suspect", "pos": npc.gpos, "radius": 1.9, "label": "Talk to " + GameData.suspects[id]["name"]})


func _build_ui() -> void:
	var vignette_layer := CanvasLayer.new()
	vignette_layer.layer = 5
	add_child(vignette_layer)
	var vig := ColorRect.new()
	UITheme.full_rect(vig)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec2 u = UV - vec2(0.5);\n\tfloat d = dot(u, u);\n\tCOLOR = vec4(0.0, 0.0, 0.03, smoothstep(0.10, 0.52, d) * 0.60);\n}\n"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	vig.material = mat
	vignette_layer.add_child(vig)

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_ui_root = Control.new()
	UITheme.full_rect(_ui_root)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = UITheme.make_theme()
	layer.add_child(_ui_root)

	hud = _make_ui("hud") as Hud
	dialogue = _make_ui("dialogue_box") as DialogueBox
	inspect = _make_ui("inspect_panel") as InspectPanel
	journal = _make_ui("journal") as Journal
	board = _make_ui("evidence_board") as EvidenceBoard
	theory_panel = _make_ui("theory_panel") as TheoryPanel
	complete = _make_ui("level_complete") as LevelComplete
	briefing = _make_ui("briefing") as Briefing
	pause = _make_ui("pause_menu") as PauseMenu


func _make_ui(scene_name: String) -> Control:
	var c: Control = (load("res://scenes/ui/%s.tscn" % scene_name) as PackedScene).instantiate() as Control
	_ui_root.add_child(c)
	return c


func _connect_signals() -> void:
	GameState.evidence_added.connect(_on_evidence_added)
	GameState.delta_ready.connect(_on_delta)
	GameState.notice.connect(func(text: String, kind: String) -> void: hud.toast(text, kind))
	GameState.progress_changed.connect(_refresh_all)
	dialogue.finished.connect(_refresh_all)
	inspect.closed.connect(_refresh_all)
	board.theory_requested.connect(_open_theory)
	theory_panel.closed.connect(func() -> void: board.blocked = false)
	theory_panel.finish_requested.connect(_finish_level)
	pause.resume_requested.connect(pause.close)
	pause.restart_requested.connect(func() -> void: request_restart.emit())
	pause.title_requested.connect(func() -> void:
		GameState.save_game()
		request_title.emit())
	briefing.dismissed.connect(func() -> void:
		GameState.progress["seen_briefing"] = true
		GameState.save_game()
		hud.toast("Walk up to a glowing marker and press E. Speech bubbles are suspects.", "info", 6.0))
	complete.keep_investigating.connect(_refresh_all)
	complete.title_requested.connect(func() -> void: request_title.emit())


# ---- frame loop -------------------------------------------------------------------
func _process(delta: float) -> void:
	camera.position = player.position + Vector2(0, -30)
	world.update_fade(player.gpos, delta)
	var busy: bool = any_overlay_open()
	player.controls_enabled = not busy
	if busy:
		player.moving = false
	GameState.last_player_pos = player.gpos
	GameState.has_player_pos = true
	_update_target(busy)
	_update_room()
	_toast_cooldown = maxf(0.0, _toast_cooldown - delta)
	if not busy and _toast_cooldown <= 0.0 and not _pending_toasts.is_empty():
		var t: Dictionary = _pending_toasts.pop_front()
		hud.toast(t["text"], t["kind"], t.get("seconds", 5.0))
		_toast_cooldown = 1.1


func any_overlay_open() -> bool:
	for o in [dialogue, inspect, journal, board, theory_panel, pause, briefing, complete]:
		if o != null and o.is_open:
			return true
	return false


func _update_target(busy: bool) -> void:
	var best: Dictionary = {}
	var best_d: float = 9999.0
	if not busy:
		for t in targets:
			var tpos: Vector2 = t["pos"]
			if t["kind"] == "suspect":
				tpos = npcs[t["id"]].gpos
			var d: float = player.gpos.distance_to(tpos)
			if d <= t["radius"] and d < best_d:
				best = t
				best_d = d
	_current_target = best
	for id in markers:
		markers[id].highlighted = (not best.is_empty() and best["id"] == id)
	if best.is_empty():
		hud.hide_prompt()
		return
	var label: String = best["label"]
	if best["kind"] == "clue" and GameState.has(best["id"]):
		label = "Review: " + GameData.clues[best["id"]]["name"]
	var m: InteractMarker = markers[best["id"]]
	var sp: Vector2 = m.get_global_transform_with_canvas() * Vector2(0, -m.lift - 34.0)
	hud.show_prompt(label, sp)


func _update_room() -> void:
	var room: String = world.room_at(player.gpos)
	if room != "" and room != _last_room:
		_last_room = room
		hud.show_room(world.room_name(room))


# ---- input ------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if any_overlay_open():
		return
	if event.is_action_pressed("interact") and not event.is_echo():
		interact()
	elif event.is_action_pressed("journal") and not event.is_echo():
		journal.open()
	elif event.is_action_pressed("board") and not event.is_echo():
		open_board()
	elif event.is_action_pressed("pause") and not event.is_echo():
		pause.open()


func interact() -> void:
	if _current_target.is_empty():
		return
	var id: String = _current_target["id"]
	if _current_target["kind"] == "clue":
		Sfx.play("click")
		inspect.open_clue(id)
	else:
		npcs[id].face_toward(player.gpos)
		dialogue.run(id)


func open_board() -> void:
	board.open()
	hud.set_board_alert(false)


func _open_theory() -> void:
	if not GameState.requirements()["met"]:
		hud.toast("You need to investigate a little more before committing to a theory.", "warn")
		return
	board.blocked = true
	theory_panel.open()


func _finish_level(theory: Dictionary) -> void:
	GameState.submit_theory(theory)
	GameState.complete_level(level_number())
	theory_panel.close()
	board.close()
	complete.open(theory)


# ---- evidence reactions -----------------------------------------------------------
func _on_evidence_added(id: String) -> void:
	_update_markers()
	if GameData.is_statement(id):
		var st: Dictionary = GameData.statements[id]
		_queue_toast("Statement recorded: [b]%s[/b] on %s [color=#%s](a claim, not a fact)[/color]" % [
			GameData.suspects[st["suspect"]]["name"], GameData.evidence_title(id).get_slice(": ", 1), UITheme.hex(UITheme.DIM)], "info", 3.5)
	_check_new_topics()


func _on_delta(_id: String, delta: Dictionary) -> void:
	if delta.is_empty() or not delta.get("changed", false):
		return
	var lines: Array = []
	for e in delta.get("new_eliminations", []):
		lines.append("Ruled out: %s, %s" % [GameData.var_short(e["variable"]), e["label"]])
	for x in delta.get("new_contradictions", []):
		lines.append("[color=#%s]Contradiction found[/color]: a statement doesn't fit the evidence" % UITheme.hex(UITheme.WARN))
	for c in delta.get("new_conflicts", []):
		lines.append("[color=#%s]Conflicting evidence[/color]: an unverified clue clashes with a confirmed fact" % UITheme.hex(UITheme.PURPLE))
	for c in delta.get("new_corroborations", []):
		lines.append("[color=#%s]A statement was verified[/color]" % UITheme.hex(UITheme.GOOD))
	var soft: int = delta.get("new_leans", []).size() + delta.get("new_doubts", []).size()
	if soft > 0 and lines.is_empty():
		lines.append("Unverified evidence now leans or casts doubt (it can't rule anyone out)")
	if lines.is_empty():
		return
	while lines.size() > 4:
		lines.pop_back()
	_queue_toast("[b]Evidence Board updated[/b]\n" + "\n".join(PackedStringArray(lines)) + "\n[color=#%s]Press B to see why.[/color]" % UITheme.hex(UITheme.DIM), "deduce", 6.5)
	hud.set_board_alert(true)
	Sfx.play("deduce", -8.0)


func _queue_toast(text: String, kind: String, seconds: float = 5.0) -> void:
	_pending_toasts.append({"text": text, "kind": kind, "seconds": seconds})


func _snapshot_topic_counts() -> void:
	for id in GameData.suspect_order:
		_prev_new_topics[id] = GameState.new_topics_count(id)


func _check_new_topics() -> void:
	for id in GameData.suspect_order:
		var now: int = GameState.new_topics_count(id)
		if now > int(_prev_new_topics.get(id, 0)) and GameState.suspect_met(id):
			_queue_toast("You have something new to put to [b]%s[/b]." % GameData.suspects[id]["name"], "good", 4.0)
		_prev_new_topics[id] = now


# ---- markers / objective ----------------------------------------------------------
func _update_markers() -> void:
	for id in markers:
		var m: InteractMarker = markers[id]
		if m.kind == "clue":
			m.done = GameState.has(id)
		else:
			m.done = GameState.suspect_met(id)
			m.has_new = GameState.suspect_met(id) and GameState.new_topics_count(id) > 0


func _refresh_all() -> void:
	_update_markers()
	hud.set_progress(GameState.clue_count(), GameData.clue_order.size(), GameState.statement_count(), GameState.suspects_met_count(), GameData.suspect_order.size())
	hud.set_objective(_objective_text())


func _objective_text() -> String:
	var rq: Dictionary = GameState.requirements()
	if GameState.progress.get("level%d_complete" % level_number(), false):
		return "Level complete. Keep investigating, or return to the title screen from the pause menu."
	if rq["met"]:
		return "You have enough to commit. Open the Evidence Board (B) and submit your preliminary theory, or keep investigating."
	var parts: Array = []
	parts.append("Clues %d/%d" % [mini(rq["clues_have"], rq["clues_need"]), rq["clues_need"]])
	parts.append("suspects questioned %d/%d" % [mini(rq["suspects_have"], rq["suspects_need"]), rq["suspects_need"]])
	var hint: String = ""
	if rq["clues_have"] == 0:
		hint = " Look for the glowing markers."
	elif rq["suspects_have"] == 0:
		hint = " Talk to the suspects (speech bubbles)."
	return "Investigate the museum: " + ", ".join(PackedStringArray(parts)) + "." + hint


func _exit_tree() -> void:
	Sfx.stop_ambience()
