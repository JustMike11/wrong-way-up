class_name Run
extends Node3D
## One climb: builds the slide from the host's config, spawns a climber per player and
## tracks the team's progress.
##
## Networking (same code path offline and online, like Exhibit A's HeistMatch):
## - Only the host decides progress. Climbers that reach a camp or the summit call
##   request_*; on a client that becomes an RPC to the host, which checks it against the
##   climber's position on its own machine.
## - Every change goes out as an `_ev_*` event (reliable, call_local), so all peers apply
##   the same changes in the same order. Offline the events just run locally.
## - Desync check: the host sends a fingerprint of the run state every 2 s; clients
##   compare it with their own and count mismatches that last (`desyncs`).

signal announce(text: String)
var wipeouts := 0            ## times the local climber fell off the edge (stats, tests)
signal finished

const HASH_EVERY := 2.0
const LAG_SLACK := 3.0       ## metres: other climbers are ~0.1–0.2 s behind on the host
const FALL_LIMIT := 30.0     ## this far below your checkpoint = fell off the course
const WIPEOUT_AIR := 2.0     ## falling free this long...
const WIPEOUT_DROP := 12.0   ## ...and this far below where you left = off the edge

const Hud := preload("res://scripts/hud.gd")

var config := {}
var map: MapDef
var seed_value := 0
var slide: SlideBuilder
var climbers := {}            ## peer -> Player
var local: Player             ## the climber this machine controls

# Run state: changed only by _ev_* events
var progress := {}            ## peer -> highest camp index reached (-1 = none)
var summited := {}            ## peer -> true
var team_camp := -1           ## highest camp the whole team has reached
var elapsed := 0.0
var done := false

# Desync checking
var hash_checks := 0
var desyncs := 0
var _hash_timer := HASH_EVERY
var _mismatch_streak := 0
var _clock_timer := 1.0
## Host: requests that failed the position check, retried briefly (the request can
## arrive just before the position packet that proves it). [peer, index (-1 = summit), until]
var _pending: Array = []


var props: Props
var prizes: Prizes
var hut: Node3D
var wardrobe: Wardrobe


func setup(cfg: Dictionary) -> void:
	config = cfg
	map = Maps.by_id(String(cfg.get("map", Maps.DEFAULT)))
	seed_value = int(cfg.get("seed", 1))
	_build_environment()
	slide = SlideBuilder.new()
	slide.name = "Slide"
	add_child(slide)
	slide.build(map, seed_value)
	slide.camp_reached.connect(_on_camp_trigger)
	slide.summit_reached.connect(_on_summit_trigger)

	var roster: Array = cfg.get("roster", [{"peer": 1, "name": "Player", "colour": Net.COLOURS[0]}])
	for i in roster.size():
		var p: Dictionary = roster[i]
		var peer := int(p.peer)
		var c := Player.new()
		c.name = "P%d" % peer
		c.owner_peer = peer
		c.is_local = peer == Net.my_id()
		c.networked = Net.is_online()
		c.display_name = String(p.get("name", "Player"))
		c.colour = p.get("colour", Color.WHITE)
		c.gravity = map.gravity
		c.look = Cosmetics.clean(p.get("look", {}))
		c.slide = slide
		add_child(c)
		climbers[peer] = c
		progress[peer] = -1
		c.teleport(spawn_point(peer))
		if c.is_local:
			local = c
	props = Props.new()
	props.name = "Props"
	add_child(props)
	var spots: Array[Vector3] = [slide.spawn + Vector3(0, 0, 3.0)]
	for camp in slide.camps:
		spots.append(camp.respawn + (camp.heading as Vector3) * 2.0)
	props.setup(self, spots)
	prizes = Prizes.new()
	prizes.name = "Prizes"
	add_child(prizes)
	prizes.setup(self, slide, seed_value)
	_build_hut()
	if local:
		local.wardrobe_requested.connect(open_wardrobe)
	if local:
		var hud := Hud.new()
		hud.run = self
		add_child(hud)
	print("Wrong Way Up · %s · seed %d · %d segments · %d m tall · %d climber(s)" % [
		map.title, seed_value, slide.segments.size(), int(slide.height()), climbers.size()])


func is_host() -> bool:
	return Net.is_host()


## Where this climber starts or respawns: the team's last camp (or the splash pool),
## spread out a little so climbers don't stack.
func spawn_point(peer: int) -> Vector3:
	var ids := climbers.keys()
	ids.sort()
	var slot := maxi(ids.find(peer), 0)
	var base: Vector3 = slide.spawn if team_camp < 0 else slide.camps[team_camp].respawn
	return base + Vector3((slot - 1.5) * 1.6, 0, 0)


func zone_title() -> String:
	if done:
		return "Summit!"
	var me := local.owner_peer if local else 1
	var z := clampi(int(progress.get(me, -1)) + 1, 0, map.zones.size() - 1)
	return map.zones[z].title


func _physics_process(delta: float) -> void:
	if not done:
		elapsed += delta
	# Hazards move by the run clock, which the host keeps in step: same swing on every machine.
	if local:
		local.in_hut = in_hut(local)
	slide.hazards.driven = true
	slide.hazards.clock = elapsed
	if local and local.global_position.y < spawn_point(local.owner_peer).y - FALL_LIMIT:
		local.teleport(spawn_point(local.owner_peer))   # fell off the course
	elif local and local.air_time > WIPEOUT_AIR and local.global_position.y < local.last_ground_y - WIPEOUT_DROP:
		# Off the edge into the sky: back to the checkpoint.
		wipeouts += 1
		local.teleport(spawn_point(local.owner_peer))
		announce.emit("Wipeout! Back to the checkpoint")
	if is_host() and not _pending.is_empty():
		var now := Time.get_ticks_msec() / 1000.0
		var retry := _pending.duplicate()
		_pending.clear()
		for item in retry:
			if now < float(item[2]):
				if int(item[1]) >= 0:
					_host_camp(int(item[0]), int(item[1]), float(item[2]))
				else:
					_host_summit(int(item[0]), float(item[2]))
	if is_host() and Net.is_online():
		_clock_timer -= delta
		if _clock_timer <= 0.0:
			_clock_timer = 1.0
			_ev_clock.rpc(elapsed)
		_hash_timer -= delta
		if _hash_timer <= 0.0:
			_hash_timer = HASH_EVERY
			_ev_hash.rpc(state_hash())


# ---------------- Requests (any peer → host) ----------------

func _on_camp_trigger(index: int, body: Player) -> void:
	if body == local and index > int(progress.get(local.owner_peer, -1)):
		if is_host():
			_host_camp(local.owner_peer, index)
		else:
			_rq_camp.rpc_id(1, index)


func _on_summit_trigger(body: Player) -> void:
	if body == local and not summited.has(local.owner_peer):
		if is_host():
			_host_summit(local.owner_peer)
		else:
			_rq_summit.rpc_id(1)


@rpc("any_peer", "reliable")
func _rq_camp(index: int) -> void:
	if is_host():
		_host_camp(multiplayer.get_remote_sender_id(), index)


@rpc("any_peer", "reliable")
func _rq_summit() -> void:
	if is_host():
		_host_summit(multiplayer.get_remote_sender_id())


func _host_camp(peer: int, index: int, until := -1.0) -> void:
	var c: Player = climbers.get(peer)
	if c == null or index < 0 or index >= slide.camps.size() or index <= int(progress.get(peer, -1)):
		return
	var camp_pos: Vector3 = slide.camps[index].respawn
	if c.latest_position().distance_to(camp_pos) > SlideBuilder.CAMP_LENGTH + LAG_SLACK:
		_retry(peer, index, until)  # the host doesn't see them there (yet)
		return
	_ev_camp.rpc(peer, index)


func _host_summit(peer: int, until := -1.0) -> void:
	var c: Player = climbers.get(peer)
	if c == null or summited.has(peer):
		return
	if c.latest_position().distance_to(slide.summit) > 12.0 + LAG_SLACK:
		_retry(peer, -1, until)
		return
	_ev_summit.rpc(peer)


func _retry(peer: int, index: int, until: float) -> void:
	if until < 0.0:
		until = Time.get_ticks_msec() / 1000.0 + 1.0
	_pending.append([peer, index, until])


# ---------------- Events (host → everyone) ----------------

@rpc("authority", "call_local", "reliable")
func _ev_camp(peer: int, index: int) -> void:
	progress[peer] = maxi(int(progress.get(peer, -1)), index)
	var name_text := _name_of(peer)
	var lowest := index
	for p in climbers:
		lowest = mini(lowest, int(progress.get(p, -1)))
	if lowest > team_camp:
		team_camp = lowest
		announce.emit("Team camp: %s" % map.zones[team_camp + 1].title)
		print("Team camp reached: entering %s" % map.zones[team_camp + 1].title)
	else:
		announce.emit("%s reached camp %d" % [name_text, index + 1])


@rpc("authority", "call_local", "reliable")
func _ev_summit(peer: int) -> void:
	summited[peer] = true
	announce.emit("%s reached the summit!" % _name_of(peer))
	if summited.size() >= climbers.size() and not done:
		done = true
		announce.emit("Everyone's up! %s" % time_text())
		print("Summit reached by the whole team in %s" % time_text())
		finished.emit()


@rpc("authority", "call_remote", "unreliable_ordered")
func _ev_clock(t: float) -> void:
	elapsed = t


func time_text() -> String:
	var s := int(elapsed)
	return "%d:%02d" % [s / 60, s % 60]


func _name_of(peer: int) -> String:
	var c: Player = climbers.get(peer)
	return c.display_name if c else "?"


# ---------------- Looks, prizes and the changing hut ----------------

## Change what someone's wearing (your own, or a stand-in's in tests). Host-agreed, like
## everything else everyone sees.
func request_look(look: Dictionary, who: Player = null) -> void:
	who = who if who else local
	if who == null:
		return
	if is_host():
		_host_look(who.owner_peer, look)
	else:
		_rq_look.rpc_id(1, look)


@rpc("any_peer", "reliable")
func _rq_look(look: Dictionary) -> void:
	_host_look(multiplayer.get_remote_sender_id(), look)


func _host_look(peer: int, look: Dictionary) -> void:
	if climbers.has(peer):
		_ev_look.rpc(peer, Cosmetics.clean(look))


@rpc("authority", "call_local", "reliable")
func _ev_look(peer: int, look: Dictionary) -> void:
	var c: Player = climbers.get(peer)
	if c:
		c.set_look(look)
	if Net.roster.has(peer):
		Net.roster[peer]["look"] = look   # keep it for the lobby and the next run


## Touching a present. The host checks you're there, then tells everyone.
func request_find(i: int, who: Player = null) -> void:
	who = who if who else local
	if is_host():
		_host_find(who.owner_peer, i)
	else:
		_rq_find.rpc_id(1, i)


@rpc("any_peer", "reliable")
func _rq_find(i: int) -> void:
	_host_find(multiplayer.get_remote_sender_id(), i)


func _host_find(peer: int, i: int) -> void:
	var c: Player = climbers.get(peer)
	if c == null or i < 0 or i >= prizes.spots.size() or prizes.found_by(i, peer):
		return
	if c.latest_position().distance_to(prizes.spots[i]) > Prizes.HOST_REACH:
		return
	_ev_found.rpc(peer, i)


@rpc("authority", "call_local", "reliable")
func _ev_found(peer: int, i: int) -> void:
	if prizes.found_by(i, peer):
		return
	(prizes.found[i] as Array).append(peer)
	var id: String = prizes.items[i]
	announce.emit("%s found the %s!" % [_name_of(peer), Cosmetics.title(id)])
	var c: Player = climbers.get(peer)
	if c and c.is_local and c == local:
		Cosmetics.unlock(id)
		# Straight on: you're wearing it.
		var look := c.look.duplicate()
		look[Cosmetics.item(id).slot] = id
		Cosmetics.save_look(look)
		request_look(look, c)


## A striped beach changing hut at the side of the start pool, open towards the slide.
func _build_hut() -> void:
	hut = Node3D.new()
	hut.name = "ChangingHut"
	add_child(hut)
	hut.global_position = Vector3(slide.spawn.x + 5.2, slide.spawn.y - 1.2, slide.spawn.z - 3.8)
	hut.rotation.y = PI   # its open side faces up the course
	var m := Cosmetics.model("changing_hut")
	if m:
		hut.add_child(m)
	var body := StaticBody3D.new()
	hut.add_child(body)
	for box in [[Vector3(0, 1.2, 1.0), Vector3(2.4, 2.4, 0.12)], [Vector3(-1.2, 1.2, 0), Vector3(0.12, 2.4, 2.0)],
			[Vector3(1.2, 1.2, 0), Vector3(0.12, 2.4, 2.0)], [Vector3(0, 2.45, 0), Vector3(2.8, 0.12, 2.4)]]:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box[1]
		col.shape = shape
		col.position = box[0]
		body.add_child(col)
	var sign := Label3D.new()
	sign.text = "CHANGING HUT"
	sign.font_size = 64
	sign.pixel_size = 0.004
	sign.position = Vector3(0, 2.75, -1.05)
	sign.rotation.y = PI
	sign.modulate = Color(1, 1, 1)
	sign.outline_size = 12
	hut.add_child(sign)


func in_hut(c: Player) -> bool:
	if hut == null:
		return false
	var lp := hut.to_local(c.global_position)
	return absf(lp.x) < 1.1 and absf(lp.z) < 0.95 and lp.y > -0.5 and lp.y < 1.0


func open_wardrobe() -> void:
	if wardrobe or local == null:
		return
	wardrobe = Wardrobe.new()
	wardrobe.setup(self, local)
	add_child(wardrobe)
	wardrobe.closed.connect(func(): wardrobe = null)


# ---------------- Desync check ----------------

## A fingerprint of everything the host decides. Positions are left out on purpose
## (they're owned by each player and always a little behind on other machines).
func state_text() -> String:
	var parts: Array[String] = ["map=%s" % map.id, "seed=%d" % seed_value, "segs=%d" % slide.segments.size(),
		"team=%d" % team_camp, "done=%d" % int(done), "haz=%s" % slide.hazards.signature(),
		"balls=%s" % props.signature(), "prizes=%s" % prizes.signature()]
	var ids := climbers.keys()
	ids.sort()
	for p in ids:
		parts.append("P%d:c%d s%d %s" % [p, int(progress.get(p, -1)), int(summited.has(p)), Cosmetics.signature(climbers[p].look)])
	return " | ".join(parts)


func state_hash() -> int:
	return state_text().hash()


@rpc("authority", "call_remote", "unreliable_ordered")
func _ev_hash(host_hash: int) -> void:
	hash_checks += 1
	if host_hash == state_hash():
		_mismatch_streak = 0
		return
	# One mismatch can just be an event still in flight. Two in a row is a real desync.
	_mismatch_streak += 1
	if _mismatch_streak == 2:
		desyncs += 1
		push_warning("DESYNC with host. Local state: " + state_text())
		announce.emit("Desync detected (see log)")


# ---------------- World ----------------

func _build_environment() -> void:
	Run.make_environment(self, map)


## Sky, haze, a sea of cloud below and the sun, for `map` (also the menu's backdrop).
static func make_environment(parent: Node, map: MapDef) -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = map.sky_top
	sky_mat.sky_horizon_color = map.sky_horizon
	sky.sky_material = sky_mat
	sky_mat.ground_horizon_color = map.sky_horizon
	sky_mat.ground_bottom_color = map.sky_horizon.lerp(Color.WHITE, 0.6)
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	# Distance haze in the sky colour, so the top of the slide fades into the clouds.
	e.fog_enabled = true
	e.fog_light_color = map.sky_horizon
	e.fog_density = 0.0025
	e.fog_sky_affect = 0.0
	env.environment = e
	parent.add_child(env)
	# A sea of cloud below the slide: the whole thing stands in the sky.
	var clouds := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	clouds.mesh = plane
	clouds.position = Vector3(0, -60, 200)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = map.sky_horizon.lerp(map.sky_top, 0.45)
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	clouds.material_override = cmat
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(clouds)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)
	sun.shadow_enabled = true
	parent.add_child(sun)
