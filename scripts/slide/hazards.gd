class_name Hazards
extends Node3D
## Things that move on the slide (Total Wipeout style). Every hazard's motion is a pure function
## of the run clock (`clock`, which Run sets from its host-synced `elapsed`), so all machines see
## the same swing with no extra traffic. A hit only acts on the climber this machine owns: it
## calls Player.knock(), and everyone else sees the result in that climber's sync.
##   sweeper  a padded arm spinning round a post at knee height: jump it or go in the drink
##   punch    a boxing glove on a spring that shoots out of the side wall on a beat: it shoves you
##            across and down the slide (watch the wind-up, time your dash past)
##   cannon   a foam cannon at the top of a ramp fires a big foam ball down its lane on a beat:
##            dodge sideways or get bowled back down
## (The big red balls don't move: they're bouncy bodies, built by SlideBuilder._balls.)

const SWEEP_KNOCK := 9.0      ## m/s sideways off the arm...
const SWEEP_LIFT := 4.0       ## ...and up
const PUNCH_KNOCK := 8.0
const CANNON_KNOCK := 9.0
## A punch's beat (fractions of its period): wind up, shoot out, hold, pull back.
const PUNCH_WIND := 0.18
const PUNCH_OUT := 0.06
const PUNCH_HOLD := 0.12
const PUNCH_BACK := 0.2

var clock := 0.0              ## seconds into the run (Run keeps this in step with the host)
var driven := false           ## Run sets clock each frame; otherwise it just counts up
## {kind, pivot (Node3D), area (Area3D), centre, speed (rev/s), phase (rad)}
var list: Array[Dictionary] = []


## A sweeper at `centre` (floor height), arm `reach` long at knee height, `speed` revs per second
## (sign = direction), starting at `phase`.
func add_sweeper(centre: Vector3, reach: float, speed: float, phase: float, arms := 2) -> void:
	var pivot := Node3D.new()
	pivot.position = centre
	add_child(pivot)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2   # players
	pivot.add_child(area)
	for k in arms:
		var a := TAU * k / arms
		var dir := Vector3(sin(a), 0, cos(a))
		var mid := dir * (0.45 + reach / 2)
		var basis := Basis.looking_at(dir, Vector3.UP)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.7, 0.7, reach)
		shape.shape = box
		shape.transform = Transform3D(basis, mid + Vector3.UP * 0.55)
		area.add_child(shape)
		var model := _model("sweeper_arm")
		if model:
			model.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), dir * 0.45 + Vector3.UP * 0.55)
			model.scale = Vector3(1, 1, reach / 5.5)
			pivot.add_child(model)
		else:
			var mi := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.3
			cap.height = reach
			mi.mesh = cap
			mi.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI / 2), mid + Vector3.UP * 0.55)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(1.0, 0.3, 0.25)
			mi.material_override = m
			pivot.add_child(mi)
	list.append({"kind": "sweeper", "pivot": pivot, "area": area, "centre": centre, "speed": speed, "phase": phase})
	_pose(list[-1])


## A glove in the side wall at `mount` (on the wall, at chest height), punching `inward` (across
## the slide) up to `reach` metres, every `period` seconds from `phase`. `down`: downhill.
func add_punch(mount: Vector3, inward: Vector3, down: Vector3, reach: float, period: float, phase: float) -> void:
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis.looking_at(-inward, Vector3.UP), mount)
	add_child(holder)
	var plate := _model("punch_mount")
	if plate:
		holder.add_child(plate)
	var spring := _model("punch_spring")
	if spring:
		holder.add_child(spring)
	var glove := Node3D.new()
	holder.add_child(glove)
	var gm := _model("boxing_glove")
	if gm:
		glove.add_child(gm)
	else:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.35
		sm.height = 0.7
		mi.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.9, 0.1, 0.1)
		mi.material_override = m
		glove.add_child(mi)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	shape.shape = sphere
	area.add_child(shape)
	glove.add_child(area)
	list.append({"kind": "punch", "centre": mount, "inward": inward, "down": down, "reach": reach, "speed": 1.0 / period,
		"phase": phase, "period": period, "glove": glove, "spring": spring, "area": area})
	_pose(list[-1])


## How far out a punch is at run time t (0 in the wall .. 1 fully out), and whether it's
## shooting out right now (the bit that hits hard).
static func punch_out(h: Dictionary, t: float) -> Vector2:
	var u := fposmod((t - float(h.phase)) / float(h.period), 1.0)
	var e := 0.0
	var shooting := 0.0
	if u < PUNCH_WIND:
		e = -0.08 * sin(u / PUNCH_WIND * PI)       # a little wind-up: pulls back into the wall
	elif u < PUNCH_WIND + PUNCH_OUT:
		e = (u - PUNCH_WIND) / PUNCH_OUT
		shooting = 1.0
	elif u < PUNCH_WIND + PUNCH_OUT + PUNCH_HOLD:
		e = 1.0
		shooting = 1.0
	elif u < PUNCH_WIND + PUNCH_OUT + PUNCH_HOLD + PUNCH_BACK:
		e = 1.0 - (u - PUNCH_WIND - PUNCH_OUT - PUNCH_HOLD) / PUNCH_BACK
	return Vector2(e, shooting)


## A foam cannon at `muzzle` firing foam balls along `dir` for `length` metres at `speed`, every
## `period` seconds from `phase`.
func add_cannon(muzzle: Vector3, dir: Vector3, length: float, speed: float, period: float, phase: float) -> void:
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), muzzle)
	add_child(holder)
	var gun := _model("foam_cannon")
	if gun:
		holder.add_child(gun)
	# Something solid to bump into (not the barrel tip: balls leave from there).
	var body := StaticBody3D.new()
	body.set_meta("surface", "dry")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.1, 1.2)
	col.shape = box
	col.position = Vector3(0, -0.4, -0.9)
	body.add_child(col)
	holder.add_child(body)
	var ball := Node3D.new()
	add_child(ball)
	var bm := _model("foam_ball")
	if bm:
		ball.add_child(bm)
	else:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.8
		sm.height = 1.6
		mi.mesh = sm
		ball.add_child(mi)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.85
	shape.shape = sphere
	area.add_child(shape)
	ball.add_child(area)
	list.append({"kind": "cannon", "centre": muzzle, "dir": dir, "length": length, "speed": speed,
		"period": period, "phase": phase, "gun": holder, "ball": ball, "area": area})
	_pose(list[-1])


## How far down its lane a cannon's ball is at run time t (metres), or -1 if none is flying.
static func cannon_ball(h: Dictionary, t: float) -> float:
	var since := fposmod(t - float(h.phase), float(h.period))
	var d := since * float(h.speed)
	return d if d <= float(h.length) else -1.0


## The arm's angle at a run time (radians).
static func sweeper_angle(h: Dictionary, t: float) -> float:
	return float(h.phase) + TAU * float(h.speed) * t


## Fingerprint of the hazards for the desync check: what's here and how it's timed.
func signature() -> String:
	var parts: Array[String] = []
	for h in list:
		parts.append("%s@%.1f,%.1f:%.2f/%.2f" % [h.kind, h.centre.x, h.centre.z, h.speed, h.phase])
	return ";".join(parts)


func _physics_process(delta: float) -> void:
	if not driven:
		clock += delta
	for h in list:
		_pose(h)
		match h.kind:
			"sweeper":
				_sweep_hits(h)
			"punch":
				if punch_out(h, clock).y > 0.0:
					_hits(h, Vector3(h.inward) * PUNCH_KNOCK + Vector3(h.down) * 2.5 + Vector3.UP * 3.0)
			"cannon":
				if cannon_ball(h, clock) >= 0.0:
					_hits(h, Vector3(h.dir) * CANNON_KNOCK + Vector3.UP * 3.5)


func _pose(h: Dictionary) -> void:
	match h.kind:
		"sweeper":
			(h.pivot as Node3D).rotation.y = sweeper_angle(h, clock)
		"punch":
			var e := punch_out(h, clock).x
			var out := float(h.reach) * e
			# The holder looks along -inward, so inward is its +Z.
			(h.glove as Node3D).position = Vector3(0, 0, 0.15 + maxf(out, -0.1))
			if h.spring:
				(h.spring as Node3D).scale = Vector3(1, 1, maxf(0.05, 0.15 + out))
		"cannon":
			var d := cannon_ball(h, clock)
			var ball := h.ball as Node3D
			ball.visible = d >= 0.0
			if d >= 0.0:
				ball.global_position = Vector3(h.centre) + Vector3(h.dir) * d + Vector3.UP * 0.15
				ball.rotation.x = -d / 0.8          # rolling
			# The barrel kicks back as it fires.
			var since := fposmod(clock - float(h.phase), float(h.period))
			var kick := 0.25 * exp(-since * 8.0)
			(h.gun as Node3D).position = Vector3(h.centre) - Vector3(h.dir) * kick


## Knock the local climber if this hazard's area has them.
func _hits(h: Dictionary, impulse: Vector3) -> void:
	for body in (h.area as Area3D).get_overlapping_bodies():
		var p := body as Player
		if p and p.is_local:
			p.knock(impulse)


func _sweep_hits(h: Dictionary) -> void:
	var area: Area3D = h.area
	for body in area.get_overlapping_bodies():
		var p := body as Player
		if p == null or not p.is_local:
			continue
		var out := p.global_position - Vector3(h.centre)
		out.y = 0
		# The arm moves round the post: you get thrown the way it's going, and a bit outwards.
		var along := Vector3.UP.cross(out).normalized() * signf(float(h.speed))
		p.knock((along + out.normalized() * 0.5).normalized() * SWEEP_KNOCK + Vector3.UP * SWEEP_LIFT)


func _model(name: String) -> Node3D:
	var path := "res://assets/models/slide/%s/%s.glb" % [name, name]
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D
