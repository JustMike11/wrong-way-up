class_name UiBgShots
extends Node
## `godot -- --map=big_slide --seed=42 --uibgshots=DIR`: clean backgrounds (no HUD) for UI
## mockups: the slide from the pool, first person mid-climb, and the start pool with mates.

var out_dir := "/tmp/uibg"


func _ready() -> void:
	Cosmetics.save_path = "user://uibg_wardrobe.cfg"
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in 4:
		await get_tree().process_frame
	var run := get_parent().get_node("Run") as Run
	for c in run.get_children():
		if c is CanvasLayer:
			c.visible = false
	var me := run.local
	me.use_input = false
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 4000
	run.add_child(cam)
	var base := run.slide.spawn
	# Mates in the pool, different looks.
	for i in 3:
		var c := Player.new()
		c.name = "P%d" % (i + 2)
		c.owner_peer = i + 2
		c.is_local = true
		c.has_camera = false
		c.use_input = false
		c.colour = Net.COLOURS[i + 1]
		c.slide = run.slide
		c.look = LookShots.LINEUP[[2, 4, 7][i]]
		run.add_child(c)
		c.teleport(base + Vector3(-1.5 + i * 1.5, 0, -2.5))
		c.yaw = PI
	await _frames(40)
	cam.look_at_from_position(base + Vector3(-6, 5, -14), base + Vector3(0, 14, 40))
	cam.current = true
	await _save("menu_bg")
	cam.look_at_from_position(base + Vector3(0, 1.3, 2.5), base + Vector3(0, 1.0, -2.5))
	await _save("lobby_bg")
	# First person on a ridged ramp in zone 1.
	var seg: Dictionary = {}
	for s in run.slide.segments:
		if s.zone == 1 and s.ridges and s.kind == "straight":
			seg = s
			break
	if seg.is_empty():
		seg = run.slide.segments[20]
	me.teleport(Vector3(seg.a).lerp(seg.b, 0.4) + seg.normal * 0.3)
	var up: Vector3 = (Vector3(seg.b) - Vector3(seg.a)).normalized()
	me.yaw = atan2(-up.x, -up.z)
	me.pitch = 0.15
	me.camera.current = true
	for i in 12:
		await get_tree().physics_frame
		me.velocity = Vector3.ZERO
	await _save("hud_bg")
	print("UIBG done")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
