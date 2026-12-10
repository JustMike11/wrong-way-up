class_name HazardShots
extends Node
## `godot -- --map=big_slide --seed=42 --hazardshots=DIR` (needs a display): a quick look at the
## first of each moving hazard, caught mid-action, from behind and above and in first person.

var out_dir := "/tmp/hazards"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in 4:
		await get_tree().process_frame
	var run := get_parent().get_node("Run") as Run
	var p := run.local
	p.use_input = false
	var hz := run.slide.hazards
	var cam := Camera3D.new()
	cam.fov = 65
	cam.far = 2000
	run.add_child(cam)
	var done := {}
	for h in hz.list:
		if done.has(h.kind):
			continue
		done[h.kind] = true
		var at: Vector3 = h.centre
		match h.kind:
			"punch":
				# Wait for it to be fully out.
				while Hazards.punch_out(h, hz.clock).x < 0.95:
					await get_tree().physics_frame
				var inward: Vector3 = h.inward
				var down: Vector3 = h.down
				var across := at + inward * float(h.reach) * 0.5
				cam.look_at_from_position(across + down * 7.0 + Vector3.UP * 3.0, across - down * 2.0)
			"cannon":
				while Hazards.cannon_ball(h, hz.clock) < float(h.length) * 0.35:
					await get_tree().physics_frame
				var dir: Vector3 = h.dir
				var side := dir.cross(Vector3.UP).normalized()
				var mid := at + dir * float(h.length) * 0.45
				cam.look_at_from_position(mid + side * 6.0 + dir * 6.0 + Vector3.UP * 4.0, at + dir * float(h.length) * 0.3)
			"sweeper":
				cam.look_at_from_position(at + Vector3(0, 7, 9), at)
		cam.current = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, h.kind])
		print("HAZARDSHOT %s" % h.kind)
	get_tree().quit()
