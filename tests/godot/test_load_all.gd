extends Node
## Loads every script and scene in the project so parse errors surface immediately.
var failures: int = 0

func _scan(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var name: String = d.get_next()
	while name != "":
		if name != "." and name != ".." and not name.begins_with("."):
			var full: String = dir_path.path_join(name)
			if d.current_is_dir():
				_scan(full, out)
			elif name.ends_with(".gd") or name.ends_with(".tscn"):
				out.append(full)
		name = d.get_next()

func _ready() -> void:
	var files: Array = []
	_scan("res://scripts", files)
	_scan("res://scenes", files)
	files.sort()
	for f in files:
		var res: Resource = load(f)
		if res == null:
			print("  FAIL  load ", f)
			failures += 1
			continue
		if res is GDScript and not (res as GDScript).can_instantiate():
			print("  FAIL  cannot instantiate ", f)
			failures += 1
		elif res is PackedScene and not (res as PackedScene).can_instantiate():
			print("  FAIL  scene cannot instantiate ", f)
			failures += 1
		else:
			print("  ok    ", f)
	print("== %s (%d files, %d failure%s) ==" % ["FAILED" if failures > 0 else "ALL LOADED", files.size(), failures, "" if failures == 1 else "s"])
	get_tree().quit(1 if failures > 0 else 0)
