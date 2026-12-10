extends CanvasLayer
## Main menu and lobby ("Pool Rules", docs/design.md), over a live 3D backdrop: the chosen map's
## slide from the start pool, with you standing in it. Solo, LAN / IP, or Steam (friends-only
## lobbies and invites). The host picks the map and seed; everyone sees the roster. Change look
## opens the wardrobe right here.

const Backdrop := preload("res://scripts/ui/menu_backdrop.gd")
const Hud := preload("res://scripts/hud.gd")

var _status: Label
var _status_chip: PanelContainer
var _name: LineEdit
var _seed: LineEdit
var _ip: LineEdit
var _join_row: HBoxContainer
var _map_title: Label
var _map_index := 0
var _start_box: VBoxContainer
var _lobby: PanelContainer
var _lobby_how: Label
var _roster: VBoxContainer
var _map_cards: HBoxContainer
var _lobby_seed: LineEdit
var _start_run: Button
var _invite: Button
var _climber_card: PanelContainer
var _look_text: Label
var _maps: Array[MapDef] = []
var _backdrop: Node3D
var _wardrobe: Wardrobe
var _ui: Control
var _left: VBoxContainer


func _ready() -> void:
	_maps = Maps.all()
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	_backdrop.show_map(_maps[_map_index])

	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = UiStyle.theme()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)

	# Left: the logo and what to do.
	var left := VBoxContainer.new()
	_left = left
	left.add_theme_constant_override("separation", 26)
	left.position = Vector2(60, 48)
	left.custom_minimum_size.x = 400
	_ui.add_child(left)
	var logo := Logo.new(0.62)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(logo)

	_start_box = VBoxContainer.new()
	_start_box.add_theme_constant_override("separation", 12)
	left.add_child(_start_box)
	_start_box.add_child(_map_picker())
	var solo := UiStyle.button("Play solo", "primary", 25, true)
	solo.pressed.connect(func():
		Net.play_solo()
		Net.start_run(_settings()))
	_start_box.add_child(solo)
	var steam := UiStyle.button("Host on Steam", "cream", 25, true)
	steam.pressed.connect(func():
		if Net.host_steam() != OK:
			show_message("Steam isn't available. " + Net.steam_status))
	steam.disabled = not Net.steam_available
	steam.tooltip_text = "" if Net.steam_available else "Steam isn't running"
	_start_box.add_child(steam)
	var lan := UiStyle.button("Host on LAN", "cream", 25, true)
	lan.tooltip_text = "Port %d" % Net.DEFAULT_PORT
	lan.pressed.connect(func():
		var err := Net.host()
		if err != OK:
			show_message("Could not host: %s" % error_string(err)))
	_start_box.add_child(lan)
	var join := UiStyle.button("Join by IP", "cream", 25, true)
	join.pressed.connect(func():
		_join_row.visible = not _join_row.visible
		if _join_row.visible:
			_ip.grab_focus())
	_start_box.add_child(join)
	_join_row = HBoxContainer.new()
	_join_row.add_theme_constant_override("separation", 10)
	_join_row.visible = false
	_start_box.add_child(_join_row)
	_ip = LineEdit.new()
	_ip.text = "127.0.0.1"
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.text_submitted.connect(func(_t): _join())
	_join_row.add_child(_ip)
	var go := UiStyle.button("Join", "dark", 22)
	go.pressed.connect(_join)
	_join_row.add_child(go)
	var quit := UiStyle.button("Quit", "dark", 20)
	quit.custom_minimum_size.x = 130
	quit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quit.pressed.connect(func(): get_tree().quit())
	_start_box.add_child(quit)

	_build_lobby()
	_build_climber_card()

	# Messages (Steam status, connection errors).
	_status_chip = PanelContainer.new()
	_status_chip.add_theme_stylebox_override("panel", UiStyle.chip(16, 10, 12))
	_ui.add_child(_status_chip)
	Hud.pin(_status_chip, Control.PRESET_BOTTOM_LEFT, 60, 40)
	_status = UiStyle.label("", 16, UiStyle.CREAM)
	_status_chip.add_child(_status)
	show_message(Net.steam_status)

	var ver := PanelContainer.new()
	ver.add_theme_stylebox_override("panel", UiStyle.chip(14, 7, 10))
	ver.add_child(UiStyle.label("Playtest build", 14, UiStyle.CREAM))
	_ui.add_child(ver)
	Hud.pin(ver, Control.PRESET_BOTTOM_RIGHT, 60, 40)

	Net.session_started.connect(func():
		_push_settings()
		_refresh())
	Net.roster_changed.connect(_refresh)
	Net.session_ended.connect(func(reason: String):
		show_message(reason if reason != "" else Net.steam_status)
		_refresh())
	_refresh()


func show_message(text: String) -> void:
	_status.text = text
	_status_chip.visible = text.strip_edges() != ""


func _join() -> void:
	var err := Net.join(_ip.text.strip_edges())
	show_message("Connecting…" if err == OK else "Could not join: %s" % error_string(err))


# --- Pieces -------------------------------------------------------------------------------

## ◀ map ▶ with the seed under it.
func _map_picker() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.CREAM, 16, 8, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	row.add_child(_step_button("◀", -1))
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	row.add_child(mid)
	var cap := UiStyle.caps("Map", UiStyle.MUTED, 11)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(cap)
	_map_title = UiStyle.label("", 22, UiStyle.INK, true, 600)
	_map_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(_map_title)
	_seed = LineEdit.new()
	_seed.placeholder_text = "Seed: today's"
	_seed.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed.add_theme_font_size_override("font_size", 15)
	_seed.add_theme_stylebox_override("normal", UiStyle.box(Color(UiStyle.INK, 0.06), 8, 8, 2))
	_seed.add_theme_stylebox_override("focus", UiStyle.box(Color(UiStyle.SKY, 0.25), 8, 8, 2))
	_seed.text_changed.connect(func(_t): _push_settings())
	mid.add_child(_seed)
	row.add_child(_step_button("▶", 1))
	_show_map()
	return card


func _step_button(text: String, dir: int) -> Button:
	var b := UiStyle.button(text, "dark", 18)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(44, 44)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var st := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		st.set_content_margin_all(0)
		st.set_corner_radius_all(10)
		b.add_theme_stylebox_override(state, st)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func(): _pick_map(posmod(_map_index + dir, _maps.size())))
	return b


func _pick_map(i: int) -> void:
	if Net.is_online() and not Net.is_host():
		return
	_map_index = i
	_show_map()
	_push_settings()


func _show_map() -> void:
	if _map_title:
		_map_title.text = _maps[_map_index].title
	if _backdrop:
		_backdrop.show_map(_maps[_map_index])
	if _map_cards:
		_fill_map_cards()


## Top right: your name and look, and the way into the wardrobe.
func _build_climber_card() -> void:
	_climber_card = PanelContainer.new()
	_climber_card.custom_minimum_size.x = 340
	_climber_card.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.CREAM, 20, 20, 18))
	_ui.add_child(_climber_card)
	Hud.pin(_climber_card, Control.PRESET_TOP_RIGHT, 60, 56)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_climber_card.add_child(col)
	col.add_child(UiStyle.caps("Your climber"))
	_name = LineEdit.new()
	_name.text = Net.my_name
	_name.max_length = 20
	_name.placeholder_text = "Your name"
	_name.text_changed.connect(func(t: String): Net.my_name = t.strip_edges() if t.strip_edges() != "" else "Player")
	col.add_child(_name)
	_look_text = UiStyle.label("", 15, UiStyle.MUTED, false, 700)
	_look_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_look_text)
	var change := UiStyle.button("Change look", "primary", 21, true)
	change.pressed.connect(open_wardrobe)
	col.add_child(change)
	_describe_look()


func _describe_look() -> void:
	var look := Cosmetics.saved_look()
	var bits: Array[String] = []
	for slot in Cosmetics.SLOTS:
		var id: String = look.get(slot, "")
		if id != "" and id != "none":
			bits.append(Cosmetics.title(id))
	_look_text.text = " · ".join(bits) if not bits.is_empty() else "Just swimmers"
	if _backdrop:
		_backdrop.set_look(look)


func open_wardrobe() -> void:
	if _wardrobe:
		return
	_wardrobe = Wardrobe.new()
	_wardrobe.setup_menu(Net.roster.get(Net.my_id(), {}).get("colour", Net.COLOURS[1]), Cosmetics.saved_look())
	add_child(_wardrobe)
	_ui.visible = false
	_wardrobe.closed.connect(func():
		_wardrobe = null
		_ui.visible = true
		_describe_look()
		if Net.is_online():
			Net.update_profile())


# --- Lobby --------------------------------------------------------------------------------

func _build_lobby() -> void:
	_lobby = PanelContainer.new()
	_lobby.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.CREAM, 22, 26, 22))
	_lobby.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_lobby.offset_left = 60
	_lobby.offset_top = 56
	_lobby.offset_bottom = -56
	_lobby.custom_minimum_size.x = 560
	_ui.add_child(_lobby)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_lobby.add_child(col)
	col.add_child(UiStyle.stripe(8))
	var head := HBoxContainer.new()
	col.add_child(head)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(left)
	_lobby_how = UiStyle.caps("")
	left.add_child(_lobby_how)
	left.add_child(UiStyle.label("Lobby", 40, UiStyle.INK, true))
	_roster = VBoxContainer.new()
	_roster.add_theme_constant_override("separation", 8)
	col.add_child(_roster)
	col.add_child(UiStyle.caps("Map"))
	_map_cards = HBoxContainer.new()
	_map_cards.add_theme_constant_override("separation", 14)
	col.add_child(_map_cards)
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 10)
	col.add_child(seed_row)
	seed_row.add_child(UiStyle.caps("Seed"))
	_lobby_seed = LineEdit.new()
	_lobby_seed.placeholder_text = "today's"
	_lobby_seed.custom_minimum_size.x = 180
	_lobby_seed.text_changed.connect(func(t: String):
		_seed.text = t
		_push_settings())
	seed_row.add_child(_lobby_seed)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(gap)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	var leave := UiStyle.button("Leave", "soft", 22)
	leave.pressed.connect(func(): Net.leave())
	buttons.add_child(leave)
	var look := UiStyle.button("Change look", "soft", 22)
	look.pressed.connect(open_wardrobe)
	buttons.add_child(look)
	_start_run = UiStyle.button("Start climb", "primary", 24, true)
	_start_run.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_run.pressed.connect(func(): Net.start_run(_settings()))
	buttons.add_child(_start_run)

	_invite = UiStyle.button("Invite Steam friends", "dark", 20)
	_invite.pressed.connect(func(): Net.invite_friends())
	_ui.add_child(_invite)
	Hud.pin(_invite, Control.PRESET_BOTTOM_RIGHT, 60, 96)
	_fill_map_cards()


func _fill_map_cards() -> void:
	for c in _map_cards.get_children():
		c.queue_free()
	for i in _maps.size():
		var m := _maps[i]
		var card := Button.new()
		card.custom_minimum_size = Vector2(0, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var on := i == _map_index
		var normal := UiStyle.box(UiStyle.WHITE, 14)
		var hover := UiStyle.box(Color("fffdf8"), 14)
		if on:
			for st in [normal, hover]:
				st.border_color = UiStyle.SKY
				st.set_border_width_all(4)
		card.add_theme_stylebox_override("normal", normal)
		card.add_theme_stylebox_override("hover", hover)
		card.add_theme_stylebox_override("pressed", hover)
		card.add_theme_stylebox_override("focus", UiStyle.focus_ring(14))
		card.pressed.connect(_pick_map.bind(i))
		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 6)
		card.add_child(col)
		var tile := MapTile.new()
		tile.colour = m.sky_top
		tile.picked = on
		tile.custom_minimum_size.y = 80
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(tile)
		var text := MarginContainer.new()
		text.add_theme_constant_override("margin_left", 14)
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(text)
		var tc := VBoxContainer.new()
		tc.add_theme_constant_override("separation", 0)
		text.add_child(tc)
		tc.add_child(UiStyle.label(m.title, 21, UiStyle.INK, true, 600))
		tc.add_child(UiStyle.label("%d zones" % m.zones.size(), 14, UiStyle.MUTED, false, 700))
		_map_cards.add_child(card)


func _roster_row(name_text: String, colour: Color, host: bool, you: bool) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.WHITE, 12, 14, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	row.add_child(h)
	h.add_child(UiStyle.dot(colour, 16))
	h.add_child(UiStyle.label(name_text, 22, UiStyle.INK, true, 600))
	if host:
		var tag := PanelContainer.new()
		tag.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.INK, 6, 8, 2))
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.add_child(UiStyle.caps("Host", UiStyle.CREAM, 11))
		h.add_child(tag)
	if you:
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(gap)
		h.add_child(UiStyle.label("you", 15, UiStyle.MUTED, false, 700))
	return row


func _settings() -> Dictionary:
	return {"map": _maps[_map_index].id, "seed": _seed.text.strip_edges().to_int()}


func _push_settings() -> void:
	if Net.is_online() and Net.is_host():
		Net.set_lobby_settings(_settings())


func _refresh() -> void:
	var online := Net.is_online()
	_left.visible = not online
	_start_box.visible = not online
	if online:
		_status_chip.visible = false
	_lobby.visible = online
	_invite.visible = online and Net.backend == Net.Backend.STEAM
	if not online:
		return
	var host := Net.is_host()
	if not host and not Net.lobby_settings.is_empty():
		for i in _maps.size():
			if _maps[i].id == Net.lobby_settings.get("map", ""):
				_map_index = i
		var s := int(Net.lobby_settings.get("seed", 0))
		_seed.text = str(s) if s != 0 else ""
		_lobby_seed.text = _seed.text
		_show_map()
	_lobby_seed.editable = host
	var how := "Hosting on Steam" if Net.backend == Net.Backend.STEAM else "LAN / IP"
	_lobby_how.text = (how if host else "%s · waiting for the host" % ("Steam" if Net.backend == Net.Backend.STEAM else "LAN / IP")).to_upper()
	for c in _roster.get_children():
		c.queue_free()
	var ids := Net.roster.keys()
	ids.sort()
	for id in ids:
		var r: Dictionary = Net.roster[id]
		_roster.add_child(_roster_row(String(r.get("name", "Player")), r.get("colour", UiStyle.SKY), id == 1, id == Net.my_id()))
	if ids.is_empty():
		_roster.add_child(UiStyle.label("Connecting…", 18, UiStyle.MUTED))
	_start_run.visible = host


## For screenshots: the lobby with a made-up roster, without a network session.
func preview_lobby(roster: Dictionary) -> void:
	_left.visible = false
	_status_chip.visible = false
	_start_box.visible = false
	_lobby.visible = true
	_invite.visible = true
	_lobby_how.text = "HOSTING ON STEAM"
	for c in _roster.get_children():
		c.queue_free()
	var ids := roster.keys()
	ids.sort()
	for id in ids:
		_roster.add_child(_roster_row(roster[id].name, roster[id].colour, id == 1, id == 1))


## A map's tile: its sky colour with pool tiles, "Picked" on the chosen one.
class MapTile extends Control:
	var colour := UiStyle.SKY
	var picked := false

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var b := UiStyle.box(colour, 14)
		b.corner_radius_bottom_left = 0
		b.corner_radius_bottom_right = 0
		draw_style_box(b, r)
		var line := Color(1, 1, 1, 0.35)
		var x := 22.0
		while x < size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), line, 2)
			x += 22.0
		var y := 22.0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), line, 2)
			y += 22.0
		if picked:
			var f := UiStyle.body(800)
			var t := "PICKED"
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_style_box(UiStyle.box(UiStyle.SUN, 6), Rect2(10, 10, w + 16, 20))
			draw_string(f, Vector2(18, 24.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiStyle.INK)
