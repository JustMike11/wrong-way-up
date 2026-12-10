class_name Wardrobe
extends CanvasLayer
## The changing hut's wardrobe, laid out like Ferrymen's (its WardrobeMenu, ported): a panel
## down the left with ◀ name ▶ pickers and colour swatches, and you in the mirror on the right
## (slowly turning). Pick what you've found (outfit, hat, eyewear, armbands; locked ones show
## as ??? with how many are left), and who you are: hair, eyes, mouth, skin, hair colour, and
## colours for each part of what you're wearing. Every change shows at once in the mirror;
## Done (or E / Esc) puts it on (host-agreed, so everyone sees) and saves it.

signal closed

const SWATCH := Vector2(30, 30)

var run: Node                ## null in the menu
var player: Player           ## null in the menu
var colour := UiStyle.SKY
var look := {}
var _mannequin: ClimberBody
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _t := 0.0


func setup(r: Node, p: Player) -> void:
	run = r
	player = p
	colour = p.colour
	look = Cosmetics.clean(p.look)


## From the menu: no run, no climber; Done just saves the look.
func setup_menu(c: Color, l: Dictionary) -> void:
	colour = c
	look = Cosmetics.clean(l)


func _ready() -> void:
	layer = 20
	if player:
		player.use_input = false
		player.reset_intent()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var theme := UiStyle.theme()
	var dim := ColorRect.new()
	dim.color = Color(UiStyle.INK, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	# You in the mirror: a little 3D world of its own, on the right.
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	box.offset_left = -560
	box.offset_right = -40
	box.offset_top = 40
	box.offset_bottom = -40
	add_child(box)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	box.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.6
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.5, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.2, -4.2), Vector3(0, 1.05, 0))
	_mannequin = ClimberBody.new(null, colour, look)
	vp.add_child(_mannequin)

	# The menu, down the left.
	var panel := PanelContainer.new()
	panel.theme = theme
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 24
	panel.offset_top = 24
	panel.offset_bottom = -24
	panel.custom_minimum_size.x = 560
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.CREAM, 22, 24, 22))
	add_child(panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	_scroll.add_child(_rows)
	_rebuild()


# --- Choosing -----------------------------------------------------------------------

func set_value(value: Variant, key: String) -> void:
	look[key] = value
	_changed()


## A part's colour ("outfit:Vest"); null puts it back as it comes.
func set_colour(colour: Variant, key: String) -> void:
	if colour == null:
		look.colours.erase(key)
	else:
		look.colours[key] = colour
	_changed()


func randomise() -> void:
	look = Cosmetics.anything()
	_changed()


func _changed() -> void:
	look = Cosmetics.clean(look)
	_mannequin.set_look(look)
	var scrolled := _scroll.scroll_vertical
	_rebuild()
	_scroll.set_deferred("scroll_vertical", scrolled)


func _rebuild() -> void:
	for child in _rows.get_children():
		child.queue_free()
	_rows.add_child(UiStyle.stripe(8))
	_rows.add_child(UiStyle.label("Changing Hut", 40, UiStyle.INK, true))
	var found := UiStyle.label("Found %d of %d · more in presents on the climb" % [Cosmetics.unlocked().size(),
		Cosmetics.ITEMS.size()], 15, UiStyle.MUTED, false, 700)
	_rows.add_child(found)
	for slot in Cosmetics.SLOTS:
		var all := Cosmetics.slot_items(slot)
		var mine := all.filter(func(id): return Cosmetics.owns(id))
		var locked := all.size() - mine.size()
		_picker(Cosmetics.SLOT_TITLES[slot], mine, mine.map(func(id): return Cosmetics.title(id)), look[slot],
			set_value.bind(slot), "   +%d ???" % locked if locked > 0 else "")
	var hair := Cosmetics.HAIR.keys()
	_picker("Hair", hair, hair.map(func(h): return Cosmetics.HAIR[h].title), look.hair, set_value.bind("hair"))
	_picker("Eyes", FacePainter.EYES, FacePainter.EYES.map(func(e): return e.capitalize()), look.eyes,
		set_value.bind("eyes"))
	_picker("Mouth", FacePainter.MOUTHS, FacePainter.MOUTHS.map(func(m): return m.capitalize()), look.mouth,
		set_value.bind("mouth"))
	_swatches("Skin", Cosmetics.SKINS, look.skin, false, set_value.bind("skin"))
	if look.hair != "":
		_swatches("Hair colour", Cosmetics.HAIR_COLOURS, look.hair_colour, false, set_value.bind("hair_colour"))
	for key in Cosmetics.part_keys(look):
		var slot_part := key.split(":")
		var label := "%s: %s" % [Cosmetics.title(look[slot_part[0]]), slot_part[1].to_lower()]
		_swatches(label, Cosmetics.CLOTHES, look.colours.get(key, Color.TRANSPARENT), true, set_colour.bind(key))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	_rows.add_child(buttons)
	for entry in [["Randomise", randomise, "soft"], ["Done", close, "primary"]]:
		var b := UiStyle.button(entry[0], entry[2], 22)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size.x = 170
		b.pressed.connect(entry[1])
		buttons.add_child(b)


## ◀ name ▶, stepping through `ids` (shown as `names`).
func _picker(label: String, ids: Array, names: Array, current: Variant, choose: Callable, extra := "") -> void:
	var row := HBoxContainer.new()
	_rows.add_child(row)
	var title := UiStyle.label(label, 17, UiStyle.INK)
	title.custom_minimum_size.x = 120.0
	row.add_child(title)
	var at := maxi(ids.find(current), 0)
	var back := _arrow_button("◀")
	back.pressed.connect(func(): choose.call(ids[(at - 1 + ids.size()) % ids.size()]))
	row.add_child(back)
	var value := UiStyle.label(String(names[at]) + extra, 19, UiStyle.INK, true, 600)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	var on := _arrow_button("▶")
	on.pressed.connect(func(): choose.call(ids[(at + 1) % ids.size()]))
	row.add_child(on)


## A row of colour swatches, the current one outlined. For a part (`own`), the first swatch is
## "as it comes" (no colour of your own).
func _swatches(label: String, colours: Array, current: Color, own: bool, choose: Callable) -> void:
	_rows.add_child(UiStyle.caps(label, UiStyle.MUTED, 12))
	var flow := HFlowContainer.new()
	_rows.add_child(flow)
	var options: Array = colours.duplicate()
	if own:
		options.push_front(null)
	for colour in options:
		var swatch := Button.new()
		swatch.custom_minimum_size = SWATCH
		var style := StyleBoxFlat.new()
		style.bg_color = colour if colour != null else UiStyle.SOFT
		style.set_corner_radius_all(7)
		var on: bool = (colour == null and current == Color.TRANSPARENT) \
			or (colour != null and (colour as Color).is_equal_approx(current))
		if on:
			style.set_border_width_all(3)
			style.border_color = UiStyle.INK
		for state in ["normal", "hover", "pressed", "focus"]:
			swatch.add_theme_stylebox_override(state, style)
		if colour == null:
			swatch.text = "—"
			swatch.tooltip_text = "As it comes"
		swatch.pressed.connect(func(): choose.call(colour))
		flow.add_child(swatch)


func _process(delta: float) -> void:
	_t += delta
	_mannequin.rotation.y = sin(_t * 0.6) * 0.9   # facing you, turning side to side
	_mannequin.pose(0, delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("grab"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	Cosmetics.save_look(look)
	if player:
		run.request_look(look, player)
		player.use_input = true
		player.reset_intent()
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
	queue_free()


## (The selftest's way in: the next / previous thing you own in a slot.)
func _step(slot: String, dir: int) -> void:
	var mine := Cosmetics.slot_items(slot).filter(func(id): return Cosmetics.owns(id))
	set_value(mine[posmod(mine.find(look[slot]) + dir, mine.size())], slot)


func _arrow_button(text: String) -> Button:
	var b := UiStyle.button(text, "dark", 15)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(38, 38)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var st := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		st.set_content_margin_all(0)
		st.set_corner_radius_all(10)
		b.add_theme_stylebox_override(state, st)
	return b
