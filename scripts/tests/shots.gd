extends Node
## Screenshot tour for progress images:  godot -- --shots=<dir> [--map=<id>] [--seed=<n>]
## Needs a display (on a headless box: xvfb-run ... --rendering-driver opengl3).
## Starts a solo run, adds two stand-in teammates, then saves one PNG per viewpoint.

var out_dir := "user://shots"
var map_id := Maps.DEFAULT
var seed_value := 42
var _cam: Camera3D
var run: Run
var slide: SlideBuilder
var me: Player
var mates: Array[Player] = []


func _ready() -> void:
	_tour.call_deferred()


func _tour() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	Net.play_solo()
	Net.start_run({"map": map_id, "seed": seed_value})
	await _frames(3)
	run = get_parent().get_node("Run") as Run
	me = run.local
	me.use_input = false
	slide = run.slide

	# Stand-in teammates so the shots show other climbers.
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
	_cam.far = 2000
	run.add_child(_cam)
	_park_mates()

	# 1. The whole route from far off.
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for sg in slide.segments:
		lo = lo.min(sg.a)
		hi = hi.max(sg.b)
	var centre := (lo + hi) / 2
	var size := (hi - lo).length()
	_third(centre + Vector3(1.0, 0.35, -0.6).normalized() * size * 1.0, centre)
	await _shot("01_whole_route")

	# 2. From the splash pool, looking up.
	var first: Dictionary = slide.segments[0]
	_third(slide.spawn + Vector3(-6, 3, -10), first.b + Vector3.UP * 4)
	_put(mates[0], slide.spawn + Vector3(-2, -1.2, 2), PI)
	_put(mates[1], slide.spawn + Vector3(2, -1.2, 1), PI)
	await _shot("02_bottom_looking_up")
	_park_mates()

	# 3. A banked turn, from above.
	var turn := _first_kind("turn", 3)
	if not turn.is_empty():
		var tc: Vector3 = turn.b
		_third(tc + Vector3.UP * 16 - (turn.b - turn.a).normalized() * 10 + turn.right * 8, tc)
		await _shot("03_banked_turn")

	# 4. A step: Sam braces at the foot, Alex hangs on the lip, Sam's about to be climbed.
	if not slide.steps.is_empty():
		var st: Dictionary = slide.steps[0]
		var lip: GrabLine = st.lip
		var base: Vector3 = lip.global_position + Vector3.DOWN * float(st.height) - lip.climb * 0.9
		_put(mates[0], base - lip.axis * 1.2, PI)
		_crouch(mates[0], true)
		_put(mates[1], lip.hang_point(1.2), PI)
		_hang_pose(mates[1], true)
		_third(lip.global_position - lip.climb * 9.0 + lip.axis * 5.0 + Vector3.UP * 1.5, lip.global_position + Vector3.DOWN * 1.0)
		await _shot("04_step")
		_crouch(mates[0], false)
		_hang_pose(mates[1], false)
		_park_mates()

	# 5. A split: steep chute on one side, ridged steps lane on the other.
	if not slide.splits.is_empty():
		var sp: Dictionary = slide.splits[0]
		var fwd: Vector3 = sp.fwd
		var fork: Vector3 = sp.fork
		var merge: Vector3 = sp.merge
		var chute: Dictionary = sp.chute
		_put(mates[0], chute.a.lerp(chute.b, 0.45), PI)
		var lane: Dictionary = sp.steps[0]
		_put(mates[1], lane.a.lerp(lane.b, 0.6), PI)
		_third(fork - fwd * 8.0 + Vector3.UP * 7.0, fork.lerp(merge, 0.55))
		await _shot("05_split")
		_park_mates()

	# 6. The spiral tube zone from outside (if this map has one).
	var tube_zone := -1
	for zi in slide.map.zones.size():
		if slide.map.zones[zi].tube:
			tube_zone = zi
	if tube_zone >= 0:
		var tlo := Vector3.INF
		var thi := -Vector3.INF
		for sg in slide.segments:
			if sg.zone == tube_zone:
				tlo = tlo.min(sg.a)
				thi = thi.max(sg.b)
		var tcen := (tlo + thi) / 2
		_third(tcen + Vector3(1, 0.5, -1).normalized() * maxf((thi - tlo).length() * 1.1, 30.0), tcen)
		await _shot("06_spiral_tube")

	# 7. First person at the foot of a split, choosing a lane.
	if not slide.splits.is_empty():
		var sp2: Dictionary = slide.splits[0]
		_first_person(Vector3(sp2.fork) + Vector3(sp2.fwd) * 1.0, Vector3(sp2.fwd), 0.25)
		await _frames(6)
		await _shot("07_first_person_split")

	# 8. A chain: Sam hangs on a ridge, Alex hangs on Sam.
	var seg := _ridged()
	var ridges: Array = seg.grabs.filter(func(g): return g.kind == "ridge")
	if ridges.size() > 0:
		var r: GrabLine = ridges[min(1, ridges.size() - 1)]
		var side: Vector3 = seg.right
		_put(mates[0], r.hang_point(0.0), PI)
		_put(mates[1], r.hang_point(0.0) + r.downhill * Player.HANG_BELOW_PLAYER, PI)
		_hang_pose(mates[0], true)
		_hang_pose(mates[1], true)
		_third(r.global_position + side * 5.0 + r.downhill * 4.0 + Vector3.UP * 6.0, r.global_position + r.downhill * 1.2)
		await _shot("08_chain")
		_hang_pose(mates[0], false)
		_hang_pose(mates[1], false)

		# 9. First person: about to jump off Sam, who's bracing (HUD prompt).
		var mid_seg: Vector3 = seg.a.lerp(seg.b, 0.5)
		_put(mates[0], mid_seg, _yaw_up(seg))
		_crouch(mates[0], true)
		mates[0].net_flags = Player.Flag.BRACING
		_put(mates[1], slide.spawn + Vector3(30, 0, 0), 0.0)
		_first_person(mid_seg - (seg.b - seg.a).normalized() * 0.6 + seg.normal * 0.2, -r.downhill, -0.25)
		await _frames(6)
		await _shot("09_first_person_boost")
		mates[0].net_flags = 0
		_crouch(mates[0], false)
		_park_mates()

	# 10. A camp from above.
	if slide.camps.size() > 0:
		var camp: Vector3 = slide.camps[0].respawn
		var h: Vector3 = slide.camps[0].heading
		_third(camp - h * 14 + Vector3.UP * 12 + h.cross(Vector3.UP) * 10, camp)
		await _shot("10_camp")

	# 11. The splash pool: water, rings, lifeguard chair, umbrellas.
	var pool: Dictionary = slide.platforms[0]
	var pc: Vector3 = pool.centre
	_third(pc + Vector3(7, 2.5, -9), pc + Vector3(0, 0.5, 1))
	await _shot("11_pool")

	# 12. A camp: flags, sign, umbrella, rings.
	for pl in slide.platforms:
		if pl.kind == "camp":
			var cc: Vector3 = pl.centre
			var ch: Vector3 = pl.heading
			_third(cc - ch * 9.0 + ch.cross(Vector3.UP) * 6.0 + Vector3.UP * 3.0, cc + Vector3.UP * 1.5)
			await _shot("12_camp_props")
			break

	# 13. A waterfall pouring down a step, with spray.
	for st in slide.steps:
		var lp: GrabLine = st.lip
		if slide.map.zones[st.zone].surfaces.has("wet"):
			var foot: Vector3 = lp.global_position + Vector3.DOWN * float(st.height)
			_third(foot - lp.climb * 6.0 + lp.axis * 3.0 + Vector3.UP * 1.6, foot + Vector3.UP * float(st.height) * 0.5)
			await _shot("13_waterfall_step")
			break

	# 14. A giant prop floating beside the route.
	var dressing := slide.get_node_or_null("Dressing") as Dressing
	if dressing and dressing.sky_things.size() > 0:
		var thing: Node3D = dressing.sky_things[min(1, dressing.sky_things.size() - 1)]
		var tp := thing.global_position
		_third(tp + Vector3(14, 6, 14), tp + Vector3.UP * 1.5)
		await _shot("14_sky_prop")

	# 15. First person on a wet ramp: flowing water.
	var wet := _first_wet()
	if not wet.is_empty():
		_first_person(Vector3(wet.a).lerp(wet.b, 0.2) + Vector3(wet.normal) * 0.2, Vector3(wet.b) - Vector3(wet.a), -0.35)
		await _frames(6)
		await _shot("15_first_person_water")

	# 16. A wide open section from above and behind: bumps, islands, nets to pick a route through.
	var wide := _middle_of("wide")
	if not wide.is_empty():
		var wa: Vector3 = wide.a
		var wb: Vector3 = wide.b
		var wf := (wb - wa).normalized()
		_put(mates[0], wa.lerp(wb, 0.3) + Vector3(wide.right) * 3.0, _yaw_up(wide))
		_put(mates[1], wa.lerp(wb, 0.45) - Vector3(wide.right) * 2.0, _yaw_up(wide))
		_third(wa - wf * 10.0 + Vector3.UP * 9.0, wa.lerp(wb, 0.55))
		await _shot("16_wide_section")
		# 17. First person at the bottom of it.
		_first_person(wa + Vector3(wide.normal) * 0.2 - wf * 1.0, wf, -0.15)
		await _frames(6)
		await _shot("17_first_person_wide")
		_park_mates()

	# 18. A pinch: the slide narrows to one steep gap.
	var pinch := _middle_of("pinch")
	if not pinch.is_empty():
		var pa: Vector3 = pinch.a
		var pb: Vector3 = pinch.b
		var pf := (pb - pa).normalized()
		_third(pa - pf * 16.0 + Vector3.UP * 6.0 + Vector3(pinch.right) * 4.0, pa.lerp(pb, 0.5))
		await _shot("18_pinch")

	# 19. Features on a plain ramp, close up: the ramp with the most of them.
	var busiest := {}
	for sg in slide.segments:
		if sg.kind == "straight" and sg.surface != "dry" and not slide.map.zones[sg.zone].tube and sg.get("features", []).size() > busiest.get("features", []).size():
			busiest = sg
	if not busiest.is_empty():
		var fa: Vector3 = busiest.a
		var fb: Vector3 = busiest.b
		var ff := (fb - fa).normalized()
		_put(mates[0], fa.lerp(fb, 0.35) + Vector3(busiest.normal) * 0.1, _yaw_up(busiest))
		_third(fa - Vector3(ff.x, 0, ff.z).normalized() * 6.0 + Vector3.UP * 7.0, fa.lerp(fb, 0.5))
		await _shot("19_ramp_features")
		_park_mates()

	# 21. Big red balls: Sam mid-bounce, Alex in the pool.
	for wo in slide.wipeouts:
		if wo.kind == "balls":
			var bf: Vector3 = wo.fwd
			var bs: Vector3 = wo.start
			var b1: Vector3 = wo.balls[1]
			_put(mates[0], b1 + Vector3.UP * 2.2, atan2(-bf.x, -bf.z) + PI)
			_put(mates[1], Vector3(b1.x, float(wo.pool_y) + 0.1, b1.z) - bf * 1.6 + bf.cross(Vector3.UP) * 1.5, PI)
			_third(bs - bf * 5.0 + Vector3.UP * 4.5 + bf.cross(Vector3.UP) * 3.0, b1 + Vector3.UP * 0.5)
			await _shot("21_big_balls")
			_park_mates()
			break

	# 22. Sweeper arena from above and behind, Sam about to jump the arm.
	for wo in slide.wipeouts:
		if wo.kind == "sweeper":
			var sc: Vector3 = wo.centre
			var sf: Vector3 = wo.fwd
			_put(mates[0], sc - sf * 3.5 + sf.cross(Vector3.UP) * 1.5, atan2(-sf.x, -sf.z) + PI)
			_third(sc - sf * 12.0 + Vector3.UP * 7.0, sc)
			await _shot("22_sweeper")
			_park_mates()
			break

	# 23. First person, hanging on a ridge: your hands on it.
	var rs := _ridged()
	if not rs.is_empty() and not rs.grabs.is_empty():
		var rl: GrabLine = rs.grabs[rs.grabs.size() / 2]
		me.teleport(rl.hang_point(0.0))
		me.grip = Player.MAX_GRIP
		me.grab_held = true
		await _frames(20)
		me.yaw = atan2(-rl.climb.x, -rl.climb.z) if rl.kind == "lip" else atan2(rl.downhill.x, rl.downhill.z)
		me.pitch = 0.05
		me.camera.current = true
		await _frames(25)
		await _shot("23_fp_hanging")
		me.grab_held = false
		me._let_go(false)
		await _frames(3)

	# 24. First person, reaching for a step's lip from below.
	if not slide.steps.is_empty():
		var sl: GrabLine = slide.steps[0].lip
		var foot := sl.global_position + Vector3.DOWN * float(slide.steps[0].height) - sl.climb.normalized() * 0.9
		me.teleport(foot + Vector3.UP * 0.3)
		me.yaw = atan2(-sl.climb.x, -sl.climb.z)
		me.pitch = 0.35
		me.grab_held = true
		me.camera.current = true
		await _frames(3)
		await _shot("24_fp_reach")
		await _frames(30)
		me.pitch = 0.15
		await _frames(2)
		await _shot("24b_fp_hang_lip")
		me.grab_held = false

	# 25. Teammates close up: Sam hanging on a ridge, Alex bracing, both in their colours.
	if not rs.is_empty() and not rs.grabs.is_empty():
		var g: GrabLine = rs.grabs[rs.grabs.size() / 2]
		var ra: Vector3 = rs.a
		var rb: Vector3 = rs.b
		var upr := (rb - ra).normalized()
		_put(mates[0], g.hang_point(-0.8), _yaw_up(rs))
		_hang_pose(mates[0], true)
		_put(mates[1], g.hang_point(0.0) - upr * 2.2 + Vector3(rs.right) * 1.6 + Vector3(rs.normal) * 0.05, _yaw_up(rs))
		_crouch(mates[1], true)
		_third(g.point(0.0) - upr * 7.5 + Vector3(rs.normal) * 2.2 + Vector3(rs.right) * 0.8, g.point(0.0) - upr * 1.6)
		await _frames(3)
		await _shot("25_teammates_close")
		_hang_pose(mates[0], false)
		_crouch(mates[1], false)
		_park_mates()

	# 20. Each zone's floor skin, first person on its longest plain ramp.
	for zi in slide.map.zones.size():
		var zs := {}
		for sg in slide.segments:
			if sg.zone == zi and sg.kind in ["straight", "wide"] and sg.get("features", []).size() <= 2 \
					and (zs.is_empty() or Vector3(sg.a).distance_to(sg.b) > Vector3(zs.a).distance_to(zs.b)):
				zs = sg
		if zs.is_empty():
			continue
		var za: Vector3 = zs.a
		var zb: Vector3 = zs.b
		_first_person(za.lerp(zb, 0.1) + Vector3(zs.normal) * 0.2, zb - za, -0.3)
		await _frames(6)
		await _shot("20_skin_zone%d_%s" % [zi + 1, slide.map.zones[zi].id])

	print("SHOTS saved to %s" % ProjectSettings.globalize_path(out_dir))
	get_tree().quit(0)


## Third-person camera (the free one).
func _third(from: Vector3, at: Vector3) -> void:
	if _cam.get_parent() == null:
		run.add_child(_cam)
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true


## First person: the player's own camera and HUD, looking along `look`.
func _first_person(pos: Vector3, look: Vector3, pitch: float) -> void:
	if _cam.get_parent():
		run.remove_child(_cam)
	me.teleport(pos)
	me.yaw = atan2(-look.x, -look.z)
	me.pitch = pitch
	me.camera.current = true


func _put(p: Player, pos: Vector3, yaw: float) -> void:
	p.global_position = pos
	p.rotation.y = yaw


func _park_mates() -> void:
	for i in mates.size():
		_put(mates[i], Vector3(500 + i * 5, -40, 0), 0.0)


func _yaw_up(seg: Dictionary) -> float:
	var up: Vector3 = seg.b - seg.a
	return atan2(-up.x, -up.z) + PI


## Stand-ins have no network state: set their flags so they pose (and the HUD reads them).
func _hang_pose(p: Player, on: bool) -> void:
	p.net_flags = Player.Flag.HANGING if on else 0
	p._pose_body()


func _crouch(p: Player, on: bool) -> void:
	p.net_flags = Player.Flag.BRACING if on else 0
	p._pose_body()


func _first_kind(kind: String, min_zone := 0) -> Dictionary:
	for zone in range(min_zone, -1, -1):
		for sg in slide.segments:
			if sg.kind == kind and sg.zone >= zone:
				return sg
	return {}


## The long middle stretch of the first wide / pinch piece.
func _middle_of(kind: String) -> Dictionary:
	var best := {}
	for sg in slide.segments:
		if sg.kind == kind and (best.is_empty() or Vector3(sg.a).distance_to(sg.b) > Vector3(best.a).distance_to(best.b)):
			best = sg
		elif not best.is_empty() and sg.kind != kind:
			break
	return best


func _first_wet() -> Dictionary:
	for sg in slide.segments:
		if sg.surface == "wet" and sg.kind == "straight" and Vector3(sg.a).distance_to(sg.b) > 10.0:
			return sg
	return {}


func _ridged() -> Dictionary:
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
