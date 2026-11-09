class_name Hud
extends Control
## Unobtrusive heads-up display: objective (top-left), progress (top-right), control hints
## (bottom-left), interaction prompt (bottom-centre), toasts and room-name banner.

var _objective_label: Label
var _progress_label: Label
var _board_alert: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _toasts: VBoxContainer
var _banner: Label
var _banner_tween: Tween = null


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Objective
	var obj := PanelContainer.new()
	obj.position = Vector2(16, 14)
	obj.custom_minimum_size = Vector2(340, 0)
	obj.add_theme_stylebox_override("panel", UITheme.box(Color(0.04, 0.05, 0.09, 0.82), Color(0.3, 0.37, 0.55, 0.7), 8, 1, 12))
	obj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 2)
	obj.add_child(ov)
	ov.add_child(UITheme.label("OBJECTIVE", 12, UITheme.GOLD))
	_objective_label = UITheme.label("", 15, UITheme.TEXT)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_label.custom_minimum_size = Vector2(316, 0)
	ov.add_child(_objective_label)
	add_child(obj)

	# Progress (top right)
	var prog := PanelContainer.new()
	prog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	prog.offset_left = -300
	prog.offset_right = -16
	prog.offset_top = 14
	prog.add_theme_stylebox_override("panel", UITheme.box(Color(0.04, 0.05, 0.09, 0.82), Color(0.3, 0.37, 0.55, 0.7), 8, 1, 12))
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 2)
	prog.add_child(pv)
	_progress_label = UITheme.label("", 14, UITheme.DIM)
	pv.add_child(_progress_label)
	_board_alert = UITheme.label("", 14, UITheme.GOLD)
	pv.add_child(_board_alert)
	add_child(prog)

	# Control hints
	var hint := UITheme.label("WASD / Arrows move    E interact    J journal    B evidence board    Esc pause", 13, Color(0.6, 0.66, 0.8, 0.85))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 16
	hint.offset_top = -30
	hint.offset_bottom = -8
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)

	# Interaction prompt
	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.04, 0.05, 0.09, 0.92), UITheme.GOLD, 18, 1, 16))
	_prompt_label = UITheme.label("", 17, UITheme.TEXT)
	_prompt_panel.add_child(_prompt_label)
	_prompt_panel.visible = false
	add_child(_prompt_panel)

	# Toasts
	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toasts.offset_left = -300
	_toasts.offset_right = 300
	_toasts.offset_top = 70
	_toasts.add_theme_constant_override("separation", 6)
	add_child(_toasts)

	# Room banner
	_banner = UITheme.label("", 30, Color(1, 1, 1, 0))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -300
	_banner.offset_right = 300
	_banner.offset_top = 16
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_banner.add_theme_constant_override("outline_size", 6)
	add_child(_banner)


func set_objective(text: String) -> void:
	_objective_label.text = text


func set_progress(clues: int, clues_total: int, statements: int, met: int, suspects_total: int) -> void:
	_progress_label.text = "Clues %d/%d    Statements %d\nSuspects questioned %d/%d" % [clues, clues_total, statements, met, suspects_total]


func set_board_alert(on: bool) -> void:
	_board_alert.text = "Evidence Board updated (B)" if on else ""


func show_prompt(text: String, screen_pos: Vector2) -> void:
	_prompt_label.text = "[E]  " + text
	_prompt_panel.visible = true
	_prompt_panel.reset_size()
	var size_now: Vector2 = _prompt_panel.size
	var vp: Vector2 = get_viewport_rect().size
	var p := Vector2(screen_pos.x - size_now.x * 0.5, screen_pos.y)
	p.x = clampf(p.x, 12.0, vp.x - size_now.x - 12.0)
	p.y = clampf(p.y, 60.0, vp.y - size_now.y - 40.0)
	_prompt_panel.position = p


func hide_prompt() -> void:
	_prompt_panel.visible = false


func toast(text: String, kind: String = "info", seconds: float = 4.5) -> void:
	var color: Color = UITheme.INFO
	match kind:
		"good": color = UITheme.GOOD
		"warn": color = UITheme.WARN
		"bad", "error": color = UITheme.BAD
		"deduce": color = UITheme.GOLD
		"purple": color = UITheme.PURPLE
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_theme_stylebox_override("panel", UITheme.box(Color(0.04, 0.05, 0.09, 0.94), color, 8, 1, 12))
	var l := UITheme.rich(15, true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(560, 0)
	l.text = text
	pc.add_child(l)
	pc.modulate.a = 0.0
	_toasts.add_child(pc)
	var tw := pc.create_tween()
	tw.tween_property(pc, "modulate:a", 1.0, 0.18)
	tw.tween_interval(seconds)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.tween_callback(pc.queue_free)
	while _toasts.get_child_count() > 3:
		var old: Node = _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()


func show_room(room_name: String) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	_banner.text = room_name.to_upper()
	_banner.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	_banner_tween = create_tween()
	_banner_tween.tween_method(func(a: float) -> void: _banner.add_theme_color_override("font_color", Color(0.96, 0.9, 0.7, a)), 0.0, 0.95, 0.35)
	_banner_tween.tween_interval(1.6)
	_banner_tween.tween_method(func(a: float) -> void: _banner.add_theme_color_override("font_color", Color(0.96, 0.9, 0.7, a)), 0.95, 0.0, 0.8)
