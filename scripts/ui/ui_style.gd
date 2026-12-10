class_name UiStyle
extends RefCounted
## Wrong Way Up's look ("Pool Rules", docs/design.md): one place for the palette, fonts, the
## Theme every menu uses and the pieces the HUD is built from.
##
## Flat and solid. Menus are cream panels with flat colour-block buttons; the HUD and the name
## plates are solid dark ink chips with cream text and sun-yellow key caps, readable on white
## walls, yellow stripes and sky alike. No outlines, no bevels, nothing see-through. A button
## shows its state by colour (hover = ink), keyboard / pad focus is a sky-blue ring. Fredoka for
## titles and buttons, Nunito ExtraBold for reading (both SIL OFL, assets/fonts/). Colours carry
## meaning: sun = go / good news, coral = danger, sky = you, pool = teammates.

const INK := Color("13233f")          ## text, HUD chips, key caps
const INK_SOFT := Color("24385c")     ## pressed / hover on ink
const MUTED := Color("5d6b80")        ## secondary text on cream
const DIM := Color("9fb0c8")          ## secondary text on ink
const SKY := Color("3eb8f0")
const POOL := Color("19c3c9")
const SUN := Color("ffc83d")          ## the main action
const CORAL := Color("ff5e5b")        ## warnings, low grip, leave
const CORAL_TEXT := Color("d8403d")   ## coral dark enough to read on cream
const CREAM := Color("fff7e8")        ## panels
const SOFT := Color("efe6d3")         ## buttons on a cream panel
const TRACK := Color(1, 1, 1, 0.16)   ## empty part of a bar on ink
const WHITE := Color.WHITE

const FONT_DIR := "res://assets/fonts/"

static var _fonts := {}
static var _theme: Theme


## Fredoka (display) or Nunito (body) at a weight.
static func font(family: String, weight: int) -> Font:
	var key := "%s-%d" % [family, weight]
	if not _fonts.has(key):
		var path := FONT_DIR + "%s-latin-%d-normal.woff2" % [family, weight]
		_fonts[key] = load(path) as Font if ResourceLoader.exists(path) else ThemeDB.fallback_font
	return _fonts[key]


static func display(weight := 700) -> Font:
	return font("fredoka", weight)


static func body(weight := 800) -> Font:
	return font("nunito", weight)


## A flat rounded box.
static func box(fill: Color, radius := 16, px := 0.0, py := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(radius)
	s.corner_detail = 8
	s.anti_aliasing = true
	s.content_margin_left = px
	s.content_margin_right = px
	s.content_margin_top = py
	s.content_margin_bottom = py
	return s


## The keyboard / pad focus ring: sky blue, just outside the button.
static func focus_ring(radius := 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.set_corner_radius_all(radius + 6)
	s.corner_detail = 8
	s.border_color = SKY
	s.set_border_width_all(4)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		s.set_expand_margin(side, 7)
	return s


## A HUD chip: solid ink.
static func chip(px := 16.0, py := 12.0, radius := 16) -> StyleBoxFlat:
	return box(INK, radius, px, py)


## The theme every menu uses (cream panels, ink text, flat buttons).
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body(800)
	t.default_font_size = 20
	t.set_color("font_color", "Label", INK)
	_button_styles(t, "Button", SOFT, INK)
	t.set_font("font", "Button", display(600))
	t.set_font_size("font_size", "Button", 24)
	# Inputs: white, a hairline only to show where the field is.
	var field := box(WHITE, 12, 14, 10)
	field.border_color = Color("e6dcc7")
	field.set_border_width_all(2)
	var focus := field.duplicate() as StyleBoxFlat
	focus.border_color = SKY
	focus.set_border_width_all(3)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_stylebox("read_only", "LineEdit", box(SOFT, 12, 14, 10))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_uneditable_color", "LineEdit", MUTED)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("selection_color", "LineEdit", Color(SKY, 0.35))
	t.set_font("font", "LineEdit", display(600))
	t.set_font_size("font_size", "LineEdit", 22)
	t.set_stylebox("panel", "PanelContainer", box(CREAM, 22, 28, 26))
	t.set_stylebox("panel", "Panel", box(CREAM, 22))
	t.set_stylebox("panel", "TooltipPanel", box(INK, 10, 10, 6))
	t.set_color("font_color", "TooltipLabel", CREAM)
	t.set_stylebox("scroll", "VScrollBar", box(Color(INK, 0.06), 6))
	t.set_stylebox("grabber", "VScrollBar", box(Color(INK, 0.25), 6))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(INK, 0.4), 6))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(Color(INK, 0.5), 6))
	_theme = t
	return t


## Flat buttons: `fill` normally, ink when hovered or pressed, a sky ring when focused.
static func _button_styles(t: Theme, type: String, fill: Color, text: Color, hover_text := CREAM) -> void:
	var hover_fill := INK if fill != INK else INK_SOFT
	t.set_stylebox("normal", type, box(fill, 16, 22, 12))
	t.set_stylebox("hover", type, box(hover_fill, 16, 22, 12))
	t.set_stylebox("pressed", type, box(INK_SOFT, 16, 22, 12))
	t.set_stylebox("hover_pressed", type, box(INK_SOFT, 16, 22, 12))
	t.set_stylebox("disabled", type, box(Color(fill, 0.45), 16, 22, 12))
	t.set_stylebox("focus", type, focus_ring())
	t.set_color("font_color", type, text)
	t.set_color("font_focus_color", type, text)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, type, hover_text)
	t.set_color("font_disabled_color", type, Color(INK, 0.35))


## A button. Kinds: "primary" (sun, the one main action), "soft" (on a cream panel),
## "cream" (on the 3D world), "dark" (ink), "danger" (soft, coral text).
static func button(text: String, kind := "soft", size := 24, arrow := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var c: Array = {"primary": [SUN, INK], "soft": [SOFT, INK], "cream": [CREAM, INK], "dark": [INK, CREAM],
		"danger": [SOFT, CORAL_TEXT]}.get(kind, [SOFT, INK])
	var t := Theme.new()
	_button_styles(t, "Button", c[0], c[1])
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, t.get_stylebox(state, "Button"))
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_disabled_color"]:
		b.add_theme_color_override(state, t.get_color(state, "Button"))
	b.add_theme_font_override("font", display(600))
	if arrow:
		var a := Arrow.new()
		a.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		a.offset_left = -46
		a.offset_right = -20
		a.offset_top = -13
		a.offset_bottom = 13
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(a)
	return b


## A label in a font, size and colour.
static func label(text: String, size := 20, colour := INK, display_font := false, weight := 800) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display(700 if weight >= 700 else 600) if display_font else body(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


## A font with extra space between letters (for small capitals).
static func spaced(f: Font, px: int) -> FontVariation:
	var key := "%s+%d" % [f.resource_path, px]
	if not _fonts.has(key):
		var v := FontVariation.new()
		v.base_font = f
		v.spacing_glyph = px
		_fonts[key] = v
	return _fonts[key]


## Small spaced capitals ("ZONE 2 OF 5").
static func caps(text: String, colour := MUTED, size := 13) -> Label:
	var l := label(text.to_upper(), size, colour)
	l.add_theme_font_override("font", spaced(body(800), maxi(1, size / 6)))
	return l


## A key cap: sun on ink (the HUD) or ink on cream (menus).
static func key_cap(name: String, on_dark := true, size := 17) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(SUN if on_dark else INK, 9, 8, 2))
	var l := label(name, size, INK if on_dark else CREAM, true, 700)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 18
	p.add_child(l)
	return p


## A HUD prompt chip: key cap + words. `key` may be "" for words alone.
static func prompt(key: String, text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", chip(10 if key != "" else 18, 9, 14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	if key != "":
		row.add_child(key_cap(key))
	var l := label(text, 20, CREAM)
	row.add_child(l)
	if key != "":
		var pad := Control.new()
		pad.custom_minimum_size.x = 6
		row.add_child(pad)
	return p


## A colour square (a player's colour).
static func dot(colour: Color, size := 14.0) -> Panel:
	var d := Panel.new()
	d.custom_minimum_size = Vector2(size, size)
	d.add_theme_stylebox_override("panel", box(colour, 4))
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return d


## The four-colour brand stripe (sky, pool, sun, coral).
static func stripe(height := 10.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.custom_minimum_size.y = height
	for c in [SKY, POOL, SUN, CORAL]:
		var r := ColorRect.new()
		r.color = c
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(r)
	return row


## A right-pointing arrow in the button's current text colour.
class Arrow extends Control:
	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var b := get_parent() as Button
		var c := UiStyle.INK
		if b:
			var hot := b.is_hovered() or b.button_pressed or b.get_draw_mode() == BaseButton.DRAW_PRESSED
			c = b.get_theme_color("font_hover_color" if hot else "font_color")
		var h := size.y * 0.5
		var w := size.x
		draw_polyline(PackedVector2Array([Vector2(w * 0.15, h), Vector2(w * 0.85, h)]), c, 3.4, true)
		draw_polyline(PackedVector2Array([Vector2(w * 0.55, h - 7), Vector2(w * 0.85, h), Vector2(w * 0.55, h + 7)]), c, 3.4, true)
