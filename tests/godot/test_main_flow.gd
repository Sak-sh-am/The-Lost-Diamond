extends Node
## Exercises the real entry path: Main scene -> title -> new game -> level -> pause -> title ->
## continue -> restart. Run (headless or with screenshots, like test_playthrough).
var failures: int = 0
var main: Node
var shots: bool = false

func check(cond: bool, label: String) -> void:
	print("  PASS  " if cond else "  FAIL  ", label)
	if not cond:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func wait_for(cond: Callable, max_ms: int = 6000) -> bool:
	var t0: int = Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > max_ms:
			return false
	return true

func shot(name: String) -> void:
	if shots:
		await frames(3)
		get_viewport().get_texture().get_image().save_png("user://screenshots/main_%s.png" % name)

func settle() -> void:
	## Main ignores overlapping scene transitions on purpose; wait for the fade to finish.
	await wait_for(func() -> bool: return not main._busy)
	await frames(3)

func _title() -> TitleScreen:
	for c in main._screen_layer.get_children():
		if c is TitleScreen:
			return c
	return null

func _level() -> Level1:
	return main._current as Level1

func _ready() -> void:
	shots = OS.get_cmdline_user_args().has("--screens") and DisplayServer.get_name() != "headless"
	print("== main flow ==")
	GameState.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	check(await wait_for(func() -> bool: return CSPBridge.ready_flag), "engine connects from the title screen")
	await frames(40)
	var t: TitleScreen = _title()
	check(t != null, "title screen is shown first")
	check(not t._new_btn.disabled, "New investigation enabled once the engine is ready")
	check(not t._cont_btn.visible, "Continue hidden when there is no save")
	await shot("title")
	t._new_btn.pressed.emit()
	check(await wait_for(func() -> bool: return _level() != null and _level().is_inside_tree()), "new game starts Level 1")
	await frames(10)
	_level().briefing.close()
	await frames(2)
	await settle()
	# discover something so there is progress to keep
	await GameState.discover("camera_log")
	GameState.record_topic("alex", "alex_where")
	_level().request_title.emit()
	check(await wait_for(func() -> bool: return _title() != null and _level() == null), "pause -> title returns to the title screen")
	await settle()
	await frames(40)
	t = _title()
	check(t != null and t._cont_btn.visible and not t._cont_btn.disabled, "Continue appears after progress was saved")
	t._cont_btn.pressed.emit()
	check(await wait_for(func() -> bool: return _level() != null and _level().is_inside_tree()), "Continue resumes Level 1")
	await settle()
	check(GameState.has("camera_log"), "progress survived the round trip")
	check(not _level().briefing.is_open, "no briefing on resume")
	_level().request_restart.emit()
	await frames(5)
	check(await wait_for(func() -> bool: return _level() != null and _level().is_inside_tree() and _level().briefing != null and _level().briefing.is_open), "restart begins a fresh investigation")
	check(not GameState.has("camera_log") and GameState.snapshot["variables"]["theft_time"]["remaining"] == 3, "restart wipes evidence in GameState and the engine")
	await shot("restarted")
	print("== %s (%d failure%s) ==" % ["FAILED" if failures > 0 else "ALL PASSED", failures, "" if failures == 1 else "s"])
	GameState.delete_save()
	CSPBridge.stop()
	get_tree().quit(1 if failures > 0 else 0)
