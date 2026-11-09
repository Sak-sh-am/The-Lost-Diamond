class_name DialogueBox
extends Control
## Suspect conversations. Flow: greeting -> topic menu -> answer lines -> menu -> ... -> leave.
## Topics marked `requires` only appear once the player has discovered those clues, so
## pressing a suspect on a contradiction is a reward for investigating.
##
## Controls: E / Space / Enter / click advance. 1-9 pick a topic. Esc leaves.

signal finished

const TYPE_SPEED := 75.0

var suspect_id: String = ""
var is_open: bool = false

var _suspect: Dictionary = {}
var _panel: PanelContainer
var _name_label: Label
var _role_label: Label
var _text: RichTextLabel
var _hint: Label
var _menu: VBoxContainer
var _swatch: ColorRect
var _typing: bool = false
var _chars: float = 0.0
var _advance: bool = false
var _choice_made: bool = false
var _choice: Variant = null
var _abort: bool = false
var _blip_timer: int = 0


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 90
	_panel.offset_right = -90
	_panel.offset_bottom = -26
	_panel.offset_top = -120
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.045, 0.058, 0.105, 0.97), UITheme.GOLD, 10, 2, 16))
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	_panel.add_child(root)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root.add_child(head)
	_swatch = ColorRect.new()
	_swatch.custom_minimum_size = Vector2(8, 30)
	head.add_child(_swatch)
	_name_label = UITheme.label("", 24, UITheme.GOLD)
	head.add_child(_name_label)
	_role_label = UITheme.label("", 15, UITheme.DIM)
	_role_label.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_role_label)

	_text = UITheme.rich(19)
	_text.custom_minimum_size = Vector2(0, 66)
	root.add_child(_text)

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 3)
	root.add_child(_menu)

	_hint = UITheme.label("", 13, UITheme.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_hint)


func run(id: String) -> void:
	## Coroutine: returns after the conversation has ended (also emits `finished`).
	suspect_id = id
	_suspect = GameData.suspects[id]
	is_open = true
	_abort = false
	visible = true
	_name_label.text = _suspect["name"]
	_role_label.text = _suspect["role"]
	_swatch.color = Color.html(_suspect["color"]).lightened(0.25)
	Sfx.play("open")

	var met_before: bool = GameState.suspect_met(id)
	GameState.mark_met(id)
	if not met_before:
		for line in _suspect["intro"]:
			if _abort:
				break
			await _say(line)
	else:
		await _say("Back again, Detective? Go on.")

	while not _abort:
		var topic: Variant = await _choose_topic()
		if topic == null:
			break
		var t: Dictionary = topic
		GameState.record_topic(id, t["id"])
		for st in t["grants"]:
			if not GameState.has(st):
				GameState.discover(st)   # not awaited on purpose: the answer streams while the engine thinks
		for line in t["lines"]:
			if _abort:
				break
			await _say(line)

	is_open = false
	visible = false
	Sfx.play("close")
	finished.emit()


# ------------------------------------------------------------------ one line of speech
func _say(line: String) -> void:
	_clear_menu()
	_text.text = line
	_text.visible_characters = 0
	_chars = 0.0
	_typing = true
	_advance = false
	_hint.text = "[E / Space / click]  continue        [Esc]  end conversation"
	while _typing and not _abort:
		await get_tree().process_frame
	_text.visible_characters = -1
	_advance = false
	while not _advance and not _abort:
		await get_tree().process_frame


func _process(delta: float) -> void:
	if not _typing:
		return
	_chars += delta * TYPE_SPEED
	var total: int = _text.get_total_character_count()
	_text.visible_characters = int(_chars)
	var step: int = int(_chars / 3.0)
	if step != _blip_timer:
		_blip_timer = step
		Sfx.play("blip", -26.0, randf_range(0.9, 1.15))
	if int(_chars) >= total:
		_typing = false


# ------------------------------------------------------------------ topic menu
func _clear_menu() -> void:
	for c in _menu.get_children():
		c.queue_free()
	_menu.hide()


func _choose_topic() -> Variant:
	_clear_menu()
	_choice_made = false
	_choice = null
	_typing = false
	_text.visible_characters = -1
	_hint.text = "[1-9] or click to ask        [Up/Down + Enter] select        [Esc] leave"
	var topics: Array = []
	for t in _suspect["topics"]:
		if GameState.topic_available(t):
			topics.append(t)
	var first_button: Button = null
	var n: int = 0
	for t in topics:
		n += 1
		var done: bool = GameState.topic_done(suspect_id, t["id"])
		var label: String = "%d.  %s" % [n, t["label"]]
		if done:
			label += "     (asked)"
		elif not t["requires"].is_empty():
			label += "     NEW - you can press on this"
		var b := UITheme.button(label, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 30)
		if done:
			b.add_theme_color_override("font_color", UITheme.DIM)
		elif not t["requires"].is_empty():
			b.add_theme_color_override("font_color", UITheme.GOLD)
		b.pressed.connect(_on_topic_pressed.bind(t))
		_menu.add_child(b)
		if first_button == null:
			first_button = b
	var leave := UITheme.button("Leave the conversation", 15)
	leave.alignment = HORIZONTAL_ALIGNMENT_LEFT
	leave.custom_minimum_size = Vector2(0, 30)
	leave.add_theme_color_override("font_color", UITheme.DIM)
	leave.pressed.connect(_on_leave_pressed)
	_menu.add_child(leave)
	_menu.show()
	if first_button != null:
		first_button.grab_focus()
	else:
		leave.grab_focus()
	while not _choice_made and not _abort:
		await get_tree().process_frame
	_clear_menu()
	return _choice


func _on_topic_pressed(t: Dictionary) -> void:
	Sfx.play("click")
	_choice = t
	_choice_made = true


func _on_leave_pressed() -> void:
	_choice = null
	_choice_made = true


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("pause") and not event.is_echo():
		_abort = true
		_typing = false
		get_viewport().set_input_as_handled()
		return
	if _menu.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			var k: int = event.keycode
			if k >= KEY_1 and k <= KEY_9:
				var idx: int = k - KEY_1
				var buttons: Array = _menu.get_children()
				if idx < buttons.size() - 1:
					(buttons[idx] as Button).pressed.emit()
					get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("advance") and not event.is_echo():
		_complete_or_advance()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not is_open or _menu.visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_complete_or_advance()
		accept_event()


func _complete_or_advance() -> void:
	if _typing:
		_chars = 99999.0
	else:
		_advance = true
