extends Node3D
## Boots the game: menu / lobby, runs, and the test modes.
## Command line (after --):
##   --map=<id> --seed=<n>       skip the menu, climb solo
##   --maptest  --selftest       headless checks (see CLAUDE.md)
##   --nettest-host  /  --nettest-join=<ip>   two-process network test

const Menu := preload("res://scripts/ui/menu.gd")
const SelfTest := preload("res://scripts/tests/selftest.gd")
const NetTest := preload("res://scripts/tests/net_test.gd")
const Shots := preload("res://scripts/tests/shots.gd")

var args := {}
var run: Run
var menu: CanvasLayer


func _ready() -> void:
	_parse_args()
	_setup_input()
	_fit_window()
	Net.run_starting.connect(_start_run)
	Net.back_to_lobby.connect(_show_menu)
	Net.session_ended.connect(func(reason: String):
		if run or menu == null:
			_show_menu()
		if menu and reason != "":
			menu.show_message(reason))

	if args.has("maptest") or args.has("selftest"):
		var t := SelfTest.new()
		t.name = "SelfTest"
		t.mode = "maptest" if args.has("maptest") else "selftest"
		t.map_id = String(args.get("map", Maps.DEFAULT))
		t.seed_value = int(args.get("seed", 42))
		add_child(t)
	elif args.has("shots"):
		var sh := Shots.new()
		sh.name = "Shots"
		sh.out_dir = String(args["shots"]) if args["shots"] is String else "user://shots"
		sh.map_id = String(args.get("map", Maps.DEFAULT))
		sh.seed_value = int(args.get("seed", 42))
		add_child(sh)
	elif args.has("nettest-host") or args.has("nettest-join"):
		var n := NetTest.new()
		n.name = "NetTest"
		var j = args.get("nettest-join", "")
		n.join_address = j if j is String else ""
		add_child(n)
	elif args.has("map") or args.has("seed") or args.has("solo"):
		Net.play_solo()
		Net.start_run({"map": String(args.get("map", Maps.DEFAULT)), "seed": int(args.get("seed", 0))})
		if args.has("stepprobe"):
			add_child(StepProbe.new())
		if args.has("hazardshots"):
			var hs := HazardShots.new()
			hs.out_dir = String(args["hazardshots"]) if args["hazardshots"] is String else "/tmp/hazards"
			add_child(hs)
		if args.has("uibgshots"):
			var ub := UiBgShots.new()
			ub.out_dir = String(args["uibgshots"]) if args["uibgshots"] is String else "/tmp/uibg"
			add_child(ub)
		if args.has("uishots"):
			var us := UiShots.new()
			us.out_dir = String(args["uishots"]) if args["uishots"] is String else "/tmp/ui"
			add_child(us)
		if args.has("lookshots"):
			var ls := LookShots.new()
			ls.out_dir = String(args["lookshots"]) if args["lookshots"] is String else "/tmp/looks"
			add_child(ls)
		if args.has("courseshots"):
			var cs := CourseShots.new()
			cs.out_dir = String(args["courseshots"]) if args["courseshots"] is String else "/tmp/course"
			add_child(cs)
		if args.has("messshots"):
			var ms := MessShots.new()
			ms.out_dir = String(args["messshots"]) if args["messshots"] is String else "/tmp/mess"
			add_child(ms)
		if args.has("armshots"):
			var a := ArmShots.new()
			a.out_dir = String(args["armshots"]) if args["armshots"] is String else "/tmp/arms"
			add_child(a)
	else:
		_show_menu()


func _start_run(cfg: Dictionary) -> void:
	_clear()
	run = Run.new()
	run.name = "Run"
	add_child(run)
	run.setup(cfg)


func _show_menu() -> void:
	_clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if args.has("selftest") or args.has("maptest") or args.has("shots") or args.has("nettest-host") or args.has("nettest-join"):
		return
	menu = Menu.new()
	menu.name = "Menu"
	add_child(menu)


func _clear() -> void:
	if run:
		run.name = "OldRun"   # free the name now so the next run gets the same node path
		run.queue_free()
		run = null
	if menu:
		menu.queue_free()
		menu = null


# --- setup ---------------------------------------------------------------

## Open maximised when playing, so the UI (which scales with the window) is a sensible size,
## including on high-DPI screens where a 1600x900-pixel window is tiny. Tests and the
## screenshot tour keep the fixed size.
func _fit_window() -> void:
	if DisplayServer.get_name() == "headless" or args.has("shots") or args.has("selftest") or args.has("maptest") \
			or args.has("armshots") or args.has("hazardshots") or args.has("messshots") or args.has("courseshots") or args.has("lookshots") or args.has("uibgshots") or args.has("uishots"):
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s := a.trim_prefix("--")
		if "=" in s:
			var kv := s.split("=", true, 1)
			args[kv[0]] = kv[1]
		else:
			args[s] = true


func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"grab": [KEY_E, MOUSE_BUTTON_RIGHT],
		"scramble": [KEY_SHIFT],
		"dive": [KEY_F],
		"slide": [KEY_C, KEY_CTRL],
		"brace": [KEY_Q],
		"throw": [KEY_R, MOUSE_BUTTON_LEFT],
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			if k == MOUSE_BUTTON_RIGHT or k == MOUSE_BUTTON_LEFT:
				var mb := InputEventMouseButton.new()
				mb.button_index = k
				InputMap.action_add_event(action, mb)
			else:
				var ev := InputEventKey.new()
				ev.physical_keycode = k
				InputMap.action_add_event(action, ev)
