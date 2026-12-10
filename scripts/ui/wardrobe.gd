class_name Wardrobe
extends CanvasLayer
## The changing hut's wardrobe: you in the mirror (slowly turning), and arrows to flick through
## what you've found for each slot. Locked things show as "???" with how many are left to find.
## "Wear it" (or E / Esc) puts the look on (host-agreed, so everyone sees) and saves it.

signal closed

var run: Node
var player: Player
var look := {}
var _mannequin: ClimberBody
var _names := {}
var _found: Label
var _t := 0.0


func setup(r: Node, p: Player) -> void:
	run = r
	player = p
	look = p.look.duplicate()


func _ready() -> void:
	layer = 20
	player.use_input = false
	player.reset_intent()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var theme := Theme.new()
	theme.default_font_size = 26
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.1, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var row := HBoxContainer.new()
	row.theme = theme
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.add_theme_constant_override("separation", 40)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(row)

	# The mirror: a little 3D world of its own with you in it.
	var box := SubViewportContainer.new()
	box.custom_minimum_size = Vector2(440, 620)
	box.stretch = true
	row.add_child(box)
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
	cam.fov = 32
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.15, -4.0), Vector3(0, 1.0, 0))
	_mannequin = ClimberBody.new(null, player.colour, look)
	vp.add_child(_mannequin)

	var panel := PanelContainer.new()
	row.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	panel.add_child(col)
	var title := Label.new()
	title.text = "Changing Hut"
	title.add_theme_font_size_override("font_size", 44)
	col.add_child(title)
	_found = Label.new()
	col.add_child(_found)
	for slot in Cosmetics.SLOTS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		col.add_child(line)
		var name := Label.new()
		name.text = Cosmetics.SLOT_TITLES[slot]
		name.custom_minimum_size.x = 110
		line.add_child(name)
		var back := Button.new()
		back.text = " < "
		back.pressed.connect(_step.bind(slot, -1))
		line.add_child(back)
		var item := Label.new()
		item.custom_minimum_size.x = 380
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_child(item)
		_names[slot] = item
		var fwd := Button.new()
		fwd.text = " > "
		fwd.pressed.connect(_step.bind(slot, 1))
		line.add_child(fwd)
	var hint := Label.new()
	hint.text = "Find more in presents on the climb."
	hint.modulate = Color(1, 1, 1, 0.7)
	col.add_child(hint)
	var done := Button.new()
	done.text = "Wear it"
	done.pressed.connect(close)
	col.add_child(done)
	_refresh()


## Next / previous thing you own for a slot.
func _step(slot: String, dir: int) -> void:
	var all := Cosmetics.slot_items(slot)
	var mine := all.filter(func(id): return Cosmetics.owns(id))
	var at := mine.find(look[slot])
	look[slot] = mine[posmod(at + dir, mine.size())]
	_mannequin.set_look(look)
	_refresh()


func _refresh() -> void:
	var have := 0
	var total := 0
	for id in Cosmetics.ITEMS:
		total += 1
		if Cosmetics.owns(id):
			have += 1
	_found.text = "Found %d of %d" % [have, total]
	for slot in Cosmetics.SLOTS:
		var locked := Cosmetics.slot_items(slot).filter(func(id): return not Cosmetics.owns(id)).size()
		var extra := "   (+%d ???)" % locked if locked > 0 else ""
		(_names[slot] as Label).text = Cosmetics.title(look[slot]) + extra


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
	run.request_look(look, player)
	player.use_input = true
	player.reset_intent()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
	queue_free()
