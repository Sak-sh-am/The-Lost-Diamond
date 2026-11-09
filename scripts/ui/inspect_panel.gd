class_name InspectPanel
extends Control
## Modal card shown when the player inspects a clue. The clue text is shown immediately;
## the "Evidence Board" section is filled in when the Python engine reports what the new
## evidence changed (so the UI never waits on the engine).

signal closed

var is_open: bool = false
var _card: PanelContainer
var _badge: RichTextLabel
var _title: Label
var _room: Label
var _desc: RichTextLabel
var _details: RichTextLabel
var _meaning: RichTextLabel
var _limits: RichTextLabel
var _board_title: Label
var _board: RichTextLabel
var _status: Label
var _close_btn: Button
var _clue_id: String = ""


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	UITheme.full_rect(dim)
	dim.color = Color(0.01, 0.015, 0.03, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	UITheme.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(800, 0)
	_card.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.GOLD, 10, 2, 22))
	center.add_child(_card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_card.add_child(v)

	var top := HBoxContainer.new()
	v.add_child(top)
	_badge = UITheme.rich(14, true)
	_badge.custom_minimum_size = Vector2(300, 0)
	top.add_child(_badge)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_room = UITheme.label("", 14, UITheme.DIM)
	top.add_child(_room)

	_title = UITheme.label("", 28, UITheme.GOLD)
	v.add_child(_title)
	_desc = UITheme.rich(17, true)
	v.add_child(_desc)
	_details = UITheme.rich(15, true)
	v.add_child(_details)

	v.add_child(HSeparator.new())
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 20)
	v.add_child(cols)
	_meaning = UITheme.rich(15, true)
	_meaning.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(_meaning)
	_limits = UITheme.rich(15, true)
	_limits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(_limits)

	v.add_child(HSeparator.new())
	_board_title = UITheme.label("EVIDENCE BOARD", 12, UITheme.GOLD)
	v.add_child(_board_title)
	_board = UITheme.rich(15, true)
	v.add_child(_board)

	var foot := HBoxContainer.new()
	v.add_child(foot)
	_status = UITheme.label("", 14, UITheme.GOOD)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_status)
	_close_btn = UITheme.button("Close  [E]", 16)
	_close_btn.pressed.connect(close)
	foot.add_child(_close_btn)


func open_clue(id: String) -> void:
	_clue_id = id
	var clue: Dictionary = GameData.clues[id]
	var cls: String = clue["class"]
	var already: bool = GameState.has(id)
	is_open = true
	visible = true
	Sfx.play("open")
	_badge.text = "[b]%s[/b]" % UITheme.class_badge(cls) + "   [color=#%s]%s[/color]" % [UITheme.hex(UITheme.DIM), GameData.class_label(cls)]
	_title.text = clue["name"]
	_room.text = GameData.room_name(clue["room"])
	_desc.text = clue["description"]
	var bullets := "[color=#%s]KEY DETAILS[/color]\n" % UITheme.hex(UITheme.GOLD)
	for d in clue["details"]:
		bullets += "  -  %s\n" % d
	_details.text = bullets.strip_edges()
	_meaning.text = "[color=#%s]WHAT IT TELLS YOU[/color]\n%s" % [UITheme.hex(UITheme.GOOD), clue["meaning"]]
	_limits.text = "[color=#%s]WHAT IT CAN'T TELL YOU[/color]\n%s" % [UITheme.hex(UITheme.WARN), clue["limits"]]
	_board.text = "[color=#%s]Checking the evidence board...[/color]" % UITheme.hex(UITheme.DIM)
	_status.text = "Already in your journal." if already else "Recorded in your journal."
	_close_btn.grab_focus()
	if already:
		_board.text = "[color=#%s]You've already recorded this. Open the board (B) to see how it fits.[/color]" % UITheme.hex(UITheme.DIM)
		return
	Sfx.play("pickup", -6.0)
	var delta: Dictionary = await GameState.discover(id)
	if not is_open or _clue_id != id:
		return
	_board.text = describe_delta(delta)


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	Sfx.play("close")
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if (event.is_action_pressed("advance") or event.is_action_pressed("pause")) and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()


## Turns an engine delta into short BBCode lines for the panel and toasts.
static func describe_delta(delta: Dictionary) -> String:
	if delta.is_empty():
		return "[color=#%s]The engine could not be reached, so the board was not updated.[/color]" % UITheme.hex(UITheme.BAD)
	var lines: Array = []
	for e in delta.get("new_eliminations", []):
		lines.append("[color=#%s]RULED OUT[/color]  %s: %s  [color=#%s]%s[/color]" % [
			UITheme.hex(UITheme.BAD), GameData.var_short(e["variable"]), e["label"], UITheme.hex(UITheme.DIM), e["reason"]])
	for c in delta.get("new_conflicts", []):
		lines.append("[color=#%s]CONFLICT[/color]  %s" % [UITheme.hex(UITheme.PURPLE), c["text"]])
	for x in delta.get("new_contradictions", []):
		lines.append("[color=#%s]CONTRADICTION[/color]  %s" % [UITheme.hex(UITheme.WARN), x["text"]])
	for c in delta.get("new_corroborations", []):
		lines.append("[color=#%s]CORROBORATED[/color]  %s" % [UITheme.hex(UITheme.GOOD), c["text"]])
	for d in delta.get("new_doubts", []):
		lines.append("[color=#%s]DOUBT (unverified)[/color]  %s: %s" % [UITheme.hex(UITheme.WARN), GameData.var_short(d.get("variable", "")), d.get("label", "")])
	for l in delta.get("new_leans", []):
		lines.append("[color=#%s]LEANS (unverified)[/color]  %s: %s" % [UITheme.hex(UITheme.TEAL), GameData.var_short(l.get("variable", "")), l.get("label", "")])
	if lines.is_empty():
		var msg := "No visible change yet."
		if int(delta.get("waiting", 0)) > 0:
			msg += " This clue feeds deductions that need more evidence. Keep investigating."
		return "[color=#%s]%s[/color]" % [UITheme.hex(UITheme.DIM), msg]
	var text: String = "\n".join(PackedStringArray(lines))
	if int(delta.get("waiting", 0)) > 0:
		text += "\n[color=#%s]More deductions are waiting on further evidence.[/color]" % UITheme.hex(UITheme.DIM)
	return text
