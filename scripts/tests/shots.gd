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
		m.owner_peer = 100 + i
		m.slide = slide
		run.add_child(m)
		run.climbers[m.owner_peer] = m
		run.progress[m.owner_peer] = -1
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
	_hang_pose(mates[0], true)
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
	_hang_pose(mates[0], false)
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

	# --- Co-op poses (stand-ins posed by hand; flags drive their HUD / crouch) ---
	if _cam.get_parent() == null:
		run.add_child(_cam)
	var down: Vector3 = r.downhill
	var side := Vector3.RIGHT

	# 7. A chain: Sam hangs on a ridge, Alex hangs on Sam's legs.
	_put(mates[0], r.hang_point(0.0), PI)
	_put(mates[1], r.hang_point(0.0) + down * Player.HANG_BELOW_PLAYER, PI)
	_hang_pose(mates[0], true)
	_hang_pose(mates[1], true)
	me.teleport(slide.spawn)
	_look(r.global_position + side * 5.0 + down * 4.0 + Vector3.UP * 6.0, r.global_position + down * 1.2)
	await _shot("07_chain")

	# 8. Boost: Sam braces on the slope, Alex is in the air above him.
	var mid_seg: Vector3 = seg.a.lerp(seg.b, 0.5)
	_hang_pose(mates[0], false)
	_hang_pose(mates[1], false)
	_put(mates[0], mid_seg, PI)
	_crouch(mates[0], true)
	_put(mates[1], mid_seg - down * 1.2 + Vector3.UP * 1.8, PI)
	_look(mid_seg + side * 5.0 + down * 5.0 + Vector3.UP * 6.0, mid_seg + Vector3.UP * 1.0)
	await _shot("08_boost")

	# 9. First person: about to jump off Sam (HUD prompt).
	mates[0].net_flags = Player.Flag.BRACING
	_put(mates[1], slide.spawn + Vector3(30, 0, 0), 0.0)
	run.remove_child(_cam)
	me.teleport(mid_seg + down * 0.6 + seg.normal * 0.2)
	me.pitch = -0.25
	await _frames(6)
	await _shot("09_first_person_boost")
	mates[0].net_flags = 0
	_crouch(mates[0], false)

	# 10. Haul: Sam on camp 1 reaching down, Alex hanging on the lip.
	var lip := _camp_lip(slide, 0)
	if lip:
		run.add_child(_cam)
		me.teleport(slide.spawn)
		_put(mates[0], lip.point(0.0) - lip.downhill * 0.8, 0.0)
		_put(mates[1], lip.hang_point(0.4), PI)
		_hang_pose(mates[1], true)
		_look(lip.global_position + side * 4.0 + lip.downhill * 6.0 + Vector3.UP * 5.0, lip.global_position)
		await _shot("10_haul")

	print("SHOTS saved to %s" % ProjectSettings.globalize_path(out_dir))
	get_tree().quit(0)


func _look(from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true


func _put(p: Player, pos: Vector3, yaw: float) -> void:
	p.global_position = pos
	p.rotation.y = yaw


## Stand-ins have no network state: set their flags so they pose (and the HUD reads them).
func _hang_pose(p: Player, on: bool) -> void:
	p.net_flags = Player.Flag.HANGING if on else 0
	p._pose_body()


func _crouch(p: Player, on: bool) -> void:
	if p._body:
		p._body.scale.y = 0.65 if on else 1.0


func _camp_lip(slide: SlideBuilder, zone: int) -> GrabLine:
	var last: Dictionary = {}
	for sg in slide.segments:
		if sg.zone == zone:
			last = sg
	for g in last.get("grabs", []):
		if g.kind == "lip":
			return g
	return null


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
