class_name ArmShots
extends Node
## `godot -- --map=big_slide --seed=42 --armshots=DIR` (needs a display): quick first-person
## screenshots of the arms in each pose, for tuning them without the full tour.

var out_dir := "/tmp/arms"
var run: Run
var p: Player


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in 4:
		await get_tree().process_frame
	run = get_parent().get_node("Run") as Run
	p = run.local
	p.use_input = false
	var flat := run.slide.spawn
	var ridged := {}
	for sg in run.slide.segments:
		if sg.ridges and sg.grabs.size() > 2:
			ridged = sg
			break
	var line: GrabLine = ridged.grabs[1]
	var up_yaw := atan2(line.downhill.x, line.downhill.z)

	# Standing on flat ground.
	p.teleport(flat)
	p.yaw = 0.0
	p.pitch = -0.1
	await _frames(40)
	await _shot("1_stand")
	# Walking.
	p.input_dir = Vector2(0, 1)
	await _frames(25)
	await _shot("2_walk")
	p.input_dir = Vector2.ZERO
	# Grabby hands (E, nothing to grab).
	p.teleport(flat)
	p.grab_held = true
	await _frames(25)
	await _shot("3_grabby")
	p.grab_held = false
	# Reaching for a ridge from below it.
	p.teleport(line.hang_point(0.0) + line.downhill * 0.6 + line.normal * 0.2)
	p.yaw = up_yaw
	p.pitch = -0.15
	p.input_dir = Vector2(0, 1)
	p.grab_held = true
	await _frames(6)
	await _shot("4_reach")
	# Hanging on it.
	await _frames(40)
	p.input_dir = Vector2.ZERO
	p.pitch = -0.2
	await _frames(20)
	await _shot("5_hang")
	p.grab_held = false
	p._let_go(true)
	# Sliding.
	await _frames(25)
	p.pitch = 0.0
	await _shot("6_slide")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("ARMSHOT %s" % name)
