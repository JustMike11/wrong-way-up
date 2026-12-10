extends CanvasLayer
## Debug-style HUD: map, zone, height, grip, state, grab prompt, the team,
## announcements, and a pause panel (Esc).

const CONTROLS := "Click to look · WASD move · Shift scramble · Space jump / pull up\nHold E / right mouse grab (ridges, lips, teammates) · Q brace · F dive · C slide down\nOn flat ground: E lifts a mate or a beach ball · left-click / R throws it · Esc menu"

var run: Run
var _label: Label
var _team: Label
var _prompt: Label
var _announce: Label
var _announce_time := 0.0
var _pause: PanelContainer


func _ready() -> void:
	_label = _make_label(20)
	_label.position = Vector2(24, 20)
	_team = _make_label(18)
	_team.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_team.offset_left = -520
	_team.offset_right = -24
	_team.offset_top = 20
	_team.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_prompt = _make_label(26)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_left = -600
	_prompt.offset_right = 600
	_prompt.offset_top = -140
	_prompt.offset_bottom = -100
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce = _make_label(34)
	_announce.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_announce.offset_left = -600
	_announce.offset_right = 600
	_announce.offset_top = 110
	_announce.offset_bottom = 160
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run.announce.connect(func(t: String):
		_announce.text = t
		_announce_time = 4.0)
	_build_pause()


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l


func _build_pause() -> void:
	_pause = PanelContainer.new()
	var t := Theme.new()
	t.default_font_size = 26
	_pause.theme = t
	_pause.set_anchors_preset(Control.PRESET_CENTER)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_pause.add_child(box)
	var title := Label.new()
	title.text = "Paused (the climb carries on)"
	box.add_child(title)
	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(func(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	box.add_child(resume)
	if Net.is_host():
		var lobby := Button.new()
		lobby.text = "Everyone back to lobby" if Net.is_online() else "Back to menu"
		lobby.pressed.connect(func(): Net.return_to_lobby())
		box.add_child(lobby)
	if Net.is_online():
		var leave := Button.new()
		leave.text = "Leave game"
		leave.pressed.connect(func(): Net.leave())
		box.add_child(leave)
	_pause.position -= Vector2(140, 80)
	_pause.visible = false
	add_child(_pause)


func _process(delta: float) -> void:
	var p := run.local
	if not p:
		return
	_label.text = "%s  ·  %s  ·  %s\nHeight %d m / %d m\nGrip    %s %d\n%s  %s\n\n%s" % [
		run.map.title, run.zone_title(), run.time_text(),
		int(p.global_position.y - run.slide.spawn.y), int(run.slide.height()),
		_bar(p.grip / Player.MAX_GRIP), int(p.grip),
		p.surface.to_upper(), p.state_name(), CONTROLS,
	]
	_prompt.text = _prompt_text(p)

	var lines: Array[String] = []
	var ids := run.climbers.keys()
	ids.sort()
	for id in ids:
		var c: Player = run.climbers[id]
		var where := "summit" if run.summited.has(id) else "camp %d" % (int(run.progress.get(id, -1)) + 1)
		lines.append("%s  %d m  %s  %s" % [c.display_name, int(c.global_position.y - run.slide.spawn.y), where, c.state_name()])
	if Net.is_online() and not Net.is_host():
		lines.append("sync checks %d · desyncs %d" % [run.hash_checks, run.desyncs])
	_team.text = "\n".join(lines)

	_announce_time -= delta
	_announce.visible = _announce_time > 0.0
	_pause.visible = DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and p.use_input


func _prompt_text(p: Player) -> String:
	if p.in_hut:
		return "[E] Changing hut: try on what you've found"
	if p.carrying:
		return "Left-click / R throw %s · E put down" % p.carrying.display_name
	if p.held_ball >= 0:
		return "Left-click / R throw the ball · E put it down"
	var load := p.load_count()
	var holding := "  ·  holding %d teammate%s" % [load, "" if load == 1 else "s"] if load > 0 else ""
	if p.hanging_player:
		return "Space climb over %s · let go to drop%s" % [p.hanging_player.display_name, holding]
	if p.hanging:
		return "Space pull up · A/D shimmy · let go to drop%s" % holding
	if p.bracing:
		return "Bracing: a teammate can jump off you%s" % holding
	for c in run.climbers.values():
		if c != p and c.flags() & Player.Flag.BRACING and c.global_position.distance_to(p.global_position) <= Player.BOOST_RANGE:
			return "Space: jump off %s" % c.display_name
	if p.is_on_floor() and p.slope_deg <= Player.STEEP_DEG:
		for c in run.climbers.values():
			if c != p and c.flags() & Player.Flag.HANGING and c.global_position.y < p.global_position.y - 0.1 \
					and c.global_position.distance_to(p.global_position) <= Player.HAUL_RANGE:
				return "[E] Haul %s up" % c.display_name
	if p.grab_target and not p.grab_held:
		var what: String = p.grab_target.display_name if p.grab_target is Player else p.grab_target.kind
		return "[E] Grab %s%s" % [what, holding]
	return holding.trim_prefix("  ·  ")


func _bar(v: float) -> String:
	var n := int(round(clampf(v, 0, 1) * 20))
	return "█".repeat(n) + "░".repeat(20 - n)
