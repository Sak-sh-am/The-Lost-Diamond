class_name Briefing
extends Control
## Case briefing shown when a new investigation begins.

signal dismissed

var is_open: bool = false

const STORY := "[font_size=26][color=#f5c850]THE LOST DIAMOND[/color][/font_size]\n[color=#9aa6c0]Level 1  -  The Crime Scene[/color]\n\nBellhaven's Royal Museum is hosting an exhibition of the legendary [b]Star of Bellhaven[/b], a priceless diamond.\n\nAt about 9:00 PM a power interruption disrupted security. When the lights came back, the display case was open and empty.\n\nFour people are on your list. What you know about them are [i]leads[/i], not proof. Nobody is guilty just because they had access, a motive or a bad attitude.\n\n[b]How you work:[/b] the Evidence Board tracks four unknowns: [color=#f5c850]who[/color], [color=#f5c850]when[/color], [color=#f5c850]which route[/color] and [color=#f5c850]who used card M-07[/color]. Confirmed facts rule options out. Unverified clues only nudge. Statements are claims. [b]You[/b] combine the clues and decide.\n\nExplore the museum, inspect the glowing markers, question the suspects, and come back to the board."


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	UITheme.full_rect(dim)
	dim.color = Color(0.01, 0.015, 0.03, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	UITheme.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(860, 0)
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.GOLD, 10, 2, 28))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var story := UITheme.rich(18, true)
	story.text = STORY
	v.add_child(story)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	for id in GameData.suspect_order:
		var s: Dictionary = GameData.suspects[id]
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_DARK, Color.html(s["color"]).lightened(0.3), 6, 2, 8))
		var l := UITheme.rich(13, true)
		l.text = "[b]%s[/b]\n[color=#9aa6c0]%s[/color]" % [s["name"], s["role"]]
		pc.add_child(l)
		row.add_child(pc)
	var btn := UITheme.button("Begin the investigation  [E]", 18)
	btn.pressed.connect(close)
	v.add_child(btn)
	btn.name = "BeginButton"


func open() -> void:
	is_open = true
	visible = true
	find_child("BeginButton", true, false).grab_focus()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	Sfx.play("click")
	dismissed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and (event.is_action_pressed("advance") or event.is_action_pressed("pause")) and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()
