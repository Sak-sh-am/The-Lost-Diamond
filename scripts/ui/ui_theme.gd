class_name UITheme
extends RefCounted
## One consistent look for every panel: dark navy surfaces, gold accents.
## Only characters from the default font are used (no emoji/symbol glyphs).

const BG := Color(0.035, 0.045, 0.08, 0.96)
const PANEL := Color(0.075, 0.095, 0.16, 0.98)
const PANEL_LIGHT := Color(0.115, 0.14, 0.23, 1.0)
const PANEL_DARK := Color(0.05, 0.063, 0.11, 1.0)
const BORDER := Color(0.30, 0.37, 0.55, 1.0)
const GOLD := Color(0.96, 0.79, 0.32)
const TEXT := Color(0.90, 0.92, 0.97)
const DIM := Color(0.62, 0.67, 0.78)
const GOOD := Color(0.50, 0.85, 0.62)
const WARN := Color(0.96, 0.76, 0.32)
const BAD := Color(0.96, 0.46, 0.46)
const INFO := Color(0.56, 0.74, 0.95)
const PURPLE := Color(0.76, 0.62, 0.96)
const TEAL := Color(0.38, 0.86, 0.80)

const STATUS_COLOR := {
	"open": Color(0.56, 0.66, 0.86),
	"leaning": Color(0.38, 0.86, 0.80),
	"doubtful": Color(0.96, 0.76, 0.32),
	"contested": Color(0.76, 0.62, 0.96),
	"eliminated": Color(0.88, 0.40, 0.40),
}
const STATUS_BG := {
	"open": Color(0.105, 0.14, 0.24),
	"leaning": Color(0.09, 0.19, 0.22),
	"doubtful": Color(0.21, 0.17, 0.09),
	"contested": Color(0.17, 0.12, 0.25),
	"eliminated": Color(0.07, 0.07, 0.09),
}
const STATUS_WORD := {
	"open": "Possible",
	"leaning": "Possible - leans this way (unverified)",
	"doubtful": "Possible - doubtful (unverified)",
	"contested": "Possible - contested (unverified)",
	"eliminated": "Ruled out (confirmed evidence)",
}


static func hex(c: Color) -> String:
	return c.to_html(false)


static func box(bg: Color, border: Color = BORDER, radius: int = 6, border_w: int = 1, margin: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.7
	sb.content_margin_bottom = margin * 0.7
	return sb


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	# Panels
	t.set_stylebox("panel", "PanelContainer", box(PANEL, BORDER, 8, 1, 14))
	t.set_stylebox("panel", "Panel", box(PANEL, BORDER, 8, 1, 10))
	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font_size("normal_font_size", "RichTextLabel", 16)
	t.set_font_size("bold_font_size", "RichTextLabel", 16)
	# Buttons
	for cls in ["Button", "OptionButton", "CheckBox"]:
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color(1, 1, 1))
		t.set_color("font_pressed_color", cls, GOLD)
		t.set_color("font_focus_color", cls, Color(1, 1, 1))
		t.set_color("font_disabled_color", cls, Color(0.45, 0.48, 0.58))
	t.set_stylebox("normal", "Button", box(PANEL_LIGHT, BORDER, 6, 1, 14))
	t.set_stylebox("hover", "Button", box(Color(0.16, 0.2, 0.32), GOLD, 6, 1, 14))
	t.set_stylebox("pressed", "Button", box(Color(0.2, 0.24, 0.36), GOLD, 6, 2, 14))
	t.set_stylebox("disabled", "Button", box(Color(0.08, 0.09, 0.13), Color(0.2, 0.22, 0.3), 6, 1, 14))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), GOLD, 6, 2, 14))
	t.set_stylebox("normal", "OptionButton", box(PANEL_LIGHT, BORDER, 6, 1, 12))
	t.set_stylebox("hover", "OptionButton", box(Color(0.16, 0.2, 0.32), GOLD, 6, 1, 12))
	t.set_stylebox("pressed", "OptionButton", box(Color(0.2, 0.24, 0.36), GOLD, 6, 2, 12))
	t.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), GOLD, 6, 2, 12))
	t.set_stylebox("normal", "CheckBox", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 0, 6))
	t.set_stylebox("hover", "CheckBox", box(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 4, 0, 6))
	t.set_stylebox("pressed", "CheckBox", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 0, 6))
	t.set_stylebox("focus", "CheckBox", box(Color(0, 0, 0, 0), GOLD, 4, 1, 6))
	# Popup menus (OptionButton drop-downs)
	t.set_stylebox("panel", "PopupMenu", box(PANEL_DARK, BORDER, 6, 1, 6))
	t.set_stylebox("hover", "PopupMenu", box(Color(0.2, 0.25, 0.4), GOLD, 4, 0, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color(1, 1, 1))
	# Lists and tabs
	t.set_stylebox("panel", "ItemList", box(PANEL_DARK, BORDER, 6, 1, 6))
	t.set_stylebox("selected", "ItemList", box(Color(0.2, 0.25, 0.4), GOLD, 4, 1, 4))
	t.set_stylebox("selected_focus", "ItemList", box(Color(0.2, 0.25, 0.4), GOLD, 4, 1, 4))
	t.set_stylebox("cursor", "ItemList", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 0, 4))
	t.set_stylebox("cursor_unfocused", "ItemList", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 0, 4))
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", Color(1, 1, 1))
	t.set_constant("v_separation", "ItemList", 6)
	t.set_stylebox("tab_selected", "TabContainer", box(PANEL_LIGHT, GOLD, 6, 1, 14))
	t.set_stylebox("tab_unselected", "TabContainer", box(PANEL_DARK, BORDER, 6, 1, 14))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.14, 0.17, 0.28), BORDER, 6, 1, 14))
	t.set_stylebox("panel", "TabContainer", box(Color(0.06, 0.075, 0.13), BORDER, 6, 1, 10))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", DIM)
	t.set_color("font_hovered_color", "TabContainer", Color(1, 1, 1))
	# Check boxes: the default icons vanish on a dark theme, so draw our own.
	t.set_icon("unchecked", "CheckBox", _check_icon(false))
	t.set_icon("checked", "CheckBox", _check_icon(true))
	t.set_constant("h_separation", "CheckBox", 10)
	# Separators and scroll bars
	var line := StyleBoxLine.new()
	line.color = Color(0.3, 0.37, 0.55, 0.6)
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_stylebox("separator", "VSeparator", line)
	return t


static func _check_icon(checked: bool) -> ImageTexture:
	var n: int = 20
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var border := Color(0.62, 0.68, 0.84)
	var fill := Color(0.96, 0.79, 0.32) if checked else Color(0.05, 0.06, 0.11)
	for x in n:
		for y in n:
			var edge: bool = x < 2 or y < 2 or x >= n - 2 or y >= n - 2
			var corner: bool = (x < 2 or x >= n - 2) and (y < 2 or y >= n - 2)
			if corner:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				img.set_pixel(x, y, border if edge else fill)
	if checked:
		var tick := Color(0.05, 0.06, 0.11)
		for i in 4:   # short stroke down-right, then long stroke up-right
			for w in 2:
				img.set_pixel(5 + i, 9 + i + w, tick)
		for i in 8:
			for w in 2:
				img.set_pixel(9 + i, 13 - i + w, tick)
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ small widget helpers
static func label(text: String, size: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func rich(size: int = 16, fit: bool = false) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = fit
	r.scroll_active = not fit
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_font_size_override("italics_font_size", size)
	r.selection_enabled = false
	return r


static func button(text: String, size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_ALL
	return b


static func spacer(h: int = 8) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


static func class_badge(cls: String) -> String:
	## BBCode badge such as [FACT] in the evidence-class colour.
	return "[color=#%s]%s[/color]" % [GameData.class_hex(cls).trim_prefix("#"), GameData.class_short(cls)]


static func full_rect(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0


static func make_overlay(dim: float = 0.62) -> Control:
	## A full-screen modal root with a dimmed backdrop that blocks mouse input to the game.
	var root := Control.new()
	full_rect(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	full_rect(bg)
	bg.color = Color(0.01, 0.015, 0.03, dim)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	return root
