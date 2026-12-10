extends Node
## Two-process network test over ENet on localhost (pattern from Exhibit A). Run both at once:
##   godot --headless -- --nettest-host
##   godot --headless -- --nettest-join=127.0.0.1
## Both climbers walk up the slide. Checks: the lobby and run start reach the client,
## movement replicates both ways, a client's camp request reaches the host and is applied
## everywhere, co-op moves work across machines (haul, hanging on a teammate), the desync
## checker stays quiet in a real run, and it DOES catch a forced desync.

var join_address := ""
var fails := 0
var _report: Dictionary = {}
var _client_id := 0


func _ready() -> void:
	Cosmetics.save_path = "user://nettest_wardrobe_%d.cfg" % OS.get_process_id()   # never the real one
	if join_address == "":
		_run_host.call_deferred()
	else:
		_run_client.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _run() -> Run:
	return get_parent().get_node_or_null("Run") as Run


func _wait_for(cond: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await get_tree().process_frame
	return cond.call()


# ---------------- Host ----------------

func _run_host() -> void:
	print("== Wrong Way Up net test (host) ==")
	Net.my_name = "Host"
	check(Net.host() == OK, "host on port %d" % Net.port)
	check(await _wait_for(func(): return Net.roster.size() == 2, 30.0), "client joined the lobby")
	if fails:
		_finish()
		return
	for id in Net.roster:
		if id != 1:
			_client_id = id
	Net.start_run({"map": "big_slide", "seed": 4242})
	await _wait(0.5)
	var r := _run()
	check(r != null, "run started on host")
	var theirs: Player = r.climbers.get(_client_id)
	check(theirs != null and not theirs.is_local, "client's climber exists on host and is driven by the client")
	_drive(r.local)

	var start_pos := theirs.global_position
	var moved := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
		moved = maxf(moved, theirs.global_position.distance_to(start_pos))
	check(moved > 3.0, "host sees the client's climber move (%.1f m)" % moved)

	# The client walks onto camp 1; the host must accept it and everyone must agree.
	check(await _wait_for(func(): return int(r.progress.get(_client_id, -1)) == 0, 15.0),
		"client's camp request reached the host")
	r.local.teleport(r.slide.camps[0].respawn)
	check(await _wait_for(func(): return r.team_camp == 0, 5.0), "whole team at camp 1 sets the team camp")
	await _wait(Run.HASH_EVERY * 2 + 0.5)

	await _ask_report()
	check(int(_report.get("hash_checks", 0)) >= 3, "client ran desync checks (%d)" % _report.get("hash_checks", 0))
	check(int(_report.get("desyncs", -1)) == 0, "no desyncs during the run (%d)" % _report.get("desyncs", -1))
	check(float(_report.get("host_moved", 0.0)) > 3.0, "client sees the host's climber move (%.1f m)" % _report.get("host_moved", 0.0))
	# Hazards move by the run clock: the client's must be in step with the host's.
	var skew := absf(float(_report.get("clock", -100.0)) - r.elapsed)
	check(skew < 0.25, "hazard clock in step with the host (%.3f s apart, %d hazards)" % [skew, int(_report.get("hazards", -1))])
	var same := String(_report.get("state", "")) == r.state_text()
	check(same, "host and client agree on the run state")
	if not same:
		print("    host:   " + r.state_text())
		print("    client: " + String(_report.get("state", "")))

	# Co-op across machines. 1) The client hangs on the camp-1 lip; the host hauls them up.
	var me := r.local
	var lip := r.slide.camp_lip(0)
	var theirs_c: Player = r.climbers[_client_id]
	me.reset_intent()
	# Stand at the edge, above where they'll hang (the lip can be a sheer step's: they hang lower).
	me.teleport(lip.point(1.0) + lip.climb * 0.8 + Vector3.UP * 0.3)
	me.grip = Player.MAX_GRIP
	_cmd.rpc_id(_client_id, "hang_lip")
	check(await _wait_for(func(): return theirs_c.flags() & Player.Flag.HANGING, 5.0), "host sees the client hanging on the lip")
	await _wait(0.8)
	me.grab_pressed = true
	check(await _wait_for(func(): return not (theirs_c.flags() & Player.Flag.HANGING) \
		and theirs_c.global_position.y > lip.global_position.y - 0.3, 5.0), "host hauls the client up over the network")

	# 2) The host hangs on a ridge; the client grabs the host's legs; the host feels the load.
	var ridge := _ridge(r)
	me.teleport(ridge.hang_point(0.0))
	me.grab_held = true
	me._catch(ridge)
	await _wait(0.5)
	_cmd.rpc_id(_client_id, "hang_on_host")
	check(await _wait_for(func(): return me.load_count() == 1, 5.0), "client hangs on the host's climber (host feels the load)")
	_cmd.rpc_id(_client_id, "release")
	me.reset_intent()
	await _wait(1.0)

	# 3) Beach ball: the client picks one up (host decides) and throws it at the host: bonk.
	var props := r.props
	_cmd.rpc_id(_client_id, "ball_pick")
	check(await _wait_for(func(): return props.held_by(_client_id) >= 0, 6.0), "client picks up a beach ball (host agrees)")
	me.reset_intent()
	me.teleport(theirs_c.global_position + Vector3(0, 0, 4.5))
	await _wait(0.6)
	var k0 := me.knocks
	_cmd.rpc_id(_client_id, "ball_throw")
	check(await _wait_for(func(): return props.held_by(_client_id) < 0 and me.knocks > k0, 4.0),
		"client throws the ball and bonks the host (%d bonks)" % props.bonks)
	await _wait(Run.HASH_EVERY * 2 + 0.5)
	await _ask_report()
	check(String(_report.get("state", "")) == r.state_text(), "host and client agree on who holds the balls")

	# 4) A present: the client grabs one; the host agrees, and sees them wearing what was in it.
	var pz := r.prizes
	var k := -1
	for i in pz.spots.size():
		if pz.spots[i].y > r.slide.camps[0].respawn.y + 2.0:
			k = i
			break
	var item: String = pz.items[k]
	_cmd.rpc_id(_client_id, "find_prize:%d" % k)
	check(await _wait_for(func(): return pz.found_by(k, _client_id), 6.0), "client grabs a present (host agrees)")
	var slot: String = Cosmetics.item(item).slot
	check(await _wait_for(func(): return theirs_c.look[slot] == item, 4.0),
		"host sees the client wearing the %s" % Cosmetics.title(item))
	await _wait(Run.HASH_EVERY * 2 + 0.5)
	await _ask_report()
	var same2 := String(_report.get("state", "")) == r.state_text()
	check(same2, "host and client agree on presents and looks")
	if not same2:
		print("    host:   " + r.state_text())
		print("    client: " + String(_report.get("state", "")))

	# Forced desync: change state on the host only. The checker must catch it.
	r.progress[1] = 3
	await _wait(Run.HASH_EVERY * 3 + 0.5)
	await _ask_report()
	check(int(_report.get("desyncs", 0)) >= 1, "desync checker catches a forced desync (%d)" % _report.get("desyncs", 0))
	_finish()


func _ask_report() -> void:
	_report = {}
	_rq_report.rpc_id(_client_id)
	await _wait_for(func(): return not _report.is_empty(), 5.0)


func _finish() -> void:
	print("== %s (%d failures) ==" % ["NET TEST PASSED" if fails == 0 else "NET TEST FAILED", fails])
	if _client_id != 0:
		_rq_quit.rpc_id(_client_id)
	await _wait(0.5)
	get_tree().quit(1 if fails else 0)


@rpc("any_peer", "reliable")
func _report_back(rep: Dictionary) -> void:
	_report = rep



## The same ridge on both machines (same seed, same course): the second on the first ramp with two.
func _ridge(r: Run) -> GrabLine:
	for sg in r.slide.segments:
		var ridges: Array = sg.grabs.filter(func(g): return g.kind == "ridge")
		if ridges.size() >= 2:
			return ridges[1]
	return null


## Autopilot: walk straight up the slide holding grab, pulling up at every ridge.
func _drive(p: Player) -> void:
	p.use_input = false
	p.input_dir = Vector2(0, 1)
	p.grab_held = true


# ---------------- Client ----------------

var _host_start := Vector3.INF
var _host_moved := 0.0
var _driving := false
var _camp_time := 0.0
var _scripted := false   ## the host is giving step-by-step commands now


func _run_client() -> void:
	Net.my_name = "Client"
	Net.session_ended.connect(func(reason: String):
		print("client: session ended (%s)" % reason)
		get_tree().quit(0))
	if Net.join(join_address) != OK:
		print("client: could not start ENet client")
		get_tree().quit(1)
		return
	get_tree().create_timer(120.0).timeout.connect(func(): get_tree().quit(1))


func _physics_process(delta: float) -> void:
	if join_address == "":
		return
	var r := _run()
	if r == null or r.local == null:
		return
	if not _driving:
		_driving = true
		_drive(r.local)
	var host_climber: Player = r.climbers.get(1)
	if host_climber:
		if _host_start == Vector3.INF and r.elapsed > 0.5:
			_host_start = host_climber.global_position
		elif _host_start != Vector3.INF:
			_host_moved = maxf(_host_moved, host_climber.global_position.distance_to(_host_start))
	if _scripted:
		return
	if r.local.hanging:
		r.local.jump_requested = true   # pull up and keep going
	_camp_time += delta
	if _camp_time > 6.0 and int(r.progress.get(r.local.owner_peer, -1)) < 0 and int(_camp_time * 10) % 30 == 0:
		r.local.teleport(r.slide.camps[0].respawn)   # "walk" onto camp 1


@rpc("authority", "reliable")
func _rq_report() -> void:
	var r := _run()
	var rep := {"host_moved": _host_moved}
	if r:
		rep.hash_checks = r.hash_checks
		rep.desyncs = r.desyncs
		rep.state = r.state_text()
		rep.clock = r.elapsed
		rep.hazards = r.slide.hazards.list.size()
	_report_back.rpc_id(1, rep)


@rpc("authority", "reliable")
func _cmd(kind: String) -> void:
	var r := _run()
	var p := r.local
	_scripted = true
	p.reset_intent()
	if kind.begins_with("find_prize:"):
		var k := int(kind.split(":")[1])
		for i in 20:
			p.teleport(r.prizes.spots[k] - Vector3.UP * 1.0)
			p.grip = Player.MAX_GRIP
			await get_tree().create_timer(0.15).timeout
			if r.prizes.found_by(k, p.owner_peer):
				break
		return
	match kind:
		"hang_lip":
			var lip := r.slide.camp_lip(0)
			p.teleport(lip.hang_point(1.0))
			p.grip = Player.MAX_GRIP   # fresh hands: the earlier climb may have used it all up
			p.exhausted = false
			p.grab_held = true
			p._catch(lip)
		"hang_on_host":
			var host_c: Player = r.climbers[1]
			var ridge := _ridge(r)
			p.teleport(host_c.global_position + ridge.downhill * 1.0 + ridge.normal * 0.3)
			p.grab_held = true
		"release":
			p.reset_intent()
		"ball_pick":
			# The balls at the team's checkpoint (far below it would count as falling off).
			var id := r.props.nearest_free(r.spawn_point(p.owner_peer), 50.0)
			var bp := r.props.balls[id].global_position
			p.teleport(Vector3(bp.x, bp.y - Props.RADIUS + 0.05, bp.z - 0.9))
			p.yaw = PI
			for i in 3:
				await get_tree().create_timer(0.4).timeout
				if p.held_ball >= 0:
					break
				p.grab_pressed = true
		"ball_throw":
			var host_c: Player = r.climbers[1]
			var to := host_c.global_position - p.global_position
			p.yaw = atan2(-to.x, -to.z)
			p.pitch = 0.0
			await get_tree().physics_frame
			p.throw_requested = true


@rpc("authority", "reliable")
func _rq_quit() -> void:
	print("client: done")
	get_tree().quit(0)
