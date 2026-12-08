extends Node
## Screenshot tour for progress images:  godot -- --shots=<dir> [--map=<id>] [--seed=<n>]
## Needs a display (on a headless box: xvfb-run ... --rendering-driver opengl3).
## Starts a solo run, adds two stand-in teammates, then saves one PNG per viewpoint.

var out_dir := "user://shots"
var map_id := Maps.DEFAULT
var seed_value := 42
var _cam: Camera3D


func _ready() -> void:
	_tour.call_deferred()


func _tour() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	Net.play_solo()
	Net.start_run({"map": map_id, "seed": seed_value})
	await _frames(3)
	var run := get_parent().get_node("Run") as Run
	var me := run.local
	me.use_input = false
	var slide := run.slide

	# Stand-in teammates so the shots show other climbers.
	var mates: Array[Player] = []
	for i in 2:
		var m := Player.new()
		m.is_local = false
		m.display_name = ["Sam", "Alex"][i]
		m.colour = Net.COLOURS[i + 1]
		m.name = "Mate%d" % i
		run.add_child(m)
		mates.append(m)

	_cam = Camera3D.new()
	_cam.fov = 60
	run.add_child(_cam)
	var top := slide.summit
	var mid := (slide.spawn + top) / 2

	# 1. The whole slide, from low down and off to one side.
	_look(slide.spawn + Vector3(70, 25, -60), mid + Vector3(0, -20, 0))
	await _shot("01_whole_slide")

	# 2. From the splash pool, looking up the slide.
	_look(slide.spawn + Vector3(-9, 3, -12), slide.spawn + Vector3(0, 12, 30))
	_put(mates[0], slide.spawn + Vector3(-2, 0, 2), PI)
	_put(mates[1], slide.spawn + Vector3(2, 0, 1), PI)
	await _shot("02_bottom_looking_up")

	# 3. A teammate hanging on a ridge, seen from beside the slide.
	var seg := _ridged(slide)
	var ridges: Array = seg.grabs.filter(func(g): return g.kind == "ridge")
	var r: GrabLine = ridges[min(1, ridges.size() - 1)]
	_put(mates[0], r.hang_point(-1.0), PI)
	_put(mates[1], r.top_point(1.5) - r.downhill * 2.0, PI)
	_look(r.global_position + Vector3(9, 5, -6), r.global_position)
	await _shot("03_hanging_on_a_ridge")

	# 4. First person: hanging on that ridge yourself (with the HUD).
	run.remove_child(_cam)
	me.teleport(r.hang_point(1.5))
	me.grab_held = true
	await _frames(10)
	me.pitch = 0.35
	await _shot("04_first_person_hanging")

	# 5. First person on a wet slope, looking up at a teammate.
	me.reset_intent()
	_put(mates[0], seg.a.lerp(seg.b, 0.7) + seg.normal * 0.05, 0.0)
	me.teleport(seg.a.lerp(seg.b, 0.35) + seg.normal * 0.3)
	me.pitch = 0.1
	await _frames(5)
	await _shot("05_first_person_climbing")

	# 6. A camp (checkpoint) from above.
	if slide.camps.size() > 0:
		run.add_child(_cam)
		var camp: Vector3 = slide.camps[0].respawn
		_look(camp + Vector3(12, 14, -14), camp)
		_cam.current = true
		await _shot("06_camp")

	print("SHOTS saved to %s" % ProjectSettings.globalize_path(out_dir))
	get_tree().quit(0)


func _look(from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true


func _put(p: Player, pos: Vector3, yaw: float) -> void:
	p.global_position = pos
	p.rotation.y = yaw


func _ridged(slide: SlideBuilder) -> Dictionary:
	for s in slide.segments:
		if s.grabs.filter(func(g): return g.kind == "ridge").size() >= 3 and s.surface == "wet":
			return s
	for s in slide.segments:
		if s.grabs.filter(func(g): return g.kind == "ridge").size() >= 2:
			return s
	return slide.segments[0]


func _shot(file: String) -> void:
	await _frames(8)
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(file + ".png"))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
