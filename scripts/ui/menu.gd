extends CanvasLayer
## Main menu and lobby, built in code. Solo, LAN / IP, or Steam (friends-only lobbies and
## invites). The host picks the map and seed; everyone sees the roster.

var _status: Label
var _name: LineEdit
var _map: OptionButton
var _seed: LineEdit
var _ip: LineEdit
var _start_box: VBoxContainer
var _lobby_box: VBoxContainer
var _roster: Label
var _lobby_info: Label
var _start_run: Button
var _invite: Button
var _maps: Array[MapDef] = []


func _ready() -> void:
	_maps = Maps.all()
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.22, 0.38)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Bigger text and buttons everywhere in the menu.
	var t := Theme.new()
	t.default_font_size = 26
	centre.theme = t
	add_child(centre)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(640, 0)
	box.add_theme_constant_override("separation", 12)
	centre.add_child(box)

	var title := Label.new()
	title.text = "WRONG WAY UP"
	title.add_theme_font_size_override("font_size", 84)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Climb the slide. Together."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	_name = _line(box, "Name", Net.my_name)
	_name.text_changed.connect(func(t: String): Net.my_name = t.strip_edges() if t.strip_edges() != "" else "Player")

	var map_row := HBoxContainer.new()
	box.add_child(map_row)
	_map = OptionButton.new()
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in _maps:
		_map.add_item(m.title)
	_map.item_selected.connect(func(_i): _push_settings())
	map_row.add_child(_map)
	_seed = LineEdit.new()
	_seed.placeholder_text = "Seed (blank = daily)"
	_seed.custom_minimum_size = Vector2(300, 0)
	_seed.text_changed.connect(func(_t): _push_settings())
	map_row.add_child(_seed)

	# Before a session
	_start_box = VBoxContainer.new()
	_start_box.add_theme_constant_override("separation", 8)
	box.add_child(_start_box)
	_button(_start_box, "Play solo", func():
		Net.play_solo()
		Net.start_run(_settings()))
	var steam_button := _button(_start_box, "Host on Steam (friends)", func():
		if Net.host_steam() != OK:
			_status.text = "Steam isn't available. " + Net.steam_status)
	steam_button.disabled = not Net.steam_available
	_button(_start_box, "Host LAN / IP (port %d)" % Net.DEFAULT_PORT, func():
		var err := Net.host()
		if err != OK:
			_status.text = "Could not host: %s" % error_string(err))
	var join_row := HBoxContainer.new()
	_start_box.add_child(join_row)
	_ip = LineEdit.new()
	_ip.text = "127.0.0.1"
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_ip)
	_button(join_row, "Join IP", func():
		var err := Net.join(_ip.text.strip_edges())
		_status.text = "Connecting…" if err == OK else "Could not join: %s" % error_string(err))
	_button(_start_box, "Quit", func(): get_tree().quit())

	# In a lobby
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 8)
	box.add_child(_lobby_box)
	_lobby_info = Label.new()
	_lobby_box.add_child(_lobby_info)
	_roster = Label.new()
	_roster.add_theme_font_size_override("font_size", 22)
	_lobby_box.add_child(_roster)
	_invite = _button(_lobby_box, "Invite Steam friends", func(): Net.invite_friends())
	_start_run = _button(_lobby_box, "Start the climb", func(): Net.start_run(_settings()))
	_button(_lobby_box, "Leave", func(): Net.leave())

	_status = Label.new()
	_status.text = Net.steam_status
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_status)

	Net.session_started.connect(func():
		_push_settings()
		_refresh())
	Net.roster_changed.connect(_refresh)
	Net.session_ended.connect(func(reason: String):
		_status.text = reason if reason != "" else Net.steam_status
		_refresh())
	_refresh()


func show_message(text: String) -> void:
	_status.text = text


func _settings() -> Dictionary:
	return {"map": _maps[_map.selected].id, "seed": _seed.text.strip_edges().to_int()}


func _push_settings() -> void:
	if Net.is_online() and Net.is_host():
		Net.set_lobby_settings(_settings())


func _refresh() -> void:
	var online := Net.is_online()
	_start_box.visible = not online
	_lobby_box.visible = online
	var can_pick := not online or Net.is_host()
	_map.disabled = not can_pick
	_seed.editable = can_pick
	if online and not Net.is_host() and not Net.lobby_settings.is_empty():
		for i in _maps.size():
			if _maps[i].id == Net.lobby_settings.get("map", ""):
				_map.select(i)
		var s := int(Net.lobby_settings.get("seed", 0))
		_seed.text = str(s) if s != 0 else ""
	if online:
		var how := "Steam lobby" if Net.backend == Net.Backend.STEAM else "LAN / IP"
		_lobby_info.text = "%s · %s" % [how, "you're the host" if Net.is_host() else "waiting for the host"]
		var names: Array[String] = []
		var ids := Net.roster.keys()
		ids.sort()
		for id in ids:
			names.append("•  %s%s" % [Net.roster[id].name, "  (host)" if id == 1 else ""])
		_roster.text = "\n".join(names) if not names.is_empty() else "Connecting…"
		_start_run.visible = Net.is_host()
		_invite.visible = Net.backend == Net.Backend.STEAM


func _line(parent: Node, label: String, value: String) -> LineEdit:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(80, 0)
	row.add_child(l)
	var e := LineEdit.new()
	e.text = value
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(e)
	return e


func _button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b
