extends Node
## Headless smoke test for GameData, CSPBridge and GameState.
## Run:  godot --headless --path . res://tests/godot/test_bridge.tscn
var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("  PASS  ", label)
	else:
		print("  FAIL  ", label)
		failures += 1

func _ready() -> void:
	print("== bridge / state test ==")
	check(GameData.load_ok, "game data loads (%s)" % GameData.load_error)
	check(GameData.clues.size() >= 6, "at least 6 clues (%d)" % GameData.clues.size())
	check(GameData.suspects.size() == 4, "four suspects")
	check(InputMap.has_action("interact") and InputMap.has_action("move_up"), "input actions registered")

	var ok: bool = await CSPBridge.start()
	check(ok, "python engine starts: " + CSPBridge.status_text)
	if ok:
		var r: Dictionary = await CSPBridge.call_engine("state")
		check(r.get("ok", false), "state request")
		var d: Dictionary = await GameState.discover("camera_log")
		check(d.get("new_eliminations", []).size() == 1, "camera_log eliminates exactly one value")
		check(GameState.snapshot["variables"]["theft_time"]["remaining"] == 2, "board snapshot updated")
		var d2: Dictionary = await GameState.discover("camera_log")
		check(d2.is_empty(), "duplicate discovery ignored")
		var bad: Dictionary = await CSPBridge.call_engine("discover", {"evidence_id": "nope"})
		check(not bad["ok"] and bad["error"]["code"] == "unknown_evidence", "bad evidence id reported cleanly")
		var th: Dictionary = await CSPBridge.call_engine("check_theory", {"theory": {"thief": "alex", "theft_time": "before_845", "entry_route": "main_door"}})
		check(th["ok"] and th["data"]["status"] == "contradicted", "theory check works")
		# save / restore
		GameState.record_topic("alex", "alex_where")
		GameState.save_game()
		GameState.discovered = []
		var loaded: bool = await GameState.load_game()
		check(loaded and GameState.has("camera_log"), "save/load restores evidence")
		check(GameState.snapshot["variables"]["theft_time"]["remaining"] == 2, "engine state restored from save")
		check(GameState.topic_done("alex", "alex_where"), "interview record restored")
		GameState.delete_save()
		await GameState.new_game()
		check(GameState.snapshot["variables"]["theft_time"]["remaining"] == 3, "new game resets engine")
		CSPBridge.stop()
		var off: Dictionary = await CSPBridge.call_engine("state")
		check(not off["ok"] and off["error"]["code"] == "engine_offline", "offline calls fail gracefully")
	print("== %s (%d failure%s) ==" % ["FAILED" if failures > 0 else "ALL PASSED", failures, "" if failures == 1 else "s"])
	get_tree().quit(1 if failures > 0 else 0)
