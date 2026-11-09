class_name TitleScreen
extends Control
## Title screen. Shows whether the Python CSP engine is connected (the game needs it for
## the evidence board) and offers New Investigation / Continue / Quit.

signal new_game_requested
signal continue_requested
signal quit_requested

var _status: Label
var _new_btn: Button
var _cont_btn: Button
var _retry_btn: Button
var _confirming: bool = false
var _t: float = 0.0
var _poll: float = 0.0


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	col.offset_left = 90
	col.offset_right = 520
	col.offset_top = -190
	col.offset_bottom = 230
	col.add_theme_constant_override("separation", 10)
	add_child(col)

	col.add_child(UITheme.label("A DETECTIVE MYSTERY", 14, UITheme.DIM))
	var title := UITheme.label("THE LOST\nDIAMOND", 62, UITheme.GOLD)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("outline_size", 8)
	col.add_child(title)
	col.add_child(UITheme.label("Level 1  -  The Crime Scene", 18, UITheme.TEXT))
	col.add_child(UITheme.spacer(14))

	_new_btn = UITheme.button("New investigation", 20)
	_new_btn.pressed.connect(_on_new)
	col.add_child(_new_btn)
	_cont_btn = UITheme.button("Continue", 20)
	_cont_btn.pressed.connect(func() -> void: continue_requested.emit())
	col.add_child(_cont_btn)
	var quit := UITheme.button("Quit", 20)
	quit.pressed.connect(func() -> void: quit_requested.emit())
	col.add_child(quit)
	col.add_child(UITheme.spacer(10))

	_status = UITheme.label("", 14, UITheme.DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(430, 0)
	col.add_child(_status)
	_retry_btn = UITheme.button("Retry connecting to the CSP engine", 15)
	_retry_btn.pressed.connect(func() -> void: CSPBridge.start())
	col.add_child(_retry_btn)

	var foot := UITheme.label("Think like a constraint solver: variables, domains, constraints. You are the detective.", 13, UITheme.DIM)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 90
	foot.offset_top = -40
	foot.offset_bottom = -14
	add_child(foot)
	_refresh()
	_new_btn.grab_focus()


func _process(delta: float) -> void:
	_t += delta
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.25
		_refresh()
	queue_redraw()


func _refresh() -> void:
	var ready: bool = CSPBridge.ready_flag
	var has_save: bool = GameState.has_save()
	_new_btn.disabled = not ready
	_cont_btn.disabled = not (ready and has_save)
	_cont_btn.visible = has_save
	_retry_btn.visible = not ready and not CSPBridge._starting
	if not GameData.load_ok:
		_status.text = "Game data problem: " + GameData.load_error
		_status.add_theme_color_override("font_color", UITheme.BAD)
	elif ready:
		_status.text = "CSP engine connected. " + CSPBridge.status_text
		_status.add_theme_color_override("font_color", UITheme.GOOD)
	elif CSPBridge._starting:
		_status.text = "Connecting to the Python CSP engine..."
		_status.add_theme_color_override("font_color", UITheme.WARN)
	else:
		_status.text = CSPBridge.status_text
		_status.add_theme_color_override("font_color", UITheme.BAD)
	if not _confirming:
		_new_btn.text = "New investigation"


func _on_new() -> void:
	if GameState.has_save() and not _confirming:
		_confirming = true
		_new_btn.text = "Overwrite your saved game? Click again"
		return
	_confirming = false
	new_game_requested.emit()


func _draw() -> void:
	var s: Vector2 = size
	# night-sky gradient
	var steps: int = 24
	for i in steps:
		var f: float = float(i) / steps
		draw_rect(Rect2(0, s.y * f, s.x, s.y / steps + 1.0), Color(0.03 + 0.05 * f, 0.04 + 0.05 * f, 0.09 + 0.1 * f))
	# faint isometric grid
	var origin := Vector2(s.x * 0.5, s.y * 0.30)
	for i in range(-14, 15):
		draw_line(origin + Vector2(i * 64.0, 0) + Vector2(-900, -450), origin + Vector2(i * 64.0, 0) + Vector2(900, 450), Color(0.4, 0.5, 0.8, 0.045), 1.0)
		draw_line(origin + Vector2(i * 64.0, 0) + Vector2(900, -450), origin + Vector2(i * 64.0, 0) + Vector2(-900, 450), Color(0.4, 0.5, 0.8, 0.045), 1.0)
	# the diamond
	var c := Vector2(s.x * 0.69, s.y * 0.46 + sin(_t * 1.3) * 8.0)
	var w: float = 150.0 * (0.9 + 0.1 * cos(_t * 0.9))
	var top := c + Vector2(0, -150)
	var left := c + Vector2(-w, -50)
	var right := c + Vector2(w, -50)
	var bottom := c + Vector2(0, 150)
	var mid_l := c + Vector2(-w * 0.45, -50)
	var mid_r := c + Vector2(w * 0.45, -50)
	draw_colored_polygon(PackedVector2Array([left, mid_l, top]), Color(0.62, 0.9, 1.0))
	draw_colored_polygon(PackedVector2Array([mid_l, mid_r, top]), Color(0.85, 0.97, 1.0))
	draw_colored_polygon(PackedVector2Array([mid_r, right, top]), Color(0.5, 0.82, 0.96))
	draw_colored_polygon(PackedVector2Array([left, mid_l, bottom]), Color(0.3, 0.62, 0.84))
	draw_colored_polygon(PackedVector2Array([mid_l, mid_r, bottom]), Color(0.42, 0.74, 0.94))
	draw_colored_polygon(PackedVector2Array([mid_r, right, bottom]), Color(0.22, 0.5, 0.74))
	draw_polyline(PackedVector2Array([left, top, right, bottom, left, mid_l, mid_r, right]), Color(0.9, 0.98, 1.0, 0.55), 1.5)
	draw_line(top, mid_l, Color(1, 1, 1, 0.35), 1.0)
	draw_line(top, mid_r, Color(1, 1, 1, 0.35), 1.0)
	# glow rings and sparkles
	for i in 4:
		draw_arc(c, 190.0 + i * 38.0 + sin(_t + i) * 6.0, 0, TAU, 64, Color(0.6, 0.85, 1.0, 0.07 - i * 0.015), 2.0)
	for i in 9:
		var a: float = float(i) * 0.7 + 0.3
		var p: Vector2 = c + Vector2(cos(a * 2.1) * (210.0 + i * 12.0), sin(a * 1.7) * (170.0 + i * 8.0))
		var tw: float = 0.5 + 0.5 * sin(_t * 2.0 + i * 1.9)
		var r: float = 3.0 + tw * 5.0
		var sc := Color(1.0, 0.92, 0.65, 0.3 + tw * 0.6)
		draw_line(p + Vector2(-r, 0), p + Vector2(r, 0), sc, 1.5)
		draw_line(p + Vector2(0, -r), p + Vector2(0, r), sc, 1.5)
