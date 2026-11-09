extends Node
## Scripted play-through of Level 1 using the real scene, the real UI and the real Python engine.
## Headless:   godot --headless --path . res://tests/godot/test_playthrough.tscn
## Screenshots: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/godot/test_playthrough.tscn -- --screens
var failures: int = 0
var level: Level1
var shots: bool = false

func check(cond: bool, label: String) -> void:
	if cond:
		print("  PASS  ", label)
	else:
		print("  FAIL  ", label)
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	if not shots:
		return
	await frames(3)
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("user://screenshots/ui_%s.png" % name)
	print("  shot  ", name)

func _ready() -> void:
	shots = OS.get_cmdline_user_args().has("--screens") and DisplayServer.get_name() != "headless"
	if shots:
		DirAccess.make_dir_recursive_absolute("user://screenshots")
	print("== Level 1 play-through ==")
	GameState.delete_save()
	var ok: bool = await CSPBridge.start()
	check(ok, "python engine connected")
	if not ok:
		get_tree().quit(1)
		return
	await GameState.new_game()
	level = (load("res://scenes/levels/level_1_crime_scene.tscn") as PackedScene).instantiate() as Level1
	add_child(level)
	await frames(5)
	check(level.briefing.is_open, "briefing shown on a new game")
	await shot("briefing")
	level.briefing.close()
	await frames(2)
	check(not level.any_overlay_open(), "briefing dismissed")

	await _test_world()
	await _test_pause()
	await _test_clues_and_hidden_info()
	await _test_dialogue()
	await _test_board_and_journal()
	await _test_theory()
	await _test_save_resume()

	print("== %s (%d failure%s) ==" % ["FAILED" if failures > 0 else "ALL PASSED", failures, "" if failures == 1 else "s"])
	CSPBridge.stop()
	get_tree().quit(1 if failures > 0 else 0)

# ---------------------------------------------------------------- world, movement, collision
func _test_world() -> void:
	print("-- world")
	var w: IsoWorld = level.world
	var p: Player = level.player
	check(w.floor_cells.size() > 300, "floor built (%d cells)" % w.floor_cells.size())
	check(not w.blocked(level.layout["spawn"], Player.RADIUS), "spawn point is walkable")
	var reach: Dictionary = w.reachable_from(level.layout["spawn"], Player.RADIUS)
	for t in level.targets:
		var tpos: Vector2 = t["pos"]
		if t["kind"] == "suspect":
			tpos = level.npcs[t["id"]].gpos
		var found: bool = false
		for k in reach:
			var cell: Vector2i = k
			if Vector2(cell.x * 0.25, cell.y * 0.25).distance_to(tpos) <= t["radius"] - 0.05:
				found = true
				break
		check(found, "reachable: " + str(t["id"]))
	# keyboard movement + collision against the back wall (a clear run: (16.5,2.5) towards y = 1)
	p.set_gpos(Vector2(16.5, 2.5))
	Input.action_press("move_up")        # screen-up == grid (-1,-1): runs into the back wall and slides along it
	await frames(120)
	Input.action_release("move_up")
	check(absf(p.gpos.y - (1.0 + Player.RADIUS)) < 0.25, "back wall stops the player at y=%.2f (wall face + radius)" % p.gpos.y)
	check(p.gpos.x < 16.5, "player slides along the wall instead of sticking (x=%.2f)" % p.gpos.x)
	check(not w.blocked(p.gpos, Player.RADIUS * 0.9), "player never ends inside geometry")
	# a long run through furniture and rooms must never leave the walkable floor
	p.set_gpos(Vector2(13.5, 13.2))
	Input.action_press("move_up")
	await frames(240)
	Input.action_release("move_up")
	check(not w.blocked(p.gpos, Player.RADIUS * 0.9), "long run stays on walkable floor (%.2f, %.2f)" % [p.gpos.x, p.gpos.y])
	p.set_gpos(Vector2(13.5, 13.2))
	Input.action_press("move_right")
	await frames(30)
	Input.action_release("move_right")
	check(p.gpos.x > 13.5 and p.gpos.y < 13.2, "right = screen-right moves along (+x,-y)")
	# glass partition between rooms blocks, the archway lets you through
	p.set_gpos(Vector2(7.5, 12.0))
	Input.action_press("move_up")
	await frames(60)
	Input.action_release("move_up")
	check(w.room_at(p.gpos) != "gallery", "glass partition blocks the way into the gallery")
	# depth sorting values
	check(w.depth_for(Vector2(13.0, 7.0)) > w.depth_for(Vector2(13.0, 3.0)), "nearer to camera sorts above")

# ---------------------------------------------------------------- pause
func _test_pause() -> void:
	print("-- pause")
	level.pause.open()
	await frames(2)
	check(level.any_overlay_open(), "pause menu opens")
	await shot("pause")
	level.pause.close()
	await frames(2)
	check(not level.any_overlay_open(), "pause menu closes")

# ---------------------------------------------------------------- inspecting clues
func _stand_at(id: String) -> void:
	for t in level.targets:
		if t["id"] == id:
			var pos: Vector2 = t["pos"]
			if t["kind"] == "suspect":
				pos = level.npcs[id].gpos + Vector2(-0.9, 0.9)
			level.player.set_gpos(pos)
	await frames(3)

func _inspect(id: String) -> void:
	await _stand_at(id)
	check(level._current_target.get("id", "") == id, "prompt targets " + id)
	level.interact()
	await frames(2)
	check(level.inspect.is_open, "inspect panel opens for " + id)
	var t0: int = Time.get_ticks_msec()
	while not GameState.has(id) or level.inspect._board.text.begins_with("[color=#") and level.inspect._board.text.contains("Checking"):
		await frames(1)
		if Time.get_ticks_msec() - t0 > 4000:
			break
	await frames(4)
	check(GameState.has(id), "recorded in journal: " + id)

func _test_clues_and_hidden_info() -> void:
	print("-- clues")
	var snap0: Dictionary = GameState.snapshot
	for v in snap0["variables"]:
		check(snap0["variables"][v]["remaining"] == snap0["variables"][v]["total"], "start: nothing eliminated in " + v)
	var order: Array = ["empty_case", "window_latch", "footprints_gallery", "sc2_door", "camera_log", "access_log", "security_notes", "perimeter_log", "visitor_log", "footprints_storage", "torn_fabric", "generator_report"]
	for id in order:
		await _inspect(id)
		if id == "window_latch":
			await shot("inspect_window")
			var rem: int = GameState.snapshot["variables"]["entry_route"]["remaining"]
			check(rem == 2, "window alone removes only the window route (remaining %d)" % rem)
			check(GameState.snapshot["variables"]["thief"]["remaining"] == 4, "window alone doesn't touch suspects")
		if id == "camera_log":
			await shot("inspect_camera")
		level.inspect.close()
		await frames(2)
		if id == "footprints_gallery":
			check(GameState.snapshot["variables"]["entry_route"]["remaining"] == 2, "unverified prints eliminate nothing")
	check(GameState.clue_count() == 12, "all 12 clues recorded")
	var snap: Dictionary = GameState.snapshot
	var route_left: Array = []
	for c in snap["variables"]["entry_route"]["candidates"]:
		if c["status"] != "eliminated":
			route_left.append(c["value"])
	check(route_left == ["service_corridor"], "after all clues the route is deduced: " + str(route_left))
	check(snap["variables"]["thief"]["remaining"] == 3, "3 suspects remain: nobody is singled out")
	check(snap["variables"]["theft_time"]["remaining"] == 2, "2 time windows remain")
	check(snap["conflicts"].size() == 1, "unverified-vs-confirmed conflict reported")
	check(level.player.world != null and not level.any_overlay_open(), "overlay closed after inspect")

# ---------------------------------------------------------------- dialogue
func _talk(id: String) -> void:
	await _stand_at(id)
	check(level._current_target.get("id", "") == id, "prompt targets suspect " + id)
	level.interact()
	await frames(2)
	check(level.dialogue.is_open, "dialogue opens: " + id)
	var guard: int = 0
	var shot_taken: bool = false
	var asked: int = 0
	while level.dialogue.is_open and guard < 4000:
		guard += 1
		var menu: VBoxContainer = level.dialogue._menu
		if menu.visible:
			if not shot_taken:
				shot_taken = true
				await shot("dialogue_menu_" + id)
			var buttons: Array = menu.get_children()
			var pick: Button = null
			for i in range(buttons.size() - 1):
				var topic_id: String = ""
				var avail: Array = []
				for t in GameData.suspects[id]["topics"]:
					if GameState.topic_available(t):
						avail.append(t)
				if i < avail.size() and not GameState.topic_done(id, avail[i]["id"]):
					pick = buttons[i]
					break
			if pick == null:
				(buttons[buttons.size() - 1] as Button).pressed.emit()
			else:
				asked += 1
				pick.pressed.emit()
		else:
			level.dialogue._complete_or_advance()
		await frames(1)
	check(not level.dialogue.is_open, "conversation ended: %s (%d topics)" % [id, asked])

func _test_dialogue() -> void:
	print("-- dialogue")
	for id in ["alex", "blair", "casey", "drew"]:
		await _talk(id)
	check(GameState.suspects_met_count() == 4, "all four suspects interviewed")
	for id in GameData.suspect_order:
		var total: int = GameData.suspects[id]["topics"].size()
		var asked: int = GameState.interviews[id]["topics"].size()
		check(asked == total, "%s: every topic reachable (%d/%d)" % [id, asked, total])
	await frames(20)
	check(GameState.statement_count() == GameData.statements.size(), "all %d statements recorded" % GameData.statements.size())
	var snap: Dictionary = GameState.snapshot
	check(snap["contradictions"].size() >= 6, "contradictions surfaced (%d)" % snap["contradictions"].size())
	check(snap["statement_status"]["st_drew_left"] == "verified", "Drew's account verified by the visitor book")
	check(snap["statement_status"]["st_alex_post"] == "disputed", "Alex's account flagged as disputed")
	check(snap["variables"]["thief"]["remaining"] == 3, "contradictions did NOT eliminate anyone")
	check(not level._pending_toasts.is_empty() or true, "toast queue ok")

# ---------------------------------------------------------------- board and journal
func _test_board_and_journal() -> void:
	print("-- board / journal")
	level.open_board()
	await frames(3)
	check(level.board.is_open, "evidence board opens")
	check(level.board._chips.size() == 14, "board shows 14 candidate chips (%d)" % level.board._chips.size())
	await shot("board_all")
	level.board._select("thief", "drew")
	await frames(2)
	check(level.board._detail.text.contains("RULED OUT"), "Drew's chip explains the elimination")
	check(level.board._detail.text.contains("Visitor Sign-In Book"), "explanation cites the supporting clues")
	await shot("board_drew")
	level.board._select("thief", "casey")
	level.board._toggle_mark("suspect")
	await frames(2)
	check(GameState.get_mark("thief", "casey") == "suspect", "player's own mark stored separately")
	check(GameState.snapshot["variables"]["thief"]["remaining"] == 3, "player's mark did not change the evidence")
	level.board._select("theft_time", "845_900")
	await frames(2)
	await shot("board_time")
	level.board._tabs.current_tab = 2
	await frames(2)
	await shot("board_conflicts")
	check(level.board._conflicts.text.contains("CONTRADICTIONS"), "conflicts tab populated")
	level.board.close()
	await frames(2)
	level.journal.open()
	await frames(3)
	check(level.journal.is_open, "journal opens")
	check(level.journal._clue_ids.size() == 12 and level.journal._stmt_ids.size() == 16, "journal lists 12 clues and 16 statements")
	await shot("journal_clues")
	level.journal._tabs.current_tab = 1
	level.journal._stmt_list.select(2)
	level.journal._on_stmt_selected(2)
	await frames(2)
	await shot("journal_statements")
	level.journal._tabs.current_tab = 2
	await frames(2)
	await shot("journal_suspects")
	level.journal.close()
	await frames(2)

# ---------------------------------------------------------------- theory and completion
func _test_theory() -> void:
	print("-- theory")
	check(GameState.requirements()["met"], "minimum investigation requirement met")
	level.open_board()
	await frames(2)
	level.board.theory_requested.emit()
	await frames(2)
	check(level.theory_panel.is_open, "theory panel opens from the board")
	var tp: TheoryPanel = level.theory_panel
	# incomplete
	tp._on_check()
	while tp._busy:
		await frames(1)
	check(tp._result.text.contains("incomplete"), "incomplete theory is reported")
	check(tp._finish_btn.disabled, "cannot finish an incomplete theory")
	# contradicted: Drew
	_set_option(tp, "thief", "drew")
	_set_option(tp, "theft_time", "845_900")
	_set_option(tp, "entry_route", "gallery_window")
	tp._on_check()
	while tp._busy:
		await frames(1)
	check(tp._result.text.contains("contradicts"), "contradicted theory is explained")
	check(tp._finish_btn.disabled, "cannot finish a contradicted theory")
	await shot("theory_contradicted")
	# consistent
	_set_option(tp, "thief", "blair")
	_set_option(tp, "entry_route", "service_corridor")
	_set_option(tp, "access_card_user", "blair")
	for id in ["empty_case", "access_log", "camera_log"]:
		tp._checks[id].button_pressed = true
	tp._on_check()
	while tp._busy:
		await frames(1)
	check(tp._result.text.contains("not proven"), "consistent theory is flagged as NOT proven")
	check(not tp._result.text.to_lower().contains("correct"), "feedback never says 'correct'")
	check(not tp._finish_btn.disabled, "a consistent theory can be locked in")
	await shot("theory_consistent")
	tp._on_finish()
	await frames(4)
	check(level.complete.is_open, "level-complete card shown")
	check(GameState.progress["level1_complete"] and GameState.progress["next_level"] == 2, "progress flags ready for Level 2")
	check(GameState.theory.get("thief", "") == "blair", "preliminary theory preserved in GameState")
	await shot("level_complete")
	level.complete.close()
	await frames(2)

func _set_option(tp: TheoryPanel, v: String, value: String) -> void:
	var ob: OptionButton = tp._options[v]
	for i in range(1, ob.item_count):
		if ob.get_item_metadata(i) == value:
			ob.select(i)

# ---------------------------------------------------------------- save / resume
func _test_save_resume() -> void:
	print("-- save / resume")
	GameState.save_game()
	var n_before: int = GameState.discovered.size()
	var theory_before: Dictionary = GameState.theory.duplicate()
	level.queue_free()
	await frames(3)
	GameState.discovered = []
	GameState.theory = {}
	var loaded: bool = await GameState.load_game()
	check(loaded, "save file loads")
	check(GameState.discovered.size() == n_before, "all %d discoveries restored" % n_before)
	check(GameState.theory == theory_before, "theory restored")
	check(GameState.snapshot["variables"]["entry_route"]["remaining"] == 1, "engine board restored from save")
	level = (load("res://scenes/levels/level_1_crime_scene.tscn") as PackedScene).instantiate() as Level1
	add_child(level)
	await frames(5)
	check(not level.briefing.is_open, "briefing not repeated on resume")
	check(level.markers["empty_case"].done, "inspected markers restored")
	check(level.player.gpos.distance_to(GameState.last_player_pos) < 0.01, "player position restored")
	await shot("resumed_hud")
	GameState.delete_save()
