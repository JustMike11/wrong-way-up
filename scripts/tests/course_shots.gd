class_name CourseShots
extends Node
## `godot -- --map=big_slide --seed=42 --courseshots=DIR` (needs a display), ~1 min: the shared
## course kit. Rollers (blind from the foot of a rise, the reveal at the crest, side on) and a
## three-way route fork (from the fork ledge, from above).

var out_dir := "/tmp/course"
var run: Run
var me: Player
var cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in 4:
		await get_tree().process_frame
	run = get_parent().get_node("Run") as Run
	me = run.local
	me.use_input = false
	cam = Camera3D.new()
	cam.fov = 65
	cam.far = 3000
	run.add_child(cam)
	var slide := run.slide

	var ro: Dictionary = {}
	for r in slide.rollers:
		if r.crests.size() >= 2 and not slide.map.zones[r.zone].tube:
			ro = r
			break
	if not ro.is_empty():
		var fwd: Vector3 = ro.fwd
		var yaw := atan2(-fwd.x, -fwd.z)   # face up the course
		# First person at the foot of the second rise: all you see is the rise and sky.
		await _fp("rollers_blind", ro.feet[1] - fwd * 1.5 + Vector3.UP * 0.2, yaw, 0.12)
		# At the crest: the valley (and whatever's in it) shows.
		await _fp("rollers_crest", ro.crests[0] + Vector3.UP * 0.2, yaw, -0.25)
		# Side on, the whole profile.
		var mid: Vector3 = (Vector3(ro.start) + Vector3(ro.end)) / 2.0
		var side := Vector3.UP.cross(fwd).normalized()
		await _shot("rollers_side", mid + side * 18.0 + Vector3.UP * 3.0 - fwd * 4.0, mid)
	else:
		print("COURSESHOT no rollers on this seed")

	if not slide.routes.is_empty():
		var rt: Dictionary = slide.routes[0]
		var fwd: Vector3 = rt.fwd
		var fork: Vector3 = rt.fork
		var merge: Vector3 = rt.merge
		await _shot("routes_fork", fork - fwd * 6.0 + Vector3.UP * 5.0, fork.lerp(merge, 0.55))
		var mid := fork.lerp(merge, 0.5)
		await _shot("routes_above", mid - fwd * 16.0 + Vector3.UP * 26.0 + Vector3.UP.cross(fwd) * 10.0, mid)
		print("COURSESHOT route lanes: %s" % ", ".join(rt.lanes))
	print("COURSESHOTS done")
	get_tree().quit()


func _fp(name: String, pos: Vector3, yaw: float, pitch: float) -> void:
	me.teleport(pos)
	me.yaw = yaw
	me.pitch = pitch
	me.camera.current = true
	for i in 12:
		await get_tree().physics_frame
		me.global_position = pos   # hold still (the slide is slippery)
		me.velocity = Vector3.ZERO
	await _save(name)


func _shot(name: String, from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at)
	cam.current = true
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("COURSESHOT %s" % name)
