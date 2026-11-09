class_name Journal
extends Control
## The detective's journal. Three tabs: Clues, Statements and Suspects. Everything shown
## comes from what the player has actually discovered.

signal closed

var is_open: bool = false
var _tabs: TabContainer
var _clue_list: ItemList
var _clue_detail: RichTextLabel
var _stmt_list: ItemList
var _stmt_detail: RichTextLabel
var _sus_list: ItemList
var _sus_detail: RichTextLabel
var _clue_ids: Array = []
var _stmt_ids: Array = []
var _sus_ids: Array = []
var _count_label: Label


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	UITheme.full_rect(dim)
	dim.color = Color(0.01, 0.015, 0.03, 0.66)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var margin := MarginContainer.new()
	UITheme.full_rect(margin)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 90)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 44)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.BORDER, 10, 2, 18))
	margin.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UITheme.label("DETECTIVE'S JOURNAL", 24, UITheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_count_label = UITheme.label("", 14, UITheme.DIM)
	head.add_child(_count_label)
	var close_btn := UITheme.button("Close  [J]", 15)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)

	var clues_tab := _split_tab("Clues")
	_clue_list = clues_tab[0]
	_clue_detail = clues_tab[1]
	_clue_list.item_selected.connect(_on_clue_selected)
	var stmt_tab := _split_tab("Statements")
	_stmt_list = stmt_tab[0]
	_stmt_detail = stmt_tab[1]
	_stmt_list.item_selected.connect(_on_stmt_selected)
	var sus_tab := _split_tab("Suspects")
	_sus_list = sus_tab[0]
	_sus_detail = sus_tab[1]
	_sus_list.item_selected.connect(_on_sus_selected)


func _split_tab(tab_name: String) -> Array:
	var hb := HBoxContainer.new()
	hb.name = tab_name
	hb.add_theme_constant_override("separation", 12)
	_tabs.add_child(hb)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(330, 0)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.allow_reselect = true
	list.add_theme_font_size_override("font_size", 15)
	hb.add_child(list)
	var detail := UITheme.rich(16)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_DARK, UITheme.BORDER, 6, 1, 14))
	pc.add_child(detail)
	hb.add_child(pc)
	return [list, detail]


func open(tab: int = -1) -> void:
	refresh()
	if tab >= 0:
		_tabs.current_tab = tab
	is_open = true
	visible = true
	Sfx.play("open")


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
	if (event.is_action_pressed("journal") or event.is_action_pressed("pause")) and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ content
func refresh() -> void:
	var snap: Dictionary = GameState.snapshot
	var status_map: Dictionary = snap.get("statement_status", {})
	_count_label.text = "%d clues   %d statements   " % [GameState.clue_count(), GameState.statement_count()]

	_clue_ids.clear()
	_clue_list.clear()
	for id in GameData.clue_order:
		if GameState.has(id):
			_clue_ids.append(id)
			var c: Dictionary = GameData.clues[id]
			var flag: String = ""
			if _clue_has_conflict(id):
				flag = "  (!)"
			_clue_list.add_item("[%s]  %s%s" % [GameData.class_short(c["class"]), c["name"], flag])
			_clue_list.set_item_custom_fg_color(_clue_list.item_count - 1, GameData.class_color(c["class"]))
	if _clue_ids.is_empty():
		_clue_detail.text = "[color=#%s]No clues yet. Explore the museum and inspect the glowing markers (E).[/color]" % UITheme.hex(UITheme.DIM)
	else:
		_clue_list.select(0)
		_on_clue_selected(0)

	_stmt_ids.clear()
	_stmt_list.clear()
	for sus_id in GameData.suspect_order:
		for sid in GameState.statements_by(sus_id):
			_stmt_ids.append(sid)
			var status: String = status_map.get(sid, "unverified")
			var tag: String = {"verified": "VERIFIED", "partly_verified": "PARTLY", "disputed": "DISPUTED", "unverified": "CLAIM"}.get(status, "CLAIM")
			_stmt_list.add_item("%s: [%s] %s" % [GameData.suspects[sus_id]["name"], tag, GameData.evidence_title(sid).get_slice(": ", 1)])
			_stmt_list.set_item_custom_fg_color(_stmt_list.item_count - 1, _status_color(status))
	if _stmt_ids.is_empty():
		_stmt_detail.text = "[color=#%s]No statements yet. Question the suspects. Remember: a statement is a claim, not a fact.[/color]" % UITheme.hex(UITheme.DIM)
	else:
		_stmt_list.select(0)
		_on_stmt_selected(0)

	_sus_ids.clear()
	_sus_list.clear()
	for sus_id in GameData.suspect_order:
		_sus_ids.append(sus_id)
		var s: Dictionary = GameData.suspects[sus_id]
		var tag2: String = "" if GameState.suspect_met(sus_id) else "   (not yet questioned)"
		_sus_list.add_item("%s - %s%s" % [s["name"], s["role"], tag2])
		_sus_list.set_item_custom_fg_color(_sus_list.item_count - 1, Color.html(s["color"]).lightened(0.45))
	_sus_list.select(0)
	_on_sus_selected(0)


func _status_color(status: String) -> Color:
	match status:
		"verified": return UITheme.GOOD
		"partly_verified": return UITheme.TEAL
		"disputed": return UITheme.WARN
	return UITheme.INFO


func _clue_has_conflict(id: String) -> bool:
	var snap: Dictionary = GameState.snapshot
	for x in snap.get("contradictions", []):
		if x["evidence"].has(id):
			return true
	for c in snap.get("conflicts", []):
		if c["evidence"].has(id):
			return true
	return false


func _on_clue_selected(i: int) -> void:
	if i < 0 or i >= _clue_ids.size():
		return
	var c: Dictionary = GameData.clues[_clue_ids[i]]
	var t: String = "[font_size=22][color=#%s]%s[/color][/font_size]\n" % [UITheme.hex(UITheme.GOLD), c["name"]]
	t += "%s   [color=#%s]%s  -  %s[/color]\n\n" % [UITheme.class_badge(c["class"]), UITheme.hex(UITheme.DIM), GameData.class_label(c["class"]), GameData.room_name(c["room"])]
	t += c["description"] + "\n\n"
	t += "[color=#%s]Key details[/color]\n" % UITheme.hex(UITheme.GOLD)
	for d in c["details"]:
		t += "  -  %s\n" % d
	t += "\n[color=#%s]What it tells you:[/color] %s\n" % [UITheme.hex(UITheme.GOOD), c["meaning"]]
	t += "[color=#%s]What it can't tell you:[/color] %s\n" % [UITheme.hex(UITheme.WARN), c["limits"]]
	var snap: Dictionary = GameState.snapshot
	var notes: Array = []
	for x in snap.get("contradictions", []):
		if x["evidence"].has(c["id"]):
			notes.append("[color=#%s]Contradiction:[/color] %s" % [UITheme.hex(UITheme.WARN), x["text"]])
	for k in snap.get("conflicts", []):
		if k["evidence"].has(c["id"]):
			notes.append("[color=#%s]Conflicting evidence:[/color] %s" % [UITheme.hex(UITheme.PURPLE), k["text"]])
	if not notes.is_empty():
		t += "\n" + "\n".join(PackedStringArray(notes))
	_clue_detail.text = t


func _on_stmt_selected(i: int) -> void:
	if i < 0 or i >= _stmt_ids.size():
		return
	var sid: String = _stmt_ids[i]
	var st: Dictionary = GameData.statements[sid]
	var sus: Dictionary = GameData.suspects[st["suspect"]]
	var status: String = GameState.snapshot.get("statement_status", {}).get(sid, "unverified")
	var words: Dictionary = {
		"unverified": "Unverified. This is only their word.",
		"verified": "Verified by confirmed evidence.",
		"partly_verified": "Partly verified: some of it is confirmed, not all.",
		"disputed": "Disputed: it conflicts with other evidence or another statement.",
	}
	var t: String = "[font_size=20][color=#%s]%s[/color][/font_size]  [color=#%s]%s[/color]\n\n" % [UITheme.hex(UITheme.GOLD), sus["name"], UITheme.hex(UITheme.DIM), sus["role"]]
	t += "[i]\"%s\"[/i]\n\n" % st["text"]
	t += "[color=#%s]%s[/color]\n" % [UITheme.hex(_status_color(status)), words.get(status, "")]
	for x in GameState.snapshot.get("contradictions", []):
		if x["evidence"].has(sid):
			t += "\n[color=#%s]Contradiction:[/color] %s" % [UITheme.hex(UITheme.WARN), x["text"]]
	for c in GameState.snapshot.get("corroborations", []):
		if c["evidence"].has(sid):
			t += "\n[color=#%s]Corroboration:[/color] %s" % [UITheme.hex(UITheme.GOOD), c["text"]]
	t += "\n\n[color=#%s]A statement is a claim, not a fact. Only confirmed evidence can rule someone out.[/color]" % UITheme.hex(UITheme.DIM)
	_stmt_detail.text = t


func _on_sus_selected(i: int) -> void:
	if i < 0 or i >= _sus_ids.size():
		return
	var id: String = _sus_ids[i]
	var s: Dictionary = GameData.suspects[id]
	var t: String = "[font_size=22][color=#%s]%s[/color][/font_size]  [color=#%s]%s[/color]\n\n" % [UITheme.hex(UITheme.GOLD), s["name"], UITheme.hex(UITheme.DIM), s["role"]]
	t += "[color=#%s]Initial lead:[/color] %s\n" % [UITheme.hex(UITheme.INFO), s["lead"]]
	t += "[color=#%s]Possible motive:[/color] %s\n" % [UITheme.hex(UITheme.INFO), s["motive"]]
	t += "[color=#%s]Possible opportunity:[/color] %s\n" % [UITheme.hex(UITheme.INFO), s["opportunity"]]
	t += "[color=#%s]These are leads, not proof of guilt.[/color]\n\n" % UITheme.hex(UITheme.DIM)
	var total: int = s["topics"].size()
	var asked: int = GameState.interviews.get(id, {}).get("topics", []).size()
	t += "[color=#%s]Interview:[/color] %d of %d topics asked\n" % [UITheme.hex(UITheme.GOLD), asked, total]
	var fresh: int = GameState.new_topics_count(id)
	if fresh > 0 and GameState.suspect_met(id):
		t += "[color=#%s]%d new topic(s) available to ask about.[/color]\n" % [UITheme.hex(UITheme.GOOD), fresh]
	var sids: Array = GameState.statements_by(id)
	if not sids.is_empty():
		t += "\n[color=#%s]What they've said[/color]\n" % UITheme.hex(UITheme.GOLD)
		var smap: Dictionary = GameState.snapshot.get("statement_status", {})
		for sid in sids:
			var status: String = smap.get(sid, "unverified")
			t += "  -  [color=#%s][%s][/color] [i]\"%s\"[/i]\n" % [UITheme.hex(_status_color(status)), status.replace("_", " ").to_upper(), GameData.statements[sid]["text"]]
	_sus_detail.text = t
