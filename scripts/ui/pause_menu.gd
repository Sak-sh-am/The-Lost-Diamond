class_name PauseMenu
extends Control
## Pause menu: resume, controls, sound toggle, restart (with confirmation), return to title.

signal resume_requested
signal restart_requested
signal title_requested

var is_open: bool = false
var _controls: RichTextLabel
var _restart_btn: Button
var _confirming: bool = false
var _sound_btn: Button
var _resume_btn: Button


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	UITheme.full_rect(dim)
	dim.color = Color(0.01, 0.015, 0.03, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	UITheme.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.GOLD, 10, 2, 24))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := UITheme.label("PAUSED", 28, UITheme.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_resume_btn = UITheme.button("Resume  [Esc]", 18)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	v.add_child(_resume_btn)
	var ctl := UITheme.button("Show / hide controls", 16)
	ctl.pressed.connect(func() -> void: _controls.visible = not _controls.visible)
	v.add_child(ctl)
	_controls = UITheme.rich(15, true)
	_controls.text = "[b]WASD / Arrow keys[/b]  move\n[b]E[/b]  inspect / talk / continue\n[b]J[/b]  journal      [b]B[/b] or [b]Tab[/b]  evidence board\n[b]T[/b]  (in the board) submit theory\n[b]Esc[/b]  pause / close any window"
	_controls.visible = false
	v.add_child(_controls)
	_sound_btn = UITheme.button("Sound: on", 16)
	_sound_btn.pressed.connect(_toggle_sound)
	v.add_child(_sound_btn)
	_restart_btn = UITheme.button("Restart investigation", 16)
	_restart_btn.pressed.connect(_on_restart)
	v.add_child(_restart_btn)
	var quit := UITheme.button("Save and return to title", 16)
	quit.pressed.connect(func() -> void: title_requested.emit())
	v.add_child(quit)
	v.add_child(UITheme.label("Progress is saved automatically.", 12, UITheme.DIM))


func open() -> void:
	is_open = true
	visible = true
	_confirming = false
	_restart_btn.text = "Restart investigation"
	_sound_btn.text = "Sound: " + ("on" if Sfx.enabled else "off")
	Sfx.play("open")
	_resume_btn.grab_focus()


func close() -> void:
	is_open = false
	visible = false


func _toggle_sound() -> void:
	Sfx.set_enabled(not Sfx.enabled)
	if Sfx.enabled:
		Sfx.start_ambience()
	_sound_btn.text = "Sound: " + ("on" if Sfx.enabled else "off")


func _on_restart() -> void:
	if not _confirming:
		_confirming = true
		_restart_btn.text = "Really restart? All progress is lost. Click again."
		_restart_btn.add_theme_color_override("font_color", UITheme.BAD)
		return
	restart_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("pause") and not event.is_echo():
		resume_requested.emit()
		get_viewport().set_input_as_handled()
