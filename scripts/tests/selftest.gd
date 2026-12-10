extends Node
## Headless checks, run by main.gd:
##   --maptest   builds every map with 5 seeds and checks the course
##   --selftest  scripted checks of grip, sliding, camps and the climbing moves (solo run)
## Both print PASS / FAIL lines and exit 0 / 1.

var mode := "selftest"
var map_id := Maps.DEFAULT
var seed_value := 42
var run: Run
var slide: SlideBuilder
var player: Player


func _ready() -> void:
	Cosmetics.save_path = "user://selftest_wardrobe.cfg"   # never touch the real wardrobe
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cosmetics.save_path))
	if mode == "maptest":
		_maptest.call_deferred()
	else:
		_selftest.call_deferred()


## Build every map with several seeds and check the courses make sense.
func _maptest() -> void:
	var ok := true
	for m in Maps.all():
		var counts := {"steps": 0, "splits": 0, "segments": 0, "height": 0.0, "rollers": 0, "routes": 0}
		for s in [1, 2, 3, 42, 777]:
			var b := SlideBuilder.new()
			add_child(b)
			b.build(m, s)
			var pieces := 0
			for z in m.zones:
				pieces += z.segments
			var clash := _first_clash(b)
			var checks := {
				"has zones": m.zones.size() > 0,
				"at least one ramp per piece": b.segments.size() >= pieces,
				"one camp per zone gap": b.camps.size() == m.zones.size() - 1,
				"goes up": b.height() > 50.0,
				"camps climb": _camps_climb(b),
				"steps are climbable (jump + reach, or a boost)": b.steps.all(func(st): return st.height <= 3.4),
				"route never runs into itself%s" % clash: clash == "",
			}
			for name in checks:
				if not checks[name]:
					ok = false
					print("FAIL %s seed %d: %s" % [m.id, s, name])
			counts.steps += b.steps.size()
			counts.splits += b.splits.size()
			counts.rollers += b.rollers.size()
			counts.routes += b.routes.size()
			counts.segments += b.segments.size()
			counts.height += b.height()
			b.free()
		print("map %-14s %d zones · avg %d ramps, %.1f steps, %.1f splits, %.1f rollers, %.1f routes, %d m tall" % [
			m.id, m.zones.size(), counts.segments / 5, counts.steps / 5.0, counts.splits / 5.0,
			counts.rollers / 5.0, counts.routes / 5.0, int(counts.height / 5.0)])
		if counts.rollers == 0 or counts.routes == 0:
			ok = false
			print("FAIL %s: the course kit (rollers, routes) never shows up" % m.id)
	print("MAPTEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


## Two ramps more than 25 m apart along the route overlapping in plan within head height: the route has
## looped into itself. Returns "" or a description of the first clash.
func _first_clash(b: SlideBuilder) -> String:
	var segs := b.segments
	var along: Array[float] = []   # distance along the route to each ramp's start
	var total := 0.0
	var lane_base := {}    # route -> distance at its fork
	var lane_at := {}      # "route/lane" -> distance along that lane
	for sg in segs:
		var len := Vector3(sg.a).distance_to(sg.b)
		if sg.has("route_lane"):
			# Lanes of a fork run side by side: each starts from the fork.
			var rl: Array = sg.route_lane
			if not lane_base.has(rl[0]):
				lane_base[rl[0]] = total
			var key := "%d/%d" % [rl[0], rl[1]]
			if not lane_at.has(key):
				lane_at[key] = lane_base[rl[0]]
			along.append(lane_at[key])
			lane_at[key] += len
			if rl[1] == 0:
				total += len
			continue
		along.append(total)
		if sg.kind != "chute":   # the chute runs alongside the steps lane, not after it
			total += len
	for i in segs.size():
		var a1: Vector3 = segs[i].a
		var b1: Vector3 = segs[i].b
		var len1 := a1.distance_to(b1)
		for j in range(i + 1, segs.size()):
			var a2: Vector3 = segs[j].a
			var b2: Vector3 = segs[j].b
			var len2 := a2.distance_to(b2)
			if along[j] + len2 - along[i] < 25.0:
				continue  # close along the route: neighbours, of course they're near
			var reach := (float(segs[i].width) + float(segs[j].width)) / 2.0 + 0.5
			for t in [0.0, 0.5, 1.0]:
				var p1: Vector3 = a1.lerp(b1, t)
				for u in [0.0, 0.5, 1.0]:
					if (along[j] + u * len2) - (along[i] + t * len1) < 25.0:
						continue
					var p2: Vector3 = a2.lerp(b2, u)
					if Vector2(p1.x - p2.x, p1.z - p2.z).length() < reach and absf(p1.y - p2.y) < 3.5:
						return " (ramps %d %s and %d %s)" % [i, segs[i].kind, j, segs[j].kind]
	return ""


func _camps_climb(b: SlideBuilder) -> bool:
	var last := b.spawn.y
	for c in b.camps:
		if c.respawn.y <= last:
			return false
		last = c.respawn.y
	return b.summit.y > last


## Scripted checks of the grip / slide / climbing rules on the real course.
func _selftest() -> void:
	Net.play_solo()
	Net.start_run({"map": map_id, "seed": seed_value})
	await _frames(2)
	run = get_parent().get_node("Run") as Run
	slide = run.slide
	player = run.local
	player.use_input = false
	var results := {}
	var seg := _find_segment("wet")

	# 1. Holding on and climbing drains grip.
	_place(seg, 0.5)
	player.input_dir = Vector2(0, 1)
	await _frames(120)
	results["climbing drains grip"] = player.grip < 95.0

	# 1b. Always slippery: stand still on the slide and your feet go.
	_place(seg, 0.6)
	player.input_dir = Vector2.ZERO
	var still_y := player.global_position.y
	await _frames(60)
	results["stand still on the slide = you slide"] = player.sliding and player.global_position.y < still_y - 0.3

	# 1c. Scramble (Shift) gets you up the slope in a burst that burns grip.
	_place(seg, 0.3)
	player.input_dir = Vector2(0, 1)
	player.scramble_held = true
	var up_slope: Vector3 = (seg.b - seg.a).normalized()
	var at0 := player.global_position
	await _frames(60)
	var gained := (player.global_position - at0).dot(up_slope)
	print("  scramble: %.1f m up in 1 s, grip %d" % [gained, int(player.grip)])
	results["scramble climbs, burning grip"] = gained > 1.5 and player.grip < 90.0 and not player.sliding
	player.scramble_held = false
	player.input_dir = Vector2.ZERO

	# 2. With no grip on a wet slope you slide down.
	_place(seg, 0.8)
	player.input_dir = Vector2.ZERO
	player.grip = 0.0
	var y0 := player.global_position.y
	await _frames(240)
	results["no grip = slide down"] = player.global_position.y < y0 - 2.0

	# 3. The slide eventually stops (a ridge, ledge, camp or the pool).
	await _frames(900)
	results["slide comes to rest"] = player.velocity.length() < 1.0
	results["never below the pool"] = player.global_position.y > slide.spawn.y - 2.0

	# 3b. A long out-of-grip slide from high in zone 1 (turns, steps, splits on the way)
	# never leaves the course: no "fell off" respawn. Start well clear of camp 1, so no
	# checkpoint is set (falling 30 m below a checkpoint counts as "fell off", by design).
	var high := slide.segments[0]
	var camp_y: float = slide.camps[0].respawn.y if slide.camps.size() > 0 else INF
	for sg in slide.segments:
		if sg.zone == 0 and float(sg.b.y) > float(high.b.y) and float(sg.b.y) < camp_y - 4.0 \
				and not (sg.surface in ["pad"]):
			high = sg
	run.team_camp = -1          # earlier slides may have stopped on camp 1
	run.progress[1] = -1
	_place(high, 0.8)
	player.grip = 0.0
	var epoch := player.tp_epoch
	var lowest := player.global_position.y
	var last_floor := Vector3.ZERO
	var last_v := Vector3.ZERO
	for i in 1500:
		await get_tree().physics_frame
		lowest = minf(lowest, player.global_position.y)
		if player.is_on_floor():
			last_floor = player.global_position
			last_v = player.velocity
		if player.tp_epoch != epoch:
			var nk := _nearest(last_floor)
			print("  long slide left the course at %s going %s (nearest ramp: %s, %s wide)" % [
				last_floor, last_v, nk.get("kind", "?"), nk.get("width", 0.0)])
			break
	print("  long slide: from %.1f m, lowest %.1f m, respawned %s, wipeouts %d, at %s" % [
		float(high.b.y), lowest, player.tp_epoch != epoch, run.wipeouts, player.global_position])
	results["long slide stays on the course"] = player.tp_epoch == epoch and lowest > slide.spawn.y - 3.0
	run.team_camp = -1
	run.progress[1] = -1

	# 4. Resting on flat ground restores grip.
	player.teleport(slide.spawn)
	player.grip = 10.0
	await _frames(120)
	results["flat ground restores grip"] = player.grip > 30.0

	# 5. Reaching a camp sets the checkpoint.
	if slide.camps.size() > 0:
		player.teleport(slide.camps[0].respawn)
		await _frames(30)
		results["camp sets checkpoint"] = run.team_camp == 0 and run.spawn_point(1).distance_to(slide.camps[0].respawn) < 3.0
		# Back to no checkpoint, or later tests far below camp 1 count as "fell off the course".
		run.team_camp = -1
		run.progress[1] = -1

	# --- Things on the slide (Features) ---
	await _feature_tests(results)

	# --- Wipeout hazards ---
	await _wipeout_tests(results)
	await _roller_tests(results)

	# --- Climbing moves (on a ridged slope) ---
	var rseg := _find_ridged()
	var ridges: Array = rseg.grabs.filter(func(g): return g.kind == "ridge")
	print("  ridged ramp: %s, %d ridges, %.0f° (zone %d)" % [rseg.surface, ridges.size(), rseg.slope_deg, rseg.zone])
	if ridges.size() >= 2:
		var r: GrabLine = ridges[1]

		# 6. Holding grab just below a ridge catches it.
		_place_at(r.point(0) + r.downhill * 1.0 + r.normal * 0.3)
		player.grab_held = true
		await _frames(20)
		results["grab a ridge"] = player.hanging == r

		# 7. Hanging drains grip (slower than nothing, but it drains).
		var g0 := player.grip
		await _frames(60)
		results["hanging drains grip"] = player.hanging == r and player.grip < g0

		# 8. Shimmy sideways along the ridge.
		var x0 := player.global_position.dot(r.axis)
		player.input_dir = Vector2(1, 0)
		await _frames(40)
		player.input_dir = Vector2.ZERO
		results["shimmy along a ridge"] = absf(player.global_position.dot(r.axis) - x0) > 0.5

		# 9. Jump pulls you up over the ridge.
		player.grab_held = false
		player.jump_requested = true
		player.grab_held = true   # still holding: must not grab the same ridge again
		await _frames(2)
		player.grab_held = false
		await _frames(20)
		results["pull up over a ridge"] = player.hanging == null and r.uphill_of(player.global_position) < 0.0

		# 10. Hang with no grip left: you let go and slide.
		_place_at(r.point(0) + r.downhill * 1.0 + r.normal * 0.3)
		player.grab_held = true
		await _frames(10)
		player.grip = 0.5
		await _frames(30)
		results["no grip = let go"] = player.hanging == null and player.sliding
		player.reset_intent()

		# 11. Sliding down past a ridge while holding grab catches you.
		var top: GrabLine = ridges[ridges.size() - 1]
		_place_at(top.point(0) - top.downhill * 1.0 + top.normal * 0.3)
		player.slide_held = true
		player.grab_held = true
		await _frames(5)
		player.slide_held = false
		var caught := false
		for i in 120:
			await get_tree().physics_frame
			if player.hanging:
				caught = true
				break
		results["catch yourself mid-slide"] = caught
		player.reset_intent()

	# 12. Dive lunges you up the slope.
	_place(seg, 0.3)
	player.grip = Player.MAX_GRIP
	await _frames(5)
	var up_dir: Vector3 = (seg.b - seg.a).normalized()
	var a0: Vector3 = seg.a
	var s0: float = (player.global_position - a0).dot(up_dir)
	player.dive_requested = true
	await _frames(40)
	results["dive goes up the slope"] = (player.global_position - a0).dot(up_dir) > s0 + 1.5

	# 13. Slide on purpose, then let go: no digging in, you keep sliding (grab something to stop).
	_place(seg, 0.9)
	player.slide_held = true
	await _frames(30)
	var fast := player.velocity.length()
	player.slide_held = false
	await _frames(20)
	results["no digging in: a slide keeps going"] = fast > 1.0 and player.sliding and player.velocity.length() > 1.0

	await _coop_tests(results, seg)

	var ok := true
	for name in results:
		print("%s  %s" % ["PASS" if results[name] else "FAIL", name])
		ok = ok and results[name]
	print("SELFTEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


## Co-op moves with a second climber simulated in this process ("Sam", peer 2).
func _coop_tests(results: Dictionary, seg: Dictionary) -> void:
	var a := player
	var b := Player.new()
	b.name = "P2"
	b.owner_peer = 2
	b.is_local = true
	b.has_camera = false
	b.use_input = false
	b.display_name = "Sam"
	b.colour = Net.COLOURS[1]
	b.slide = slide
	run.add_child(b)
	run.climbers[2] = b
	run.progress[2] = -1
	await _frames(2)

	var rseg := _find_ridged()
	var ridges: Array = rseg.grabs.filter(func(g): return g.kind == "ridge")
	var r: GrabLine = ridges[min(2, ridges.size() - 1)]
	var up := -r.downhill

	# C1. Chain: A hangs on a ridge, B grabs A's legs.
	await _hang_on_ridge(a, r)
	_reset(b, a.global_position + r.downhill * 1.0 + r.normal * 0.3)
	b.grab_held = true
	await _frames(15)
	results["co-op: grab a teammate (chain)"] = a.hanging == r and b.hanging_player == a and a.load_count() == 1

	# C2. A teammate on you drains your grip faster.
	var g0 := a.grip
	await _frames(60)
	results["co-op: holding a teammate drains grip"] = g0 - a.grip > (Player.HANG_DRAIN + Player.LOAD_DRAIN * 0.7)

	# C3. B climbs over A; A pays for being stood on.
	var ga := a.grip
	b.jump_requested = true
	await _frames(10)
	results["co-op: climb over a teammate"] = b.hanging_player == null \
		and (b.global_position - a.global_position).dot(up) > 0.3 and ga - a.grip >= Player.STEPPED_ON_COST

	# C4. If the anchor lets go, the chain goes with them.
	_reset(b, a.global_position + r.downhill * 1.0 + r.normal * 0.3)
	a.grip = Player.MAX_GRIP
	b.grab_held = true
	await _frames(10)
	var by := b.global_position.y
	a.grab_held = false
	a.slide_held = true
	await _frames(40)
	results["co-op: the chain falls with its anchor"] = b.hanging_player == a and b.global_position.y < by - 1.0
	a.reset_intent()
	b.reset_intent()

	# C5. Boost: A braces on the slope, B jumps off A.
	var pos_a: Vector3 = seg.a.lerp(seg.b, 0.5) + seg.normal * 0.3
	_reset(a, pos_a)
	_reset(b, pos_a + (seg.a - seg.b).normalized() * 0.8)
	a.brace_held = true
	await _frames(30)
	var gb := a.grip
	b.jump_requested = true
	await _frames(2)
	results["co-op: boost off a bracing teammate"] = a.bracing and b.velocity.y > Player.JUMP_VELOCITY + 1.0 \
		and gb - a.grip >= Player.BOOST_COST - 1.0
	a.reset_intent()
	await _frames(30)

	# C6. Haul: A on camp 1, B hanging on the lip just below; A pulls B up.
	var lip := slide.camp_lip(0)
	if lip:
		_reset(a, lip.point(0) + lip.climb * 1.6 + Vector3.UP * 0.3)
		_reset(b, lip.hang_point(1.0))
		b.grab_held = true
		b._catch(lip)
		await _frames(40)
		var was_hanging := b.hanging == lip
		a.grab_pressed = true
		await _frames(5)
		b.grab_held = false
		await _frames(10)
		results["co-op: haul a teammate onto a ledge"] = was_hanging and not b.is_hanging() \
			and b.global_position.y > lip.global_position.y - 0.3

	# C7. Catch: A hangs on a ridge holding grab; B, out of grip, slides past from above and
	# is caught. Held by A, B doesn't drop even with no grip.
	await _hang_on_ridge(a, r)
	_reset(b, r.point(0) + up * 3.0 + r.normal * 0.3)
	b.grip = 0.0
	var caught := false
	for i in 120:
		await get_tree().physics_frame
		if b.hanging_player == a:
			caught = true
			break
	await _frames(30)
	results["co-op: catch a teammate sliding past"] = caught and b.hanging_player == a
	a.reset_intent()
	b.reset_intent()

	await _messing_about_tests(results, a, b)
	await _look_tests(results, a, b)
	await _ragdoll_tests(results, b)


## Ragdoll: a punched mate goes floppy and tumbles through the air, then comes back upright.
func _ragdoll_tests(results: Dictionary, b: Player) -> void:
	_reset(b, slide.spawn)
	await _frames(20)
	b.knock(Vector3(0, 7, 5))
	var floppy := false
	var spun := 0.0
	for i in 40:
		await get_tree().physics_frame
		floppy = floppy or bool(b.flags() & Player.Flag.FLOPPY)
		spun = maxf(spun, b._body.tumble.get_angle())
	await _frames(150)
	results["ragdoll: knocked = floppy, tumbling (%.0f°), then upright again" % rad_to_deg(spun)] = floppy \
		and spun > 0.5 and not (b.flags() & Player.Flag.FLOPPY) and b._body.tumble.get_angle() < 0.1


## Cosmetics: every item is built, presents are on the course, grabbing one unlocks it and
## puts it on, a mate's body changes clothes, and the changing hut opens the wardrobe.
func _look_tests(results: Dictionary, a: Player, b: Player) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cosmetics.save_path))
	var missing: Array[String] = []
	var rig := Climber.model("body_rig")
	for id in Cosmetics.ITEMS:
		if Cosmetics.ITEMS[id].slot == "outfit":
			if rig == null or rig.find_child("outfit_" + id, true, false) == null:
				missing.append("outfit_" + id)   # the clothes: a layer of the skinned body
		elif not ResourceLoader.exists("res://assets/models/cosmetics/%s/%s.glb" % [id, id]):
			missing.append(id)
	if rig:
		rig.free()
	for id in ["banana_top", "shark_hood", "prize", "changing_hut"]:
		if not ResourceLoader.exists("res://assets/models/cosmetics/%s/%s.glb" % [id, id]):
			missing.append(id)
	for part in ["head", "upper_arm_bare", "forearm_bare"]:
		if not ResourceLoader.exists("res://assets/models/climber/%s/%s.glb" % [part, part]):
			missing.append(part)
	if not missing.is_empty():
		print("  missing models: %s" % ", ".join(missing))
	results["looks: every item is built"] = missing.is_empty()

	# Someone new gets their own look (not a clone), saved; a look survives saving and sending.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cosmetics.save_path))
	var first := Cosmetics.saved_look()
	var again := Cosmetics.saved_look()
	var fancy := Cosmetics.clean({"outfit": "rash_vest", "skin": Color("4f2e1d"), "hair": "afro", "eyes": "wide",
		"colours": {"outfit:Vest": Color("e8c84a"), "nonsense": 3}})
	Cosmetics.save_look(fancy)
	var back := Cosmetics.saved_look()
	results["looks: someone new gets their own look, kept; looks save and clean"] = \
		Cosmetics.signature(first) == Cosmetics.signature(again) and back.hair == "afro" \
		and back.skin.is_equal_approx(Color("4f2e1d")) and back.colours.size() == 1 and fancy.colours.has("outfit:Vest")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cosmetics.save_path))
	# Braids under a swim cap: the top of the hair goes, the braids still hang.
	run.request_look({"outfit": "rash_vest", "hat": "swim_cap", "hair": "braids"}, b)
	await _frames(2)
	var tops := 0
	var hangs := 0
	for mi in b._body.find_children("hair_braids*", "MeshInstance3D", true, false):
		if mi.visible:
			if String(mi.name).ends_with("_hang"):
				hangs += 1
			else:
				tops += 1
	var eyes := b._body.find_child("face_eyes", true, false) as MeshInstance3D
	results["looks: hair under a hat (braids hang), a painted face"] = tops == 0 and hangs == 1 \
		and eyes != null and eyes.material_override != null
	run.request_look(Cosmetics.DEFAULT_LOOK, b)

	var pz := run.prizes
	print("  presents: %d (%s)" % [pz.spots.size(), ", ".join(pz.items)])
	results["looks: presents on the course, the crown at the summit"] = pz.spots.size() >= 4 and pz.items.back() == "crown"

	# Walk into the first present: it's yours, and you're wearing it.
	var id: String = pz.items[0]
	for k in pz.found:
		pz.found[k] = []   # earlier slides may have gone through some
	a.set_look(Cosmetics.DEFAULT_LOOK)
	_place_at(pz.spots[0] - Vector3.UP * 1.0)
	for i in 30:
		await get_tree().physics_frame
		if pz.found_by(0, a.owner_peer):
			break
	var slot: String = Cosmetics.item(id).slot
	await _frames(2)
	results["looks: grab a present, unlock it, wear it (%s)" % id] = pz.found_by(0, a.owner_peer) \
		and Cosmetics.owns(id) and a.look[slot] == id

	# A mate puts on the banana suit: their body rebuilds in it.
	run.request_look({"outfit": "banana_suit", "hat": "", "face": "googly_goggles", "arms": "giant_armbands"}, b)
	await _frames(2)
	var body: ClimberBody = b._body
	var layer := body.find_child("outfit_banana_suit", true, false) as Node3D if body else null
	results["looks: a mate changes into a banana suit"] = b.look.outfit == "banana_suit" and body != null \
		and layer != null and layer.visible and body.find_child("banana_top", true, false) != null \
		and body._pupils.size() == 2
	run.request_look(Cosmetics.DEFAULT_LOOK, b)

	# The changing hut: stand in it, press E, the wardrobe opens; change and wear it.
	var was_input := a.use_input
	_place_at(run.hut.to_global(Vector3(0, 0.3, 0)))
	await _frames(20)
	var inside := a.in_hut
	a.grab_pressed = true
	await _frames(3)
	var opened := run.wardrobe != null
	var before: String = a.look.outfit
	if opened:
		run.wardrobe._step("outfit", 1)
		run.wardrobe.close()
	await _frames(3)
	results["looks: the changing hut opens the wardrobe, and you change"] = inside and opened \
		and a.look.outfit != before and run.wardrobe == null
	a.use_input = was_input
	a.reset_intent()
	run.request_look(Cosmetics.DEFAULT_LOOK, a)

	# The HUD: a row for each teammate with their height, name plates, prompts as key + words.
	var hud: Node = null
	for child in run.get_children():
		if child is CanvasLayer and child.has_method("prompt_pairs"):
			hud = child
	await _frames(2)
	var row_ok := false
	if hud and hud._rows.has(b.owner_peer):
		row_ok = String(hud._rows[b.owner_peer].height.text).ends_with(" m")
	results["ui: the HUD lists teammates, with plates and key prompts"] = hud != null and row_ok \
		and hud._plates != null and hud.prompt_pairs(a) is Array

	# The menu: logo, the map's slide behind it, and the wardrobe without a run.
	var menu: CanvasLayer = preload("res://scripts/ui/menu.gd").new()
	get_tree().root.add_child(menu)
	await _frames(3)
	var built: bool = menu._backdrop.find_children("*", "SlideBuilder", true, false).size() == 1 \
		and menu.find_children("*", "Logo", true, false).size() == 1
	menu.open_wardrobe()
	await _frames(2)
	var saved_before: String = Cosmetics.saved_look().outfit
	var w_open: bool = menu._wardrobe != null
	if w_open:
		menu._wardrobe._step("outfit", 1)
		menu._wardrobe.close()
	await _frames(2)
	results["ui: the menu builds, and its wardrobe saves your look"] = built and w_open \
		and menu._wardrobe == null and Cosmetics.saved_look().outfit != saved_before
	menu.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cosmetics.save_path))
	await _frames(2)


## Pick up a teammate, throw them, wriggle free; pick up a beach ball and bonk a teammate with it.
func _messing_about_tests(results: Dictionary, a: Player, b: Player) -> void:
	var base := slide.spawn
	_reset(a, base)
	a.yaw = PI   # face +Z
	await _frames(20)
	var fwd := -a.global_basis.z
	_reset(b, a.global_position + fwd * 1.0)
	await _frames(20)
	a.grab_pressed = true
	await _frames(6)
	results["mess about: lift a teammate over your head"] = a.carrying == b and b.carried_by == a \
		and b.global_position.y > a.global_position.y + 1.3
	# Held up lying flat along the carrier: their body's up runs the way the carrier faces.
	var bb: Basis = b._body.global_basis
	results["mess about: a carried mate lies flat along you"] = absf(bb.y.y) < 0.2 and bb.y.dot(-a.global_basis.z) > 0.8
	var start := b.global_position
	a.throw_requested = true
	await _frames(2)
	var flying := b.carried_by == null and Vector2(b.velocity.x, b.velocity.z).length() > 5.0
	await _frames(30)
	results["mess about: throw a teammate"] = flying and b.global_position.distance_to(start) > 2.5

	_reset(a, base)
	a.yaw = PI
	await _frames(30)
	_reset(b, a.global_position - a.global_basis.z * 1.0)
	await _frames(20)
	a.grab_pressed = true
	await _frames(6)
	var lifted := b.carried_by == a
	b.jump_requested = true
	await _frames(20)
	results["mess about: wriggle free by jumping"] = lifted and b.carried_by == null and a.carrying == null

	# Beach ball: walk up to one, pick it up, throw it at Sam.
	var props := run.props
	var ball := props.balls[0]
	await _frames(60)   # let it settle
	var bp := ball.global_position
	_reset(a, Vector3(bp.x, bp.y - Props.RADIUS + 0.05, bp.z - 0.9))
	a.yaw = PI
	await _frames(30)
	a.grab_pressed = true
	await _frames(6)
	var holding := a.held_ball == 0 and props.holder_of(0) == a.owner_peer
	_reset(b, a.global_position + Vector3(0, 0, 4.5))
	a.yaw = PI
	a.pitch = 0.0
	await _frames(5)
	var k0 := b.knocks
	var bonks0 := props.bonks
	a.throw_requested = true
	await _frames(60)
	results["mess about: pick up a beach ball"] = holding
	results["mess about: throw a ball and bonk a teammate"] = a.held_ball == -1 and props.bonks > bonks0 and b.knocks > k0
	a.reset_intent()
	b.reset_intent()


## Rollers: blind crests, and a slide back down flies over them (no stopping in the valleys).
func _roller_tests(results: Dictionary) -> void:
	var ro: Dictionary = {}
	for r in slide.rollers:
		if r.crests.size() >= 2 and r.valleys.size() >= 1:
			ro = r
			break
	if ro.is_empty():
		print("  (no rollers with two crests on this seed)")
		return
	# Standing at the foot of the second rise, eyes up, you can't see into the valley behind it.
	var space := player.get_world_3d().direct_space_state
	var eye: Vector3 = ro.feet[1] + Vector3.UP * 1.6
	var valley: Vector3 = ro.valleys[1] if ro.valleys.size() > 1 else ro.valleys[0]
	var hidden := false
	if ro.valleys.size() > 1:
		var q := PhysicsRayQueryParameters3D.create(eye, valley + Vector3.UP * 0.4, 1)
		hidden = not space.intersect_ray(q).is_empty()
	results["rollers: you can't see over the crest"] = hidden or ro.valleys.size() < 2
	# Out of grip at the top: you slide down, over the crests, and on past the start.
	var top: Vector3 = ro.end
	_place_at(top + Vector3.UP * 0.3 - ro.fwd * 0.8)
	player.grip = 0.0
	player.exhausted = true
	var fastest := 0.0
	var lowest := INF
	for i in 600:
		await get_tree().physics_frame
		fastest = maxf(fastest, player.velocity.length())
		lowest = minf(lowest, player.global_position.y)
	var start: Vector3 = ro.start
	print("  rollers: %d crests, fastest slide %.1f m/s, got to %.1f m (start of the rollers %.1f m)" % [
		ro.crests.size(), fastest, lowest, start.y])
	results["rollers: a slide back down flies over the crests"] = lowest < start.y + 0.5 and fastest > 8.0
	player.reset_intent()
	player.exhausted = false
	player.grip = Player.MAX_GRIP


## Big red balls and the sweeper, on the real course (skipped if this seed has none).
func _wipeout_tests(results: Dictionary) -> void:
	var kinds := slide.wipeouts.map(func(w): return w.kind)
	print("  wipeouts: %s" % ", ".join(kinds))
	for wo in slide.wipeouts:
		if wo.kind == "balls" and not results.has("big ball: land on it and bounce"):
			var b0: Vector3 = wo.balls[0]
			_place_at(b0 + Vector3.UP * 3.5)
			var n0 := player.bounces
			var peak := -INF
			for i in 90:
				await get_tree().physics_frame
				if player.bounces > n0:
					peak = maxf(peak, player.global_position.y)
			results["big ball: land on it and bounce"] = player.bounces > n0 and peak > b0.y + 1.3 + 0.5
			# Fallen in: the far wall is out of reach from the water, the near lip isn't.
			var pool_y: float = wo.pool_y
			var lip: Vector3 = wo.far_lip
			results["big balls: far ledge too high from the pool"] = lip.y - pool_y > 0.9 + 1.2 + Player.REACH
		if wo.kind == "sweeper" and not results.has("sweeper knocks you into the moat"):
			var h: Dictionary = slide.hazards.list[wo.hazard]
			var c: Vector3 = wo.centre
			# Stand on the route line past the post: the arm comes round within half a turn and
			# throws you sideways, off the arena.
			var sf: Vector3 = wo.fwd
			_place_at(c + sf * 2.5 + Vector3.UP * 0.2)
			player.yaw = 0.0
			var k0 := player.knocks
			var low := INF
			for i in 240:
				await get_tree().physics_frame
				low = minf(low, player.global_position.y)
			print("  sweeper: knocks %d, lowest %.2f m below the arena, speed %.2f rev/s" % [player.knocks - k0, c.y - low, h.speed])
			results["sweeper knocks you into the moat"] = player.knocks > k0 and low < c.y - 0.8
	# Punch wall and foam cannons: stand in the way and wait a beat.
	var kinds_h := slide.hazards.list.map(func(h): return h.kind)
	print("  hazards: %s" % ", ".join(kinds_h))
	for h in slide.hazards.list:
		if h.kind == "punch" and not results.has("punch wall knocks you"):
			var floor_at: Vector3 = Vector3(h.centre) - Vector3.UP * 0.85 + Vector3(h.inward) * 1.0
			_place_at(floor_at + Vector3.UP * 0.3)
			var k0 := player.knocks
			for i in int(float(h.period) * 60.0 * 1.5) + 30:
				await get_tree().physics_frame
				if player.knocks == k0 and i % 20 == 0:
					_place_at(floor_at + Vector3.UP * 0.3)   # don't let them slide out of the way
				if player.knocks > k0:
					break
			results["punch wall knocks you"] = player.knocks > k0
		if h.kind == "cannon" and not results.has("foam ball bowls you over"):
			var at: Vector3 = Vector3(h.centre) + Vector3(h.dir) * float(h.length) * 0.3 - Vector3.UP * 0.6
			_place_at(at)
			var k1 := player.knocks
			for i in int(float(h.period) * 60.0 * 1.5) + 30:
				await get_tree().physics_frame
				# Keep them standing in the lane (they'd slide off it otherwise).
				if player.knocks == k1 and i % 30 == 0:
					_place_at(at)
				if player.knocks > k1:
					break
			results["foam ball bowls you over"] = player.knocks > k1
	# Off an open edge: knocked sideways off a ramp with no sides, you fall into the sky and
	# come back at the checkpoint.
	for sg in slide.segments:
		if sg.get("open", false):
			var sa: Vector3 = sg.a
			var sb: Vector3 = sg.b
			var right: Vector3 = sg.right
			var w0 := run.wipeouts
			_place_at(sa.lerp(sb, 0.5) + right * (float(sg.width) / 2 - 0.8) + Vector3(sg.normal) * 0.3)
			await _frames(2)
			player.knock(right * 10.0 + Vector3.UP * 3.0)
			var back := false
			for i in 420:
				await get_tree().physics_frame
				if run.wipeouts > w0:
					back = true
					break
			await _frames(2)
			results["off an open edge: wipeout, back to the checkpoint"] = back \
				and player.global_position.distance_to(run.spawn_point(player.owner_peer)) < 3.0
			break
	run.team_camp = -1
	run.progress[1] = -1


## Grip islands, bumps, shelves and nets on the real course.
func _feature_tests(results: Dictionary) -> void:
	var found := {}
	for sg in slide.segments:
		for ft in sg.get("features", []):
			var k: String = ft.kind
			if k == "bump" and sg.surface == "dry":
				continue   # a bump on a dry ramp: nothing to stop
			if not found.has(k):
				found[k] = {"seg": sg, "pos": ft.pos}
	print("  features found: %s" % ", ".join(found.keys()))

	# Grip island: standing on it doesn't drain grip and you don't slip.
	if found.has("island"):
		var fi: Dictionary = found.island
		_place_at(Vector3(fi.pos) + Vector3(fi.seg.normal) * 0.4)
		player.grip = 50.0
		var start := player.global_position
		await _frames(90)
		results["grip island: no drain, no slip"] = player.grip >= 50.0 and player.global_position.distance_to(start) < 0.6

	# Bump: sliding down into it stops you above it.
	if found.has("bump"):
		var fb: Dictionary = found.bump
		var f := (Vector3(fb.seg.b) - Vector3(fb.seg.a)).normalized()
		_place_at(Vector3(fb.pos) + f * 3.5 + Vector3(fb.seg.normal) * 0.4)
		player.grip = 0.0
		await _frames(150)
		var above := (player.global_position - Vector3(fb.pos)).dot(f)
		print("  bump: %.2f m above it, speed %.2f, surface %s, slope %.0f" % [above, player.velocity.length(), fb.seg.surface, fb.seg.slope_deg])
		# Stopped against it or perched on top of it: either way, not past it.
		results["bump stops a slide"] = above > -0.7 and player.velocity.length() < 1.5
		player.grip = Player.MAX_GRIP

	# Shelf: a flat rest spot in the side wall.
	for pl in slide.platforms:
		if pl.kind == "shelf":
			_place_at(Vector3(pl.centre) + Vector3.UP * 0.9)
			player.grip = 10.0
			var at := player.global_position
			await _frames(120)
			results["shelf: rest and recover"] = player.grip > 30.0 and player.global_position.distance_to(at) < 1.0
			break

	# Net: its rungs are handholds.
	if found.has("net"):
		var fn: Dictionary = found.net
		var f2 := (Vector3(fn.seg.b) - Vector3(fn.seg.a)).normalized()
		var want := Vector3(fn.pos) + f2 * 1.4
		var rung: GrabLine = null
		for g in get_tree().get_nodes_in_group(GrabLine.GROUP):
			if g.kind == "ridge" and (rung == null or g.global_position.distance_to(want) < rung.global_position.distance_to(want)):
				rung = g
		_place_at(rung.point(0) + rung.downhill * 1.0 + rung.normal * 0.3)
		player.grab_held = true
		await _frames(20)
		print("  net rung %.2f m from want, hanging %s, grab_target %s" % [rung.global_position.distance_to(want), player.hanging, player.grab_target])
		var held := player.hanging as GrabLine
		results["grab a cargo net rung"] = held != null and held.global_position.distance_to(want) < 2.0
		player.grab_held = false
		player._let_go(false)
		await _frames(5)


func _hang_on_ridge(p: Player, r: GrabLine) -> void:
	_reset(p, r.point(0) + r.downhill * 1.0 + r.normal * 0.3)
	p.grab_held = true
	await _frames(15)


func _reset(p: Player, pos: Vector3) -> void:
	p.teleport(pos)
	p.reset_intent()
	p.grip = Player.MAX_GRIP
	_face_uphill(p)



## A long ramp with this surface, else the longest ramp you can hold on (not pad / slime).
func _find_segment(surface: String) -> Dictionary:
	var best := {}
	var best_len := 0.0
	for s in slide.segments:
		var length: float = s.a.distance_to(s.b)
		if not s.get("features", []).is_empty() or s.kind in ["wide", "pinch", "punch", "cannon", "balls", "sweeper", "roller", "lane"]:
			continue   # keep scripted checks off bumps, nets and hazards
		if s.surface == surface and length >= 10.0:
			return s
		if not (s.surface in ["pad", "slime"]) and length > best_len:
			best = s
			best_len = length
	return best


func _nearest(pos: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for sg in slide.segments:
		var a: Vector3 = sg.a
		var ab: Vector3 = Vector3(sg.b) - a
		var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := pos.distance_to(a + ab * t)
		if d < bd:
			bd = d
			best = sg
	return best


func _find_ridged() -> Dictionary:
	var best := {}
	for s in slide.segments:
		var n: int = s.grabs.filter(func(g): return g.kind == "ridge").size()
		if n >= 3 and not (s.surface in ["slime", "pad"]):
			return s
		if n >= 2 and best.is_empty():
			best = s
	return best if not best.is_empty() else slide.segments[0]


func _place(seg: Dictionary, t: float) -> void:
	var a: Vector3 = seg.a
	var b: Vector3 = seg.b
	_place_at(a.lerp(b, t) + seg.normal * 0.3)


func _place_at(pos: Vector3) -> void:
	player.teleport(pos)
	player.reset_intent()
	player.grip = Player.MAX_GRIP
	_face_uphill(player)


## Turn a climber to face up the slope where they are (the route turns now).
func _face_uphill(p: Player) -> void:
	var up := -slide.downhill_at(p.global_position)
	p.yaw = atan2(-up.x, -up.z)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
