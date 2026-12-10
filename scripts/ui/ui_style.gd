class_name UiStyle
extends RefCounted
## Wrong Way Up's look: one place for the palette, fonts and the Theme every screen uses.
##
## Sunny water park, clean and bold. Deep navy ink, sky and pool blues, a sunny yellow for the
## main action, coral for warnings, cream cards. Fredoka (rounded, chunky) for titles and
## buttons, Nunito for everything else (both SIL OFL, assets/fonts/). Buttons are "inflatable":
## a thick darker base that squashes when pressed.

const INK := Color("13233f")          ## text on light, outlines, dark panels
const INK_SOFT := Color("2a3d60")
const MUTED := Color("6b7a90")
const SKY := Color("3eb8f0")
const SKY_DEEP := Color("1f86c2")
const POOL := Color("19c3c9")
const SUN := Color("ffc83d")          ## the main action
const SUN_DEEP := Color("e0941a")
const CORAL := Color("ff5e5b")        ## warnings, low grip, leave
const CORAL_DEEP := Color("c8393a")
const CREAM := Color("fff7e8")        ## cards
const LINE := Color("dfe6ef")
const WHITE := Color.WHITE
const GLASS := Color(0.075, 0.137, 0.247, 0.72)   ## HUD backing: navy, see-through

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


static func body(weight := 700) -> Font:
	return font("nunito", weight)


## A rounded box.
static func box(fill: Color, radius := 16, border := Color.TRANSPARENT, border_w := 0, base := Color.TRANSPARENT,
		base_h := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(radius)
	s.corner_detail = 8
	s.anti_aliasing = true
	if border_w > 0:
		s.border_color = border
		s.set_border_width_all(border_w)
	if base_h > 0:
		# The inflatable base: a thick darker edge underneath.
		s.border_color = base
		s.border_width_bottom = base_h
	return s


static func shadowed(s: StyleBoxFlat, size := 18, alpha := 0.22, offset := Vector2(0, 8)) -> StyleBoxFlat:
	s.shadow_color = Color(INK, alpha)
	s.shadow_size = size
	s.shadow_offset = offset
	return s


static func padded(s: StyleBox, x: float, y: float) -> StyleBox:
	s.content_margin_left = x
	s.content_margin_right = x
	s.content_margin_top = y
	s.content_margin_bottom = y
	return s


## The theme every menu uses (cards are cream; text is ink).
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body(700)
	t.default_font_size = 22
	t.set_color("font_color", "Label", INK)
	# Buttons: sunny and inflatable (see button_kind for the others).
	_button_styles(t, "Button", SUN, SUN_DEEP, INK)
	t.set_font("font", "Button", display(600))
	t.set_font_size("font_size", "Button", 26)
	# Inputs.
	var field := padded(box(WHITE, 12, LINE, 2), 14, 10)
	var focus := padded(box(WHITE, 12, SKY, 3), 14, 10)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_stylebox("read_only", "LineEdit", padded(box(Color("f1f4f8"), 12, LINE, 2), 14, 10))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", SKY_DEEP)
	t.set_color("selection_color", "LineEdit", Color(SKY, 0.35))
	t.set_font_size("font_size", "LineEdit", 22)
	# Panels: cream cards with a soft shadow.
	t.set_stylebox("panel", "PanelContainer", padded(shadowed(box(CREAM, 24)), 28, 24))
	t.set_stylebox("panel", "Panel", shadowed(box(CREAM, 24)))
	# Tooltips.
	t.set_stylebox("panel", "TooltipPanel", padded(box(INK, 10), 10, 6))
	t.set_color("font_color", "TooltipLabel", WHITE)
	# Scroll bars: slim.
	t.set_stylebox("scroll", "VScrollBar", box(Color(INK, 0.06), 6))
	t.set_stylebox("grabber", "VScrollBar", box(Color(INK, 0.25), 6))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(INK, 0.4), 6))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(Color(INK, 0.5), 6))
	_theme = t
	return t


static func _button_styles(t: Theme, type: String, fill: Color, base: Color, text: Color) -> void:
	var normal := padded(box(fill, 16, Color.TRANSPARENT, 0, base, 6), 24, 10)
	var hover := padded(box(fill.lightened(0.12), 16, Color.TRANSPARENT, 0, base, 6), 24, 10)
	var pressed := padded(box(fill.darkened(0.05), 16, Color.TRANSPARENT, 0, base, 2), 24, 10)
	pressed.content_margin_top += 4       # squashes down
	var disabled := padded(box(Color("e6eaf0"), 16, Color.TRANSPARENT, 0, Color("c7cfda"), 6), 24, 10)
	var focus := box(Color.TRANSPARENT, 18, Color(WHITE, 0.9), 3)
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, pressed)
	t.set_stylebox("hover_pressed", type, pressed)
	t.set_stylebox("disabled", type, disabled)
	t.set_stylebox("focus", type, focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(state, type, text)
	t.set_color("font_disabled_color", type, Color("9aa6b6"))


## A button: "primary" (sun), "secondary" (white), "danger" (coral), "ghost" (flat), "sky".
static func button(text: String, kind := "primary", size := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var colours := {"primary": [SUN, SUN_DEEP, INK], "secondary": [WHITE, Color("c9d4e2"), INK],
		"danger": [CORAL, CORAL_DEEP, WHITE], "sky": [SKY, SKY_DEEP, WHITE], "ghost": [Color(WHITE, 0.0), Color(WHITE, 0.0), INK]}
	if kind != "primary":
		var c: Array = colours.get(kind, colours.secondary)
		var t := Theme.new()
		_button_styles(t, "Button", c[0], c[1], c[2])
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(state, t.get_stylebox(state, "Button"))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, c[2])
		if kind == "ghost":
			b.add_theme_color_override("font_hover_color", SKY_DEEP)
	return b


## A label in a font, size and colour.
static func label(text: String, size := 22, colour := INK, display_font := false, weight := 700) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display(weight) if display_font else body(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


## A HUD label: white with a soft dark outline, readable over a bright sky or a white slide.
static func hud_label(text: String, size := 22, display_font := false, weight := 800) -> Label:
	var l := label(text, size, WHITE, display_font, weight)
	l.add_theme_color_override("font_outline_color", Color(INK, 0.55))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_shadow_color", Color(INK, 0.35))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


## A see-through navy pill for the HUD.
static func glass(radius := 18, px := 16.0, py := 8.0) -> StyleBoxFlat:
	return padded(box(GLASS, radius), px, py) as StyleBoxFlat


## BBCode for a key cap ("E", "Space"), for RichTextLabels.
static func key(name: String) -> String:
	return "[bgcolor=#ffffff][color=#13233f][b] %s [/b][/color][/bgcolor]" % name


## Turn "[E] Grab ridge · Space pull up" style prompts into key caps.
static func keycaps(text: String) -> String:
	var out := text
	for k in ["[E]", "[Space]", "[Q]", "[F]", "[C]", "[R]", "[Shift]", "[Esc]", "[LMB]", "[RMB]", "[A/D]", "[F1]"]:
		out = out.replace(k, key(k.trim_prefix("[").trim_suffix("]")))
	return out
