extends Node
## Root controller: title screen <-> level, with fades. Levels are looked up in
## GameData.LEVELS so adding Level 2/3 later means adding a scene and nothing else here.

var _theme: Theme
var _screen_layer: CanvasLayer
var _fade: ColorRect
var _current: Node = null
var _busy: bool = false


func _ready() -> void:
	_theme = UITheme.make_theme()
	_screen_layer = CanvasLayer.new()
	_screen_layer.layer = 1
	add_child(_screen_layer)
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 100
	add_child(fade_layer)
	_fade = ColorRect.new()
	UITheme.full_rect(_fade)
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(_fade)
	_show_title()
	CSPBridge.start()
	await _fade_to(0.0)


func _fade_to(alpha: float, seconds: float = 0.35) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, seconds)
	await tw.finished


func _clear_current() -> void:
	if _current != null:
		_current.queue_free()
		_current = null
	for c in _screen_layer.get_children():
		c.queue_free()


func _show_title() -> void:
	_clear_current()
	Sfx.stop_ambience()
	var t: TitleScreen = (load("res://scenes/ui/title_screen.tscn") as PackedScene).instantiate() as TitleScreen
	t.theme = _theme
	_screen_layer.add_child(t)
	t.new_game_requested.connect(_on_new_game)
	t.continue_requested.connect(_on_continue)
	t.quit_requested.connect(_on_quit)
	_current = null


func _start_level(n: int) -> void:
	_clear_current()
	var path: String = GameData.level_path(n)
	if path == "" or not ResourceLoader.exists(path):
		push_error("Level %d is not available." % n)
		_show_title()
		return
	var lvl: Node = (load(path) as PackedScene).instantiate()
	add_child(lvl)
	_current = lvl
	lvl.request_title.connect(_on_back_to_title)
	lvl.request_restart.connect(_on_restart)


func _on_new_game() -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0)
	_clear_current()
	GameState.delete_save()
	await GameState.new_game()
	_start_level(1)
	await _fade_to(0.0)
	_busy = false


func _on_continue() -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0)
	var ok: bool = await GameState.load_game()
	if ok:
		_start_level(1)
	else:
		_show_title()
	await _fade_to(0.0)
	_busy = false


func _on_restart() -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0)
	_clear_current()
	await get_tree().process_frame
	GameState.delete_save()
	await GameState.new_game()
	_start_level(1)
	await _fade_to(0.0)
	_busy = false


func _on_back_to_title() -> void:
	if _busy:
		return
	_busy = true
	GameState.save_game()
	await _fade_to(1.0)
	_show_title()
	await _fade_to(0.0)
	_busy = false


func _on_quit() -> void:
	GameState.save_game()
	CSPBridge.stop()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		CSPBridge.stop()
