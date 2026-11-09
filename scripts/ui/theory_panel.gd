class_name TheoryPanel
extends Control
## The preliminary-theory form. The player picks a culprit, time, route (and optionally the
## card user) and ticks the evidence they rely on. The Python engine answers with one of:
##   incomplete / contradicted / doubtful / consistent
## It never says "correct" and never reveals the solution. Level 1 can be finished with a
## theory that is not contradicted by confirmed evidence (a "consistent" theory is not proven).

signal closed
signal finish_requested(theory: Dictionary)

var is_open: bool = false

var _options: Dictionary = {}
var _evidence_box: VBoxContainer
var _checks: Dictionary = {}
var _result: RichTextLabel
var _check_btn: Button
var _finish_btn: Button
var _last_theory: Dictionary = {}
var _last_ok: bool = false
var _busy: bool = false


func _ready() -> void:
	UITheme.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	UITheme.full_rect(dim)
	dim.color = Color(0.01, 0.015, 0.03, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var margin := MarginContainer.new()
	UITheme.full_rect(margin)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 70)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.GOLD, 10, 2, 18))
	margin.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	var head := HBoxContainer.new()
	root.add_child(head)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 0)
	head.add_child(tv)
	tv.add_child(UITheme.label("PRELIMINARY THEORY", 24, UITheme.GOLD))
	tv.add_child(UITheme.label("Commit to what you believe so far. It does not have to be proven, but it must not contradict what you have confirmed.", 14, UITheme.DIM))
	var back := UITheme.button("Back  [Esc]", 15)
	back.pressed.connect(close)
	head.add_child(back)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)

	# ---- left: choices and evidence
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(430, 0)
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	for v in GameData.var_order:
		left.add_child(UITheme.label(GameData.var_question(v) + ("  (optional)" if v == "access_card_user" else ""), 14, UITheme.GOLD))
		var ob := OptionButton.new()
		ob.add_theme_font_size_override("font_size", 15)
		ob.add_item("(choose...)" if v != "access_card_user" else "(not sure / skip)", 0)
		var i: int = 1
		for d in GameData.variables[v]["domain"]:
			ob.add_item(d["label"] + ("   -   " + d["detail"] if d.get("detail", "") != "" else ""), i)
			ob.set_item_metadata(i, d["id"])
			i += 1
		ob.item_selected.connect(func(_idx: int) -> void: _reset_result())
		left.add_child(ob)
		_options[v] = ob
	left.add_child(UITheme.spacer(4))
	left.add_child(UITheme.label("Evidence supporting your theory", 14, UITheme.GOLD))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var scp := PanelContainer.new()
	scp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scp.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_DARK, UITheme.BORDER, 6, 1, 6))
	scp.add_child(sc)
	left.add_child(scp)
	_evidence_box = VBoxContainer.new()
	_evidence_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_evidence_box)

	# ---- right: feedback
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	right.add_child(UITheme.label("Feedback from the evidence", 14, UITheme.GOLD))
	var rp := PanelContainer.new()
	rp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rp.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_DARK, UITheme.BORDER, 6, 1, 12))
	_result = UITheme.rich(15)
	rp.add_child(_result)
	right.add_child(rp)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	right.add_child(buttons)
	_check_btn = UITheme.button("Check my theory against the evidence", 16)
	_check_btn.pressed.connect(_on_check)
	buttons.add_child(_check_btn)
	_finish_btn = UITheme.button("Lock in theory and finish Level 1", 16)
	_finish_btn.add_theme_color_override("font_color", UITheme.GOOD)
	_finish_btn.disabled = true
	_finish_btn.pressed.connect(_on_finish)
	buttons.add_child(_finish_btn)


func open() -> void:
	is_open = true
	visible = true
	Sfx.play("open")
	_build_evidence_list()
	_restore_previous()
	_reset_result()
	_result.text = "[color=#%s]Choose a culprit, a time and a route, tick the evidence you rely on, then check your theory.\n\nThe check tells you whether your theory is [b]consistent[/b] with what you have discovered. It will not tell you who is right.[/color]" % UITheme.hex(UITheme.DIM)


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	Sfx.play("close")
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("pause") and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()


func _build_evidence_list() -> void:
	for c in _evidence_box.get_children():
		c.queue_free()
	_checks.clear()
	for id in GameState.discovered:
		var cb := CheckBox.new()
		var cls: String = GameData.evidence_class(id)
		cb.text = "[%s]  %s" % [GameData.class_short(cls), GameData.evidence_title(id)]
		cb.add_theme_font_size_override("font_size", 14)
		cb.add_theme_color_override("font_color", GameData.class_color(cls))
		cb.toggled.connect(func(_on: bool) -> void: _reset_result())
		_evidence_box.add_child(cb)
		_checks[id] = cb


func _restore_previous() -> void:
	var t: Dictionary = GameState.theory
	for v in _options:
		var ob: OptionButton = _options[v]
		ob.select(0)
		if t.has(v):
			for i in range(1, ob.item_count):
				if ob.get_item_metadata(i) == t[v]:
					ob.select(i)
	for id in t.get("evidence", []):
		if _checks.has(id):
			_checks[id].button_pressed = true


func _current_theory() -> Dictionary:
	var t: Dictionary = {}
	for v in _options:
		var ob: OptionButton = _options[v]
		var idx: int = ob.selected
		if idx > 0:
			t[v] = str(ob.get_item_metadata(idx))
	var ev: Array = []
	for id in _checks:
		if _checks[id].button_pressed:
			ev.append(id)
	t["evidence"] = ev
	return t


func _reset_result() -> void:
	_last_ok = false
	if _finish_btn != null:
		_finish_btn.disabled = true


func _on_check() -> void:
	if _busy:
		return
	_busy = true
	Sfx.play("click")
	var theory: Dictionary = _current_theory()
	_result.text = "[color=#%s]Checking...[/color]" % UITheme.hex(UITheme.DIM)
	var resp: Dictionary = await CSPBridge.call_engine("check_theory", {"theory": theory})
	_busy = false
	if not resp.get("ok", false):
		_result.text = "[color=#%s]%s[/color]" % [UITheme.hex(UITheme.BAD), str(resp.get("error", {}).get("message", "The engine did not answer."))]
		Sfx.play("error")
		return
	var d: Dictionary = resp["data"]
	_last_theory = theory
	_last_ok = bool(d.get("can_finish", false))
	_finish_btn.disabled = not _last_ok
	_result.text = _format_feedback(d)
	Sfx.play("deduce" if _last_ok else "error", -6.0)


func _format_feedback(d: Dictionary) -> String:
	var status: String = d["status"]
	var color: Color = {"consistent": UITheme.GOOD, "doubtful": UITheme.WARN, "contradicted": UITheme.BAD, "incomplete": UITheme.DIM}[status]
	var t: String = "[font_size=19][color=#%s][b]%s[/b][/color][/font_size]\n" % [UITheme.hex(color), d["headline"]]
	for p in d.get("problems", []):
		t += "\n[color=#%s]PROBLEM[/color]  %s\n    [color=#%s]See:[/color] %s" % [UITheme.hex(UITheme.BAD), p["text"], UITheme.hex(UITheme.DIM), _titles(p["evidence"])]
	for x in d.get("doubts", []):
		t += "\n[color=#%s]DOUBT[/color]  %s" % [UITheme.hex(UITheme.WARN), x["text"]]
	for s in d.get("supports", []):
		t += "\n[color=#%s]SUPPORT (unverified)[/color]  %s" % [UITheme.hex(UITheme.TEAL), s["text"]]
	var review: Array = d.get("evidence_review", [])
	if not review.is_empty():
		t += "\n\n[color=#%s]YOUR CHOSEN EVIDENCE[/color]" % UITheme.hex(UITheme.GOLD)
		var words: Dictionary = {"supports": "supports", "doubts": "casts doubt", "points_elsewhere": "points elsewhere", "bears_on": "consistent", "claim": "a claim only", "not_relevant": "not relevant here", "not_discovered": "not discovered"}
		for r in review:
			t += "\n  -  %s  [color=#%s](%s)[/color]" % [r["title"], UITheme.hex(UITheme.DIM), words.get(r["relevance"], r["relevance"])]
	var alts: Dictionary = d.get("open_alternatives", {})
	if status != "incomplete" and not alts.is_empty():
		t += "\n\n[color=#%s]STILL OPEN ON YOUR BOARD (other possibilities)[/color]" % UITheme.hex(UITheme.GOLD)
		for v in alts:
			t += "\n  -  %s: %s" % [GameData.var_short(v), ", ".join(PackedStringArray(alts[v]))]
	if status == "consistent" or status == "doubtful":
		t += "\n\n[color=#%s]You can lock this in to finish Level 1. Level 2 will test it with new evidence.[/color]" % UITheme.hex(UITheme.GOOD)
	elif status == "contradicted":
		t += "\n\n[color=#%s]Revise your choices, or look again at the sources above. You can't finish with a contradicted theory.[/color]" % UITheme.hex(UITheme.DIM)
	return t


func _titles(ids: Array) -> String:
	var out: Array = []
	for id in ids:
		out.append(GameData.evidence_title(id))
	return ", ".join(PackedStringArray(out))


func _on_finish() -> void:
	if not _last_ok:
		return
	Sfx.play("success")
	finish_requested.emit(_last_theory)
