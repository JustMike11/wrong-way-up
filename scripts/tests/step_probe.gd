class_name StepProbe
extends Node
## `godot --headless -- --map=big_slide --seed=42 --stepprobe`
## Tries every step solo the way a player would: from 5 m down the run-up, walk (then scramble)
## up, jump near the wall holding E (again if needed), Space to pull up. Prints one line per step.
var results := []
func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var run := get_parent().get_node("Run") as Run
	var slide := run.slide
	var p := run.local
	p.use_input = false
	print("STEPS total %d" % slide.steps.size())
	for mode: String in ["walk", "scramble"]:
		for st in slide.steps:
			var lip: GrabLine = st.lip
			var foot: Vector3 = lip.global_position + Vector3.DOWN * float(st.height)
			var back := -Vector3(lip.climb)
			# Find the run-up surface 5 m back.
			var start := foot + back * 5.0 + Vector3.UP * 3.0
			var q := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * 10.0)
			var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty():
				continue
			p.teleport(Vector3(hit.position) + Vector3.UP * 1.0)
			p.grip = Player.MAX_GRIP
			p.yaw = atan2(-Vector3(lip.climb).x, -Vector3(lip.climb).z)
			p.reset_intent()
			p.input_dir = Vector2(0, 1)
			p.scramble_held = mode == "scramble"
			var jumped := false
			var outcome := "never reached the wall"
			var runup := ""
			for i in 600:
				await get_tree().physics_frame
				if runup == "" and p.is_on_floor():
					runup = "%s %.0f°" % [p.surface, p.slope_deg]
				var d := (lip.global_position - p.global_position).dot(Vector3(lip.climb).normalized()) # horizontal dist to wall
				if d < 1.0 and p.is_on_floor() and not p.is_hanging():
					p.jump_requested = true
					p.grab_held = true
					jumped = true
				if false:   # flip on to trace a run frame by frame
					print("   f%d dy=%.2f d=%.2f grip=%d hang=%s slide=%s floor=%s surf=%s vy=%.2f air=%.2f hang=%s" % [i, p.global_position.y - lip.global_position.y, d, int(p.grip), p.is_hanging(), p.sliding, p.is_on_floor(), p.surface, p.velocity.y, p._air_time, str(p.hanging)])
				if p.is_hanging():
					p.jump_requested = true
				if p.global_position.y > lip.global_position.y - 0.2 and not p.is_hanging() and p.is_on_floor():
					outcome = "OK"
					break
			if outcome != "OK" and jumped:
				outcome = "jumped, did not make it (sliding=%s grip=%d surf=%s)" % [p.sliding, int(p.grip), p.surface]
			print("STEP %s zone %d h=%.2f: %s" % [mode, int(st.zone) + 1, float(st.height), outcome + "  [run-up " + runup + "]"])
	get_tree().quit()
