class_name LevelComplete
extends Control
## End-of-level card. Shows the locked-in preliminary theory, never the solution.

signal keep_investigating
signal title_requested

var is_open: bool = false
var _body: RichTextLabel


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	UITheme.full_rect(dim)
	dim.color = Color(0.01, 0.015, 0.03, 0.9)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	UITheme.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 0)
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.GOLD, 10, 2, 28))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	_body = UITheme.rich(17, true)
	v.add_child(_body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var keep := UITheme.button("Keep investigating", 17)
	keep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keep.pressed.connect(func() -> void:
		close()
		keep_investigating.emit())
	row.add_child(keep)
	var title := UITheme.button("Save and return to title", 17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.pressed.connect(func() -> void: title_requested.emit())
	row.add_child(title)


func open(theory: Dictionary) -> void:
	var t: String = "[font_size=28][color=#f5c850]LEVEL 1 COMPLETE[/color][/font_size]\n[color=#9aa6c0]The Crime Scene[/color]\n\n"
	t += "You've committed to a [b]preliminary theory[/b]. It is consistent with your evidence, but it is [b]not proven[/b]:\n\n"
	for v in GameData.var_order:
		if theory.has(v):
			t += "  -  [color=#9aa6c0]%s:[/color]  [b]%s[/b]\n" % [GameData.var_short(v), GameData.value_label(v, theory[v])]
	t += "\nEvidence you relied on: %d item(s).\n" % theory.get("evidence", []).size()
	t += "\n[color=#9aa6c0]Your discoveries, interviews and theory have been saved for the next stage.[/color]\n"
	t += "[color=#f5c850]Level 2 - Hidden Truth[/color]  [color=#9aa6c0]is coming soon: new evidence, conflicting timelines and stronger constraints.[/color]"
	_body.text = t
	is_open = true
	visible = true


func close() -> void:
	is_open = false
	visible = false
