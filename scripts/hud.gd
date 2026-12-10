extends CanvasLayer
## The in-game HUD ("Pool Rules", docs/design.md): solid ink chips, readable on any background.
##   top left    where you are: zone, time, height as a pool depth marker, a bar with camp flags
##   top centre  announcements (a sun-yellow banner)
##   top right   your teammates: colour, name, height, and a tag only when something's up
##   bottom      what you can do now (key cap prompts), grip, what you're holding
##   over heads  name plates (drawn here, so they stay the same size on screen)
## Esc opens the pause panel (the climb carries on), with the controls.

const CONTROLS := [["W A S D", "Move"], ["Mouse", "Look"], ["Space", "Jump · pull up"], ["E", "Grab · lift a mate or a ball"],
	["Shift", "Scramble up steep bits"], ["R", "Throw what you're holding"], ["Q", "Brace (a mate can jump off you)"],
	["F", "Dive"], ["C", "Slide down"], ["Esc", "This menu"]]
const PLATE_RANGE := 140.0      ## metres: name plates further than this are hidden

var run: Run
var _zone: Label
var _time: Label
var _title: Label
var _depth: Label
var _bar: ProgressFlags
var _next: Label
var _team: VBoxContainer
var _rows := {}                 ## peer -> {chip, tag, tag_label, height}
var _sync: Label
var _prompts: HBoxContainer
var _prompt_key := ""
var _grip: GripBar
var _grip_pct: Label
var _held: PanelContainer
var _held_icon: HeldIcon
var _held_name: Label
var _banner: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_time := 0.0
var _plates: NamePlates
var _pause: Control
var _hint_time := 25.0
var _hint: PanelContainer


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiStyle.theme()
	add_child(root)

	_plates = NamePlates.new()
	_plates.run = run
	_plates.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_plates)

	# Where you are.
	var where := _chip(root, 16, 14)
	where.position = Vector2(28, 24)
	where.custom_minimum_size.x = 380
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	where.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_zone = UiStyle.caps("", UiStyle.SUN)
	_zone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_zone)
	_time = UiStyle.caps("", UiStyle.DIM)
	head.add_child(_time)
	_title = UiStyle.label("", 30, UiStyle.CREAM, true)
	col.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	var tile := DepthTile.new()
	row.add_child(tile)
	_depth = tile.number
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)
	_bar = ProgressFlags.new()
	right.add_child(_bar)
	_next = UiStyle.label("", 14, UiStyle.DIM)
	right.add_child(_next)

	# Announcements.
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.SUN, 16, 18, 12))
	root.add_child(_banner)
	pin(_banner, Control.PRESET_CENTER_TOP, 0, 24)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 14)
	_banner.add_child(brow)
	brow.add_child(FlagIcon.new())
	var btxt := VBoxContainer.new()
	btxt.add_theme_constant_override("separation", 0)
	brow.add_child(btxt)
	_banner_title = UiStyle.label("", 28, UiStyle.INK, true)
	btxt.add_child(_banner_title)
	_banner_sub = UiStyle.label("", 15, UiStyle.INK)
	btxt.add_child(_banner_sub)
	_banner.visible = false
	run.announce.connect(_announce)

	# The team.
	_team = VBoxContainer.new()
	_team.add_theme_constant_override("separation", 6)
	_team.custom_minimum_size.x = 260
	root.add_child(_team)
	pin(_team, Control.PRESET_TOP_RIGHT, 28, 24)
	_sync = UiStyle.label("", 13, UiStyle.CREAM)
	_sync.add_theme_color_override("font_outline_color", UiStyle.INK)
	_sync.add_theme_constant_override("outline_size", 5)

	# The crosshair.
	var dot := Crosshair.new()
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dot)

	# What you can do now.
	_prompts = HBoxContainer.new()
	_prompts.add_theme_constant_override("separation", 12)
	_prompts.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(_prompts)
	pin(_prompts, Control.PRESET_CENTER_BOTTOM, 0, 150)

	# Grip.
	var grip := _chip(root, 16, 12)
	grip.custom_minimum_size.x = 300
	pin(grip, Control.PRESET_BOTTOM_LEFT, 28, 24)
	var gcol := VBoxContainer.new()
	gcol.add_theme_constant_override("separation", 8)
	grip.add_child(gcol)
	var ghead := HBoxContainer.new()
	gcol.add_child(ghead)
	var gl := UiStyle.caps("Grip", UiStyle.CREAM)
	gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ghead.add_child(gl)
	_grip_pct = UiStyle.label("", 14, UiStyle.DIM)
	ghead.add_child(_grip_pct)
	_grip = GripBar.new()
	gcol.add_child(_grip)

	# What you're holding.
	_held = _chip(root, 8, 8)
	pin(_held, Control.PRESET_BOTTOM_RIGHT, 28, 24)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	_held.add_child(hrow)
	_held_icon = HeldIcon.new()
	hrow.add_child(_held_icon)
	var htxt := VBoxContainer.new()
	htxt.add_theme_constant_override("separation", 2)
	htxt.alignment = BoxContainer.ALIGNMENT_CENTER
	hrow.add_child(htxt)
	_held_name = UiStyle.label("", 16, UiStyle.CREAM)
	htxt.add_child(_held_name)
	var hkeys := HBoxContainer.new()
	hkeys.add_theme_constant_override("separation", 6)
	htxt.add_child(hkeys)
	hkeys.add_child(UiStyle.key_cap("R", true, 13))
	hkeys.add_child(UiStyle.label("throw", 13, UiStyle.DIM))
	hkeys.add_child(UiStyle.key_cap("E", true, 13))
	hkeys.add_child(UiStyle.label("put down", 13, UiStyle.DIM))
	var hpad := Control.new()
	hpad.custom_minimum_size.x = 6
	hrow.add_child(hpad)

	# A first-minute hint where the held item goes.
	_hint = UiStyle.prompt("Esc", "Controls")
	root.add_child(_hint)
	pin(_hint, Control.PRESET_BOTTOM_RIGHT, 28, 24)

	_build_pause(root)


## Anchor `c` to a corner / edge, `x` / `y` px in from it, growing away from the edge.
static func pin(c: Control, preset: Control.LayoutPreset, x: float, y: float) -> void:
	c.set_anchors_preset(preset)
	var right := c.anchor_left == 1.0
	var bottom := c.anchor_top == 1.0
	var centre_x := c.anchor_left == 0.5
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if centre_x else (Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if bottom else Control.GROW_DIRECTION_END
	var ox := 0.0 if centre_x else (-x if right else x)
	var oy := -y if bottom else y
	c.offset_left = ox
	c.offset_right = ox
	c.offset_top = oy
	c.offset_bottom = oy


func _chip(parent: Control, px: float, py: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiStyle.chip(px, py))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


# --- Every frame -----------------------------------------------------------------------

func _process(delta: float) -> void:
	var p := run.local
	if not p:
		return
	var me := p.owner_peer
	var reached := int(run.progress.get(me, -1))
	var zones := run.map.zones.size()
	var spawn_y := run.slide.spawn.y
	var top := maxf(run.slide.height(), 1.0)
	var h := p.global_position.y - spawn_y
	if run.done or run.summited.has(me):
		_zone.text = "SUMMIT"
	else:
		_zone.text = "ZONE %d OF %d" % [clampi(reached + 2, 1, zones), zones]
	_time.text = run.time_text()
	_title.text = run.zone_title()
	_depth.text = str(maxi(int(h), 0))
	var flags: Array[float] = []
	for camp in run.slide.camps:
		flags.append(((camp.respawn as Vector3).y - spawn_y) / top)
	_bar.set_state(h / top, flags, reached)
	var next := ""
	for i in run.slide.camps.size():
		if i > reached:
			next = "Next camp in %d m" % maxi(int((run.slide.camps[i].respawn as Vector3).y - spawn_y - h), 0)
			break
	if next == "":
		next = "Summit in %d m" % maxi(int(top - h), 0) if not run.summited.has(me) else "You made it!"
	_next.text = next

	_update_team(p)
	_update_prompts(p)
	var g := clampf(p.grip / Player.MAX_GRIP, 0, 1)
	_grip.value = g
	_grip_pct.text = "%d%%" % int(round(g * 100))
	var holding := ""
	if p.carrying:
		holding = p.carrying.display_name
		_held_icon.kind = "mate"
		_held_icon.colour = p.carrying.colour
	elif p.held_ball >= 0:
		holding = "Beach ball"
		_held_icon.kind = "ball"
	_held.visible = holding != ""
	_held_name.text = holding
	_hint_time -= delta
	_hint.visible = _hint_time > 0.0 and holding == ""

	_banner_time -= delta
	_banner.visible = _banner_time > 0.0
	if _banner.visible:
		var t := minf(1.0, (4.0 - _banner_time) * 6.0)
		_banner.modulate.a = minf(t, _banner_time * 3.0)
	_pause.visible = DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
		and p.use_input


func _announce(text: String) -> void:
	# "Team camp: Sprinkler Fields" → title + line under it.
	var parts := text.split(": ", true, 1)
	if text.begins_with("Team camp") and parts.size() == 2:
		_banner_title.text = "Camp reached!"
		_banner_sub.text = "Next up: %s" % parts[1]
	elif parts.size() == 2:
		_banner_title.text = parts[0]
		_banner_sub.text = parts[1]
	else:
		_banner_title.text = text
		_banner_sub.text = ""
	_banner_sub.visible = _banner_sub.text != ""
	_banner_time = 4.0


func _update_team(p: Player) -> void:
	var ids := run.climbers.keys()
	ids.sort()
	for id in ids:
		var c: Player = run.climbers[id]
		if c == p:
			continue
		if not _rows.has(id):
			_rows[id] = _team_row(c)
		var r: Dictionary = _rows[id]
		r.height.text = "%d m" % maxi(int(c.global_position.y - run.slide.spawn.y), 0)
		var tag := ""
		var tag_colour := UiStyle.POOL
		var f := c.flags()
		if run.summited.has(id):
			tag = "Summit"
			tag_colour = UiStyle.SUN
		elif f & Player.Flag.CARRIED:
			tag = "Carried"
		elif f & Player.Flag.EXHAUSTED:
			tag = "Out of grip"
			tag_colour = UiStyle.CORAL
		elif f & Player.Flag.FLOPPY:
			tag = "Wiped out"
			tag_colour = UiStyle.CORAL
		r.tag.visible = tag != ""
		r.tag_label.text = tag
		(r.tag.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = tag_colour
	for id in _rows.keys():
		if not run.climbers.has(id):
			(_rows[id].chip as Node).queue_free()
			_rows.erase(id)
	if Net.is_online() and not Net.is_host() and run.desyncs > 0:
		if _sync.get_parent() == null:
			_team.add_child(_sync)
		_sync.text = "sync checks %d · desyncs %d" % [run.hash_checks, run.desyncs]


func _team_row(c: Player) -> Dictionary:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UiStyle.chip(14, 8, 12))
	chip.custom_minimum_size.y = 40
	_team.add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	chip.add_child(row)
	row.add_child(UiStyle.dot(c.colour))
	var nm := UiStyle.label(c.display_name, 17, UiStyle.CREAM)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(nm)
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.POOL, 6, 8, 1))
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tag_label := UiStyle.label("", 13, UiStyle.INK)
	tag.add_child(tag_label)
	tag.visible = false
	row.add_child(tag)
	var height := UiStyle.label("", 18, UiStyle.CREAM, true, 600)
	row.add_child(height)
	return {"chip": chip, "tag": tag, "tag_label": tag_label, "height": height}


func _update_prompts(p: Player) -> void:
	var pairs := prompt_pairs(p)
	var key := str(pairs)
	if key == _prompt_key:
		return
	_prompt_key = key
	for child in _prompts.get_children():
		child.queue_free()
	for pair in pairs:
		_prompts.add_child(UiStyle.prompt(pair[0], pair[1]))


## What you can do right now, as [key, words] pairs ("" key = words alone).
func prompt_pairs(p: Player) -> Array:
	if p.in_hut:
		return [["E", "Changing hut: try on what you've found"]]
	if p.carrying or p.held_ball >= 0:
		return []      # the held-item chip says it
	var load := p.load_count()
	var holding: Array = [["", "Holding %d teammate%s" % [load, "" if load == 1 else "s"]]] if load > 0 else []
	if p.hanging_player:
		return [["Space", "Climb over %s" % p.hanging_player.display_name], ["", "Let go to drop"]] + holding
	if p.hanging:
		return [["Space", "Pull up"], ["A D", "Shimmy"], ["", "Let go to drop"]] + holding
	if p.bracing:
		return [["", "Bracing: a teammate can jump off you"]] + holding
	for c in run.climbers.values():
		if c != p and c.flags() & Player.Flag.BRACING and c.global_position.distance_to(p.global_position) <= Player.BOOST_RANGE:
			return [["Space", "Jump off %s" % c.display_name]]
	if p.is_on_floor() and p.slope_deg <= Player.STEEP_DEG:
		for c in run.climbers.values():
			if c != p and c.flags() & Player.Flag.HANGING and c.global_position.y < p.global_position.y - 0.1 \
					and c.global_position.distance_to(p.global_position) <= Player.HAUL_RANGE:
				return [["E", "Haul %s up" % c.display_name]]
	if p.grab_target and not p.grab_held:
		var what: String = p.grab_target.display_name if p.grab_target is Player else "the " + String(p.grab_target.kind)
		return [["E", "Grab %s" % what]] + holding
	return holding


# --- Pause -----------------------------------------------------------------------------

func _build_pause(root: Control) -> void:
	_pause = Control.new()
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.visible = false
	root.add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(UiStyle.INK, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.CREAM, 22, 0, 0))
	centre.add_child(panel)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 0)
	panel.add_child(cols)

	var left := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		left.add_theme_constant_override("margin_" + side, 32)
	left.custom_minimum_size.x = 420
	cols.add_child(left)
	var lcol := VBoxContainer.new()
	lcol.add_theme_constant_override("separation", 12)
	left.add_child(lcol)
	lcol.add_child(UiStyle.stripe(8))
	var where := UiStyle.caps("%s · seed %d" % [run.map.title, run.seed_value])
	lcol.add_child(where)
	var title := UiStyle.label("Paused", 48, UiStyle.INK, true)
	lcol.add_child(title)
	var sub := UiStyle.label("The climb carries on while you're here.", 15, UiStyle.MUTED, false, 600)
	lcol.add_child(sub)
	var resume := UiStyle.button("Keep climbing", "primary", 24, true)
	resume.pressed.connect(func(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	lcol.add_child(resume)
	var look := UiStyle.button("Change look", "soft")
	look.pressed.connect(func(): run.open_wardrobe())
	lcol.add_child(look)
	if Net.is_host():
		var lobby := UiStyle.button("Everyone back to the lobby" if Net.is_online() else "Back to the menu", "soft")
		lobby.pressed.connect(func(): Net.return_to_lobby())
		lcol.add_child(lobby)
	if Net.is_online():
		var leave := UiStyle.button("Leave the game", "danger")
		leave.pressed.connect(func(): Net.leave())
		lcol.add_child(leave)

	var right := PanelContainer.new()
	var rs := UiStyle.box(UiStyle.WHITE, 0, 30, 32)
	rs.corner_radius_top_right = 22
	rs.corner_radius_bottom_right = 22
	right.add_theme_stylebox_override("panel", rs)
	right.custom_minimum_size.x = 380
	cols.add_child(right)
	var rcol := VBoxContainer.new()
	rcol.add_theme_constant_override("separation", 9)
	right.add_child(rcol)
	rcol.add_child(UiStyle.caps("Controls", UiStyle.INK))
	for c in CONTROLS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		rcol.add_child(row)
		row.add_child(UiStyle.key_cap(c[0], false, 15))
		row.add_child(UiStyle.label(c[1], 17, UiStyle.INK))


# --- Drawn pieces ----------------------------------------------------------------------

## Height as a pool depth marker: big ink numerals on white tiles.
class DepthTile extends PanelContainer:
	var number: Label

	func _init() -> void:
		add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WHITE, 10, 12, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		add_child(row)
		number = UiStyle.label("0", 54, UiStyle.INK, true)
		number.add_theme_constant_override("line_spacing", -8)
		row.add_child(number)
		var m := UiStyle.label("M", 24, UiStyle.INK, true)
		m.size_flags_vertical = Control.SIZE_SHRINK_END
		m.custom_minimum_size.y = 50
		m.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(m)
		custom_minimum_size = Vector2(118, 72)

	func _draw() -> void:
		# The tile grid, under the numbers.
		var c := Color("d6ecf6")
		var step := 22.0
		var x := step
		while x < size.x - 2:
			draw_line(Vector2(x, 3), Vector2(x, size.y - 3), c, 2)
			x += step
		var y := step
		while y < size.y - 2:
			draw_line(Vector2(3, y), Vector2(size.x - 3, y), c, 2)
			y += step


## One simple bar with camp flags (yellow once you've reached them).
class ProgressFlags extends Control:
	var value := 0.0
	var flags: Array[float] = []
	var reached := -1

	func _init() -> void:
		custom_minimum_size = Vector2(200, 34)

	func set_state(v: float, f: Array[float], r: int) -> void:
		if is_equal_approx(v, value) and f == flags and r == reached:
			return
		value = clampf(v, 0, 1)
		flags = f
		reached = r
		queue_redraw()

	func _draw() -> void:
		var y := size.y - 12
		var w := size.x
		draw_style_box(UiStyle.box(UiStyle.TRACK, 6), Rect2(0, y, w, 12))
		if value > 0.0:
			draw_style_box(UiStyle.box(UiStyle.SKY, 6), Rect2(0, y, maxf(w * value, 12), 12))
		for i in flags.size():
			var x := clampf(flags[i], 0, 1) * w
			var done := i <= reached
			var c := UiStyle.SUN if done else UiStyle.DIM
			var pole := PackedVector2Array([Vector2(x, y - 2), Vector2(x, y - 20)])
			draw_polyline(pole, c, 2.4, true)
			var pennant := PackedVector2Array([Vector2(x, y - 20), Vector2(x + 10, y - 16.5), Vector2(x, y - 13)])
			if done:
				draw_colored_polygon(pennant, c)
			else:
				pennant.append(Vector2(x, y - 20))
				draw_polyline(pennant, c, 2.2, true)


## Grip as ten segments: sky, coral when low.
class GripBar extends Control:
	var value := 1.0:
		set(v):
			if not is_equal_approx(v, value):
				value = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(268, 16)

	func _draw() -> void:
		var n := 10
		var gap := 4.0
		var w := (size.x - gap * (n - 1)) / n
		var lit := int(ceil(value * n - 0.001))
		var c := UiStyle.CORAL if value < 0.3 else UiStyle.SKY
		for i in n:
			draw_style_box(UiStyle.box(c if i < lit else UiStyle.TRACK, 4), Rect2(i * (w + gap), 0, w, size.y))


## A flag for the announcement banner.
class FlagIcon extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(34, 40)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		draw_line(Vector2(7, 4), Vector2(7, 38), UiStyle.INK, 4.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(7, 4), Vector2(30, 11), Vector2(7, 19)]), UiStyle.INK)


## A beach ball, or a teammate's colour, for the held-item chip.
class HeldIcon extends Control:
	var kind := "ball":
		set(v):
			kind = v
			queue_redraw()
	var colour := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(46, 46)

	func _draw() -> void:
		draw_style_box(UiStyle.box(Color(1, 1, 1, 0.1), 10), Rect2(Vector2.ZERO, size))
		var c := size * 0.5
		if kind == "ball":
			draw_circle(c, 15, UiStyle.WHITE)
			draw_colored_polygon(_wedge(c, 15, -PI / 2, -PI / 6), UiStyle.CORAL)
			draw_colored_polygon(_wedge(c, 15, PI / 6, PI / 2), UiStyle.SKY)
			draw_colored_polygon(_wedge(c, 15, 5 * PI / 6, 7 * PI / 6), UiStyle.SUN)
			draw_arc(c, 15, 0, TAU, 32, UiStyle.INK, 2.0, true)
		else:
			draw_circle(c + Vector2(0, -6), 7, colour)
			draw_style_box(UiStyle.box(colour, 7), Rect2(c.x - 11, c.y + 3, 22, 12))

	func _wedge(c: Vector2, r: float, a0: float, a1: float) -> PackedVector2Array:
		var pts := PackedVector2Array([c])
		for i in 9:
			var a := lerpf(a0, a1, i / 8.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		return pts


class Crosshair extends Control:
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 5.5, UiStyle.INK)
		draw_circle(Vector2.ZERO, 3.5, UiStyle.CREAM)


## Name plates over teammates' heads: dark chips with their colour and how far away they are,
## plus "carried" / "out of grip" when it matters. Drawn on the HUD so they keep their size.
class NamePlates extends Control:
	var run: Run

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if run == null or run.local == null:
			return
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var me := run.local
		var font := UiStyle.body(800)
		var small := UiStyle.body(800)
		var plates: Array = []
		for c in run.climbers.values():
			if c == me or not is_instance_valid(c):
				continue
			var head: Vector3 = c.global_position + Vector3(0, 2.35, 0)
			if cam.is_position_behind(head):
				continue
			var dist := cam.global_position.distance_to(head)
			if dist > PLATE_RANGE:
				continue
			var at := cam.unproject_position(head)
			var f: int = c.flags()
			var extra := "%d m" % int(dist)
			var extra_c := UiStyle.DIM
			if f & Player.Flag.CARRIED:
				extra = "carried"
			elif f & Player.Flag.EXHAUSTED:
				extra = "out of grip"
				extra_c = UiStyle.CORAL
			plates.append([dist, at, c.display_name, c.colour, extra, extra_c])
		plates.sort_custom(func(a, b): return a[0] > b[0])    # near ones on top
		for p in plates:
			var sc := clampf(1.15 - p[0] / 200.0, 0.75, 1.15)
			var fs := int(16 * sc)
			var es := int(12 * sc)
			var name_w := font.get_string_size(p[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var extra_w := small.get_string_size(p[4], HORIZONTAL_ALIGNMENT_LEFT, -1, es).x
			var sq := 14.0 * sc
			var pad := 7.0 * sc
			var h := 28.0 * sc
			var w := pad + sq + 7 * sc + name_w + 7 * sc + extra_w + pad + 3 * sc
			var tail := 7.0 * sc
			var at: Vector2 = p[1]
			var r := Rect2(at.x - w * 0.5, at.y - h - tail, w, h)
			draw_style_box(UiStyle.box(UiStyle.INK, int(9 * sc)), r)
			draw_colored_polygon(PackedVector2Array([Vector2(at.x - tail, r.end.y - 1), Vector2(at.x + tail, r.end.y - 1),
				Vector2(at.x, r.end.y + tail)]), UiStyle.INK)
			draw_style_box(UiStyle.box(p[3], int(4 * sc)), Rect2(r.position.x + pad, r.position.y + (h - sq) * 0.5, sq, sq))
			var base := r.position.y + h * 0.5 + fs * 0.36
			var x := r.position.x + pad + sq + 7 * sc
			draw_string(font, Vector2(x, base), p[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.CREAM)
			draw_string(small, Vector2(x + name_w + 7 * sc, base - 1), p[4], HORIZONTAL_ALIGNMENT_LEFT, -1, es, p[5])
