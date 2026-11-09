class_name EvidenceBoard
extends Control
## The interactive CSP view. Each variable is a card; each candidate value is a chip whose
## colour shows its status as computed by the Python engine from DISCOVERED evidence only:
##
##   Possible / leans (unverified) / doubtful (unverified) / contested / Ruled out (confirmed)
##
## Click a chip to see why, and which clues support that reasoning. The player's own
## deductions (suspect / rule out) are kept separate and are never treated as confirmed.

signal closed
signal theory_requested

var is_open: bool = false
var blocked: bool = false          # true while the theory panel is open above the board

var _grid: GridContainer
var _chips: Dictionary = {}
var _selected_var: String = ""
var _selected_val: String = ""
var _tabs: TabContainer
var _detail: RichTextLabel
var _source: RichTextLabel
var _btn_suspect: Button
var _btn_rule: Button
var _mark_note: Label
var _log: RichTextLabel
var _conflicts: RichTextLabel
var _stats: Label
var _req: Label
var _submit: Button
var _seen: Dictionary = {}          # "var:value" -> status when the board was last closed


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	UITheme.full_rect(dim)
	dim.color = Color(0.01, 0.015, 0.03, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var margin := MarginContainer.new()
	UITheme.full_rect(margin)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 34)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.BORDER, 10, 2, 16))
	margin.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	panel.add_child(root)

	# ---- header
	var head := HBoxContainer.new()
	root.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	titles.add_child(UITheme.label("EVIDENCE BOARD", 24, UITheme.GOLD))
	titles.add_child(UITheme.label("Four unknowns. Every clue narrows what is possible. Click a candidate to see why.", 14, UITheme.DIM))
	var close_btn := UITheme.button("Close  [B]", 15)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	var legend := UITheme.rich(13, true)
	legend.text = _legend_text()
	root.add_child(legend)

	# ---- body
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.12
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_stretch_ratio = 1.0
	body.add_child(_tabs)

	var dv := VBoxContainer.new()
	dv.name = "Why"
	dv.add_theme_constant_override("separation", 6)
	_tabs.add_child(dv)
	_detail = UITheme.rich(14)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.meta_clicked.connect(_on_meta)
	dv.add_child(_detail)
	var marks := HBoxContainer.new()
	marks.add_theme_constant_override("separation", 6)
	dv.add_child(marks)
	_btn_suspect = UITheme.button("I suspect this", 14)
	_btn_suspect.pressed.connect(_toggle_mark.bind("suspect"))
	marks.add_child(_btn_suspect)
	_btn_rule = UITheme.button("I rule this out", 14)
	_btn_rule.pressed.connect(_toggle_mark.bind("ruled_out"))
	marks.add_child(_btn_rule)
	_mark_note = UITheme.label("", 12, UITheme.DIM)
	_mark_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mark_note.custom_minimum_size = Vector2(300, 0)
	dv.add_child(_mark_note)
	var src_panel := PanelContainer.new()
	src_panel.custom_minimum_size = Vector2(0, 96)
	src_panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_DARK, UITheme.BORDER, 6, 1, 10))
	dv.add_child(src_panel)
	_source = UITheme.rich(13)
	_source.text = "[color=#%s]Click a clue name in the explanation to read its source here.[/color]" % UITheme.hex(UITheme.DIM)
	src_panel.add_child(_source)

	_log = UITheme.rich(14)
	_log.name = "Deductions"
	_log.meta_clicked.connect(_on_meta)
	_tabs.add_child(_log)
	_conflicts = UITheme.rich(14)
	_conflicts.name = "Conflicts"
	_conflicts.meta_clicked.connect(_on_meta)
	_tabs.add_child(_conflicts)

	# ---- footer
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	root.add_child(foot)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	foot.add_child(left)
	_stats = UITheme.label("", 14, UITheme.TEXT)
	left.add_child(_stats)
	_req = UITheme.label("", 13, UITheme.DIM)
	left.add_child(_req)
	_submit = UITheme.button("Submit preliminary theory", 16)
	_submit.pressed.connect(func() -> void: theory_requested.emit())
	foot.add_child(_submit)

	GameState.snapshot_changed.connect(_on_snapshot_changed)
	GameState.marks_changed.connect(_on_marks_changed)


func _legend_text() -> String:
	var parts: Array = []
	for st in ["open", "leaning", "doubtful", "contested", "eliminated"]:
		var word: String = {"open": "Possible", "leaning": "Leans this way (unverified)", "doubtful": "Doubtful (unverified)", "contested": "Contested (unverified)", "eliminated": "Ruled out (confirmed)"}[st]
		parts.append("[bgcolor=#%s]  [/bgcolor] %s" % [UITheme.hex(UITheme.STATUS_COLOR[st]), word])
	return "    ".join(PackedStringArray(parts)) + "    [color=#%s]Statements are claims, never proof.[/color]" % UITheme.hex(UITheme.DIM)


# ------------------------------------------------------------------ open / close
func open() -> void:
	is_open = true
	visible = true
	Sfx.play("open")
	refresh()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_remember_statuses()
	Sfx.play("close")
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or blocked:
		return
	if (event.is_action_pressed("board") or event.is_action_pressed("pause")) and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T and _submit.visible and not _submit.disabled:
		theory_requested.emit()
		get_viewport().set_input_as_handled()


func _on_snapshot_changed() -> void:
	if is_open:
		refresh()


func _on_marks_changed() -> void:
	if is_open:
		refresh()


func _remember_statuses() -> void:
	_seen.clear()
	for v in GameState.snapshot.get("variables", {}):
		for c in GameState.snapshot["variables"][v]["candidates"]:
			_seen[v + ":" + c["value"]] = c["status"]


# ------------------------------------------------------------------ rendering
func refresh() -> void:
	var snap: Dictionary = GameState.snapshot
	for c in _grid.get_children():
		c.queue_free()
	_chips.clear()
	if snap.is_empty() or not snap.has("variables"):
		_detail.text = "[color=#%s]The CSP engine has not reported yet.[/color]" % UITheme.hex(UITheme.BAD)
		return
	for v in GameData.var_order:
		_grid.add_child(_make_card(v, snap["variables"][v]))
	if _selected_var == "" or not snap["variables"].has(_selected_var):
		_selected_var = GameData.var_order[0]
		_selected_val = snap["variables"][_selected_var]["candidates"][0]["value"]
	_update_chip_styles()
	_render_detail()
	_render_log(snap)
	_render_conflicts(snap)
	_render_footer()


func _make_card(v: String, info: Dictionary) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UITheme.box(Color(0.06, 0.075, 0.13), UITheme.BORDER, 8, 1, 8))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	pc.add_child(vb)
	var q := UITheme.label(info["question"], 15, UITheme.GOLD)
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.custom_minimum_size = Vector2(250, 0)
	vb.add_child(q)
	vb.add_child(UITheme.label("%d of %d still possible" % [info["remaining"], info["total"]], 12, UITheme.DIM))
	for cand in info["candidates"]:
		var b := UITheme.button("", 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.text = _chip_text(v, cand)
		b.pressed.connect(_select.bind(v, cand["value"]))
		if cand["status"] == "eliminated":
			b.add_theme_color_override("font_color", Color(0.55, 0.58, 0.66))
		vb.add_child(b)
		_chips[v + ":" + cand["value"]] = b
	return pc


func _chip_text(v: String, cand: Dictionary) -> String:
	var line1: String = cand["label"]
	if cand["detail"] != "":
		line1 += "   -   " + cand["detail"]
	var status: String = cand["status"]
	var line2: String = {
		"open": "Possible",
		"leaning": "Possible - leans this way",
		"doubtful": "Possible - doubtful",
		"contested": "Possible - contested",
		"eliminated": "Ruled out",
	}[status]
	var claims: int = cand["claims"].size()
	if claims > 0:
		line2 += "   |   %d claim%s" % [claims, "" if claims == 1 else "s"]
	var mark: String = GameState.get_mark(v, cand["value"])
	if mark == "suspect":
		line2 += "   |   YOU: suspect"
	elif mark == "ruled_out":
		line2 += "   |   YOU: ruled out"
	var key: String = v + ":" + cand["value"]
	if _seen.has(key) and _seen[key] != status:
		line2 += "   |   CHANGED"
	return line1 + "\n" + line2


func _update_chip_styles() -> void:
	var snap_vars: Dictionary = GameState.snapshot.get("variables", {})
	for key in _chips:
		var parts: PackedStringArray = key.split(":")
		var status: String = "open"
		for c in snap_vars[parts[0]]["candidates"]:
			if c["value"] == parts[1]:
				status = c["status"]
		var selected: bool = parts[0] == _selected_var and parts[1] == _selected_val
		var b: Button = _chips[key]
		b.add_theme_stylebox_override("normal", _chip_style(status, selected, false))
		b.add_theme_stylebox_override("hover", _chip_style(status, selected, true))
		b.add_theme_stylebox_override("pressed", _chip_style(status, true, true))
		b.add_theme_stylebox_override("focus", _chip_style(status, true, false))


func _chip_style(status: String, selected: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var bg: Color = UITheme.STATUS_BG[status]
	sb.bg_color = bg.lightened(0.08) if hover else bg
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	if selected:
		sb.set_border_width_all(2)
		sb.border_color = UITheme.GOLD
	else:
		sb.border_width_left = 6
		sb.border_color = UITheme.STATUS_COLOR[status]
	return sb


func _select(v: String, val: String) -> void:
	Sfx.play("click")
	_selected_var = v
	_selected_val = val
	_update_chip_styles()
	_tabs.current_tab = 0
	_render_detail()


func _candidate(v: String, val: String) -> Dictionary:
	for c in GameState.snapshot["variables"][v]["candidates"]:
		if c["value"] == val:
			return c
	return {}


func _ev_links(ids: Array) -> String:
	var parts: Array = []
	for id in ids:
		var cls: String = GameData.evidence_class(id)
		parts.append("[url=ev:%s][color=#%s]%s[/color][/url]" % [id, GameData.class_hex(cls).trim_prefix("#"), GameData.evidence_title(id)])
	return ", ".join(PackedStringArray(parts))


func _render_detail() -> void:
	if _selected_var == "":
		return
	var c: Dictionary = _candidate(_selected_var, _selected_val)
	if c.is_empty():
		return
	var status: String = c["status"]
	var col: String = UITheme.hex(UITheme.STATUS_COLOR[status])
	var t: String = "[font_size=21][b]%s[/b][/font_size]  [color=#%s]%s[/color]\n" % [c["label"], UITheme.hex(UITheme.DIM), c["detail"]]
	t += "[color=#%s]%s[/color]  [color=#%s](%s)[/color]\n\n" % [col, UITheme.STATUS_WORD[status].to_upper(), UITheme.hex(UITheme.DIM), GameData.var_short(_selected_var)]
	if status == "eliminated":
		t += "[color=#%s]WHY IT'S RULED OUT[/color]\n" % UITheme.hex(UITheme.GOLD)
		var n: int = 0
		for s in c["steps"]:
			n += 1
			t += "%d.  %s\n    [color=#%s]Based on:[/color] %s\n" % [n, s["text"], UITheme.hex(UITheme.DIM), _ev_links(s["evidence"])]
	else:
		match status:
			"open":
				t += "Nothing you have confirmed rules this out. It stays on the board until evidence says otherwise.\n"
			"leaning":
				t += "Not ruled out. Unverified evidence leans toward it, but that is not proof.\n"
			"doubtful":
				t += "Not ruled out. Unverified evidence casts doubt on it, but unverified evidence can't eliminate anyone.\n"
			"contested":
				t += "Not ruled out. Unverified evidence points both ways.\n"
		if not c["leans"].is_empty():
			t += "\n[color=#%s]LEANS TOWARD (unverified)[/color]\n" % UITheme.hex(UITheme.TEAL)
			for l in c["leans"]:
				t += "  -  %s\n    [color=#%s]Based on:[/color] %s\n" % [l["text"], UITheme.hex(UITheme.DIM), _ev_links(l["evidence"])]
		if not c["doubts"].is_empty():
			t += "\n[color=#%s]CASTS DOUBT (unverified)[/color]\n" % UITheme.hex(UITheme.WARN)
			for d in c["doubts"]:
				t += "  -  %s\n    [color=#%s]Based on:[/color] %s\n" % [d["text"], UITheme.hex(UITheme.DIM), _ev_links(d["evidence"])]
	if not c["claims"].is_empty():
		t += "\n[color=#%s]CLAIMS (statements, not facts)[/color]\n" % UITheme.hex(UITheme.INFO)
		for cl in c["claims"]:
			t += "  -  %s  %s\n" % [cl["text"], _ev_links([cl["statement"]])]
	_detail.text = t
	_detail.scroll_to_line(0)
	_update_mark_buttons(c)


func _update_mark_buttons(c: Dictionary) -> void:
	var mark: String = GameState.get_mark(_selected_var, _selected_val)
	_btn_suspect.text = "Clear my suspicion" if mark == "suspect" else "I suspect this"
	_btn_rule.text = "Clear my rule-out" if mark == "ruled_out" else "I rule this out"
	var note: String = "Your own deductions are private notes. They never change what the evidence confirms."
	if mark == "ruled_out" and c["status"] != "eliminated":
		note = "Your rule-out is YOUR deduction. Confirmed evidence has not ruled this out yet."
	elif mark == "suspect" and c["status"] == "eliminated":
		note = "You suspect this, but confirmed evidence has ruled it out. Re-check the sources."
	elif mark == "ruled_out" and c["status"] == "eliminated":
		note = "Your rule-out agrees with the confirmed evidence."
	_mark_note.text = note


func _toggle_mark(mark: String) -> void:
	Sfx.play("click")
	GameState.set_mark(_selected_var, _selected_val, mark)


func _on_meta(meta: Variant) -> void:
	var s: String = str(meta)
	if not s.begins_with("ev:"):
		return
	_show_source(s.trim_prefix("ev:"))


func _show_source(id: String) -> void:
	Sfx.play("click")
	_tabs.current_tab = 0
	var t: String = ""
	if GameData.clues.has(id):
		var c: Dictionary = GameData.clues[id]
		t = "[b]%s[/b]  %s\n%s\n" % [c["name"], UITheme.class_badge(c["class"]), c["summary"]]
		for d in c["details"]:
			t += "  -  %s\n" % d
	elif GameData.statements.has(id):
		var st: Dictionary = GameData.statements[id]
		var status: String = GameState.snapshot.get("statement_status", {}).get(id, "unverified")
		t = "[b]%s[/b]  %s  [color=#%s](%s)[/color]\n[i]\"%s\"[/i]" % [GameData.suspects[st["suspect"]]["name"], UITheme.class_badge("statement"), UITheme.hex(UITheme.DIM), status.replace("_", " "), st["text"]]
	_source.text = t


func _render_log(snap: Dictionary) -> void:
	var t: String = "[color=#%s]EVERYTHING THE EVIDENCE HAS RULED OUT, IN ORDER[/color]\n\n" % UITheme.hex(UITheme.GOLD)
	var ded: Array = snap.get("deductions", [])
	if ded.is_empty():
		t += "[color=#%s]Nothing yet. Confirmed evidence rules options out; unverified evidence and statements never do.[/color]" % UITheme.hex(UITheme.DIM)
	var n: int = 0
	for d in ded:
		n += 1
		t += "%d.  [b]%s: %s[/b]\n    %s\n    [color=#%s]Based on:[/color] %s\n\n" % [n, GameData.var_short(d["variable"]), d["label"], d["reason"], UITheme.hex(UITheme.DIM), _ev_links(d["evidence"])]
	_log.text = t


func _render_conflicts(snap: Dictionary) -> void:
	var t: String = ""
	var xs: Array = snap.get("contradictions", [])
	t += "[color=#%s]CONTRADICTIONS[/color]  [color=#%s](someone's account doesn't fit. A lie isn't proof of guilt.)[/color]\n" % [UITheme.hex(UITheme.WARN), UITheme.hex(UITheme.DIM)]
	if xs.is_empty():
		t += "[color=#%s]None found yet.[/color]\n" % UITheme.hex(UITheme.DIM)
	for x in xs:
		t += "  -  %s\n    [color=#%s]Sources:[/color] %s\n" % [x["text"], UITheme.hex(UITheme.DIM), _ev_links(x["evidence"])]
	t += "\n[color=#%s]CONFLICTING EVIDENCE[/color]  [color=#%s](unverified clue vs confirmed fact)[/color]\n" % [UITheme.hex(UITheme.PURPLE), UITheme.hex(UITheme.DIM)]
	var cs: Array = snap.get("conflicts", [])
	if cs.is_empty():
		t += "[color=#%s]None found yet.[/color]\n" % UITheme.hex(UITheme.DIM)
	for c in cs:
		t += "  -  %s\n    [color=#%s]Sources:[/color] %s\n" % [c["text"], UITheme.hex(UITheme.DIM), _ev_links(c["evidence"])]
	t += "\n[color=#%s]CORROBORATED[/color]\n" % UITheme.hex(UITheme.GOOD)
	var ks: Array = snap.get("corroborations", [])
	if ks.is_empty():
		t += "[color=#%s]No statement has been checked against a record yet.[/color]\n" % UITheme.hex(UITheme.DIM)
	for k in ks:
		t += "  -  %s\n" % k["text"]
	_conflicts.text = t
	_tabs.set_tab_title(2, "Conflicts (%d)" % (xs.size() + cs.size()))
	_tabs.set_tab_title(1, "Log (%d)" % snap.get("deductions", []).size())
	_tabs.set_tab_title(0, "Why")


func _render_footer() -> void:
	var rq: Dictionary = GameState.requirements()
	_stats.text = "Clues %d/%d    Statements %d    Suspects questioned %d/%d" % [rq["clues_have"], GameData.clue_order.size(), GameState.statement_count(), rq["suspects_have"], GameData.suspect_order.size()]
	if rq["met"]:
		_req.text = "You've gathered enough to commit to a preliminary theory. You can keep investigating first. [T]"
		_req.add_theme_color_override("font_color", UITheme.GOOD)
		_submit.disabled = false
		_submit.text = "Submit preliminary theory  [T]"
	else:
		var need_c: int = maxi(0, rq["clues_need"] - rq["clues_have"])
		var need_s: int = maxi(0, rq["suspects_need"] - rq["suspects_have"])
		var bits: Array = []
		if need_c > 0:
			bits.append("%d more clue%s" % [need_c, "" if need_c == 1 else "s"])
		if need_s > 0:
			bits.append("%d more suspect%s questioned" % [need_s, "" if need_s == 1 else "s"])
		_req.text = "To submit a theory you still need: " + " and ".join(PackedStringArray(bits)) + "."
		_req.add_theme_color_override("font_color", UITheme.DIM)
		_submit.disabled = true
		_submit.text = "Submit preliminary theory"
