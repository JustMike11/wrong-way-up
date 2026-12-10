class_name Props
extends Node3D
## Beach balls to mess about with: pick one up (E), throw it at your mates (left-click / R).
##
## The host simulates every ball with real physics and sends where they are 10 times a second;
## other machines just glide their copies there. Who is holding which ball is a host decision
## (request_hold → host check → _ev_hold), so it's in Run.state_text().
## A fast ball thrown by someone that hits a climber bonks them (the host tells their owner).

const RADIUS := 0.32
const SNAP_RATE := 0.1          ## seconds between ball snapshots from the host
const BONK_SPEED := 5.0         ## a ball has to be going this fast to bonk you
const BONK_PUSH := 0.45         ## how much of the ball's speed you get
const PER_SPOT := 3             ## balls in the start pool and at each camp
const HOLD_UP := 1.15           ## a held ball sits at chest height...
const HOLD_FWD := 0.7           ## ...out in front

var run: Node
var balls: Array[RigidBody3D] = []
var held := {}                  ## ball id -> peer holding it
var _thrower := {}              ## ball id -> peer who threw it (until it slows down or hits someone)
var _target := {}               ## clients: ball id -> where the host says it is
var _snap_timer := 0.0
var bonks := 0                  ## climbers bonked (host count, for tests)


func setup(r: Node, spots: Array[Vector3]) -> void:
	run = r
	for s in spots:
		for i in PER_SPOT:
			var a := TAU * i / PER_SPOT
			_add_ball(s + Vector3(cos(a) * 1.4, 0.6 + 0.2 * i, sin(a) * 1.4))


func _add_ball(pos: Vector3) -> void:
	var b := RigidBody3D.new()
	b.name = "Ball%d" % balls.size()
	b.mass = 0.3
	b.linear_damp = 0.15
	b.angular_damp = 0.5
	b.continuous_cd = true
	b.collision_layer = 4      # balls
	b.collision_mask = 1 | 4   # the world and each other (climbers walk through them)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.65
	pm.friction = 0.4
	b.physics_material_override = pm
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	shape.shape = sphere
	b.add_child(shape)
	b.add_child(_look())
	add_child(b)
	b.global_position = pos
	if not Net.is_host():
		b.freeze = true
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	balls.append(b)


func _look() -> Node3D:
	var path := "res://assets/models/park/beach_ball/beach_ball.glb"
	if ResourceLoader.exists(path):
		var root := Node3D.new()
		var m := (load(path) as PackedScene).instantiate() as Node3D
		m.scale = Vector3.ONE * RADIUS / 0.5
		m.position = Vector3.DOWN * RADIUS
		root.add_child(m)
		return root
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = RADIUS
	s.height = RADIUS * 2
	mi.mesh = s
	return mi


# --- Asking -------------------------------------------------------------------

## The nearest ball nobody is holding, within reach (or -1).
func nearest_free(pos: Vector3, reach: float) -> int:
	var best := -1
	var best_d := reach
	for i in balls.size():
		if held.has(i):
			continue
		var d := distance(i, pos)
		if d < best_d:
			best = i
			best_d = d
	return best


## From a climber's feet to the ball, ignoring how high the ball sits.
func distance(id: int, feet: Vector3) -> float:
	var p := balls[id].global_position
	return Vector2(p.x - feet.x, p.z - feet.z).length() + maxf(0.0, absf(p.y - feet.y - 0.6) - 0.8)


func held_by(peer: int) -> int:
	for id in held:
		if held[id] == peer:
			return id
	return -1


func holder_of(id: int) -> int:
	return int(held.get(id, 0))


func request_hold(id: int, who: Player) -> void:
	if Net.is_host():
		_host_hold(id, who.owner_peer)   # (who: so stand-in climbers in tests can play too)
	else:
		_rq_hold.rpc_id(1, id)


func throw_ball(id: int, who: Player, pos: Vector3, vel: Vector3) -> void:
	if Net.is_host():
		_host_throw(id, who.owner_peer, pos, vel)
	else:
		_rq_throw.rpc_id(1, id, pos, vel)


@rpc("any_peer", "reliable")
func _rq_hold(id: int) -> void:
	_host_hold(id, multiplayer.get_remote_sender_id())


@rpc("any_peer", "reliable")
func _rq_throw(id: int, pos: Vector3, vel: Vector3) -> void:
	_host_throw(id, multiplayer.get_remote_sender_id(), pos, vel)


func _host_hold(id: int, peer: int) -> void:
	if id < 0 or id >= balls.size() or held.has(id) or held.values().has(peer):
		return
	var c := Player.find(get_tree(), peer)
	if c == null or distance(id, c.latest_position()) > Player.CARRY_RANGE + 0.8:
		return
	_ev_hold.rpc(id, peer)


func _host_throw(id: int, peer: int, pos: Vector3, vel: Vector3) -> void:
	if holder_of(id) != peer:
		return
	_ev_throw.rpc(id, pos, vel.limit_length(Player.BALL_THROW + 4.0))


@rpc("authority", "call_local", "reliable")
func _ev_hold(id: int, peer: int) -> void:
	held[id] = peer
	var b := balls[id]
	b.freeze = true
	b.collision_layer = 0
	_thrower.erase(id)
	var c := Player.find(get_tree(), peer)
	if c and c.is_local:
		c.held_ball = id


@rpc("authority", "call_local", "reliable")
func _ev_throw(id: int, pos: Vector3, vel: Vector3) -> void:
	var peer := holder_of(id)
	held.erase(id)
	var b := balls[id]
	b.collision_layer = 4
	b.global_position = pos
	_target[id] = pos
	if Net.is_host():
		b.freeze = false
		b.linear_velocity = vel
		b.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 8.0
		_thrower[id] = peer
	var c := Player.find(get_tree(), peer)
	if c and c.is_local:
		c.held_ball = -1


## A climber left (or got reset): let go of their ball where it is.
func release_of(peer: int) -> void:
	if not Net.is_host():
		return
	for id in held.keys():
		if held[id] == peer:
			var b := balls[id]
			_ev_throw.rpc(id, b.global_position, Vector3.ZERO)


# --- Moving -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	# A held ball sits in its holder's hands, on every machine.
	for id in held:
		var c := Player.find(get_tree(), held[id])
		if c == null:
			continue
		var fwd := -c.global_basis.z
		balls[id].global_position = c.latest_position() + Vector3.UP * HOLD_UP + fwd * HOLD_FWD
	if Net.is_host():
		_host_step(delta)
	else:
		for id in _target:
			if held.has(id):
				continue
			var b := balls[id]
			b.global_position = b.global_position.lerp(_target[id], minf(1.0, delta * 12.0))


func _host_step(delta: float) -> void:
	_bonk_check()
	_snap_timer -= delta
	if _snap_timer <= 0.0 and Net.is_online():
		_snap_timer = SNAP_RATE
		var ps := PackedVector3Array()
		for b in balls:
			ps.append(b.global_position)
		_ev_snap.rpc(ps)
	# A ball that falls off the course comes back to where it started.
	for i in balls.size():
		var b := balls[i]
		if not held.has(i) and run and b.global_position.y < run.spawn_point(1).y - 60.0:
			b.global_position = run.spawn_point(1) + Vector3(0, 2, 3)
			b.linear_velocity = Vector3.ZERO


## A thrown ball that's still flying fast bonks the first climber (not the thrower) it touches.
func _bonk_check() -> void:
	for id in _thrower.keys():
		var b := balls[id]
		var v := b.linear_velocity
		if v.length() < BONK_SPEED:
			_thrower.erase(id)
			continue
		for c in get_tree().get_nodes_in_group(Player.GROUP):
			var p := c as Player
			if p.owner_peer == _thrower[id]:
				continue
			var centre := p.latest_position() + Vector3.UP * 0.9
			if b.global_position.distance_to(centre) < RADIUS + 0.55:
				bonks += 1
				var push := v * BONK_PUSH + Vector3.UP * 3.0
				if p.is_local:
					p._bonked(push)
				else:
					p._bonked.rpc_id(p.owner_peer, push)
				b.linear_velocity = -v * 0.3 + Vector3.UP * 2.0
				_thrower.erase(id)
				break


@rpc("authority", "call_remote", "unreliable_ordered")
func _ev_snap(ps: PackedVector3Array) -> void:
	for i in mini(ps.size(), balls.size()):
		_target[i] = ps[i]


## For the desync check: who holds what.
func signature() -> String:
	var ids := held.keys()
	ids.sort()
	var parts: Array[String] = []
	for id in ids:
		parts.append("%d:%d" % [id, held[id]])
	return ",".join(parts)
