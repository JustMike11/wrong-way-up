class_name UiShots
extends Node
## `godot -- --map=big_slide --seed=42 --uishots=DIR`: the UI in the real game, ~1 min.
## hud (first person mid-climb with three mates ahead, a camp banner), hud_low (low grip, a
## prompt, holding a ball), pause, then the main menu, the lobby and the wardrobe.

var out_dir := "/tmp/ui"


func _ready() -> void:
	Cosmetics.save_path = "user://uishots_wardrobe.cfg"
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in 4:
		await get_tree().process_frame
	var run := get_parent().get_node("Run") as Run
	var me := run.local
	me.display_name = "Mike"
	me.use_input = false
	# First person on a ridged ramp in zone 1.
	var seg: Dictionary = {}
	for s in run.slide.segments:
		if s.zone == 1 and s.ridges and s.kind == "straight":
			seg = s
			break
	if seg.is_empty():
		seg = run.slide.segments[20]
	var a := Vector3(seg.a)
	var up := (Vector3(seg.b) - a).normalized()
	me.teleport(a.lerp(Vector3(seg.b), 0.25) + seg.normal * 0.3)
	me.yaw = atan2(-up.x, -up.z)
	me.pitch = 0.12
	# Mates further up the same ramp.
	var names := ["Priya", "Tomás", "Ade"]
	for i in 3:
		var c := Player.new()
		c.name = "P%d" % (i + 2)
		c.owner_peer = i + 2
		c.is_local = true
		c.has_camera = false
		c.use_input = false
		c.display_name = names[i]
		c.colour = Net.COLOURS[(i + 1) % Net.COLOURS.size()]
		c.slide = run.slide
		c.look = LookShots.LINEUP[[2, 4, 7][i]]
		run.add_child(c)
		run.climbers[c.owner_peer] = c
		run.progress[c.owner_peer] = 0
		var at: Vector3 = me.global_position + up * [7.0, 12.0, 17.0][i] + (seg.right as Vector3) * [-1.8, 0.6, 2.2][i]
		c.teleport(at)
		c.yaw = me.yaw
	run.progress[me.owner_peer] = 0
	run.elapsed = 768
	_run = run
	for c in run.climbers.values():
		_spots[c] = c.global_position
	me.grip = 72
	await _hold(12)
	run.announce.emit("Team camp: Sprinkler Fields")
	await _hold(20)
	await _save("hud")
	me.grip = 22
	me.held_ball = 0
	await _hold(6)
	await _save("hud_low")
	me.held_ball = -1
	me.use_input = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _hold(4)
	await _save("pause")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# The menu.
	get_parent().call("_show_menu")
	await _frames(30)
	var menu: CanvasLayer = get_parent().menu
	await _save("menu")
	menu.preview_lobby({1: {"name": "Mike", "colour": Net.COLOURS[1]}, 2: {"name": "Priya", "colour": Net.COLOURS[0]},
		3: {"name": "Tomás", "colour": Net.COLOURS[2]}, 4: {"name": "Ade", "colour": Net.COLOURS[3]}})
	await _frames(6)
	await _save("lobby")
	menu.call("_refresh")
	menu.open_wardrobe()
	await _frames(20)
	await _save("wardrobe")
	print("UISHOTS done")
	get_tree().quit()


var _run: Run
var _spots := {}


## Wait n physics frames, keeping everyone where they were put (and grip where it was).
func _hold(n: int) -> void:
	var g := _run.local.grip
	for i in n:
		await get_tree().physics_frame
		for c in _spots:
			c.teleport(_spots[c])
		_run.local.grip = g


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("saved ", name)
