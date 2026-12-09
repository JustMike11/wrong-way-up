class_name Hazards
extends Node3D
## Things that move on the slide (Total Wipeout style). Every hazard's motion is a pure function
## of the run clock (`clock`, which Run sets from its host-synced `elapsed`), so all machines see
## the same swing with no extra traffic. A hit only acts on the climber this machine owns: it
## calls Player.knock(), and everyone else sees the result in that climber's sync.
##   sweeper  a padded arm spinning round a post at knee height: jump it or go in the drink
## (The big red balls don't move: they're bouncy bodies, built by SlideBuilder._balls.)

const SWEEP_KNOCK := 9.0      ## m/s sideways off the arm...
const SWEEP_LIFT := 4.0       ## ...and up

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
		if h.kind == "sweeper":
			_sweep_hits(h)


func _pose(h: Dictionary) -> void:
	if h.kind == "sweeper":
		(h.pivot as Node3D).rotation.y = sweeper_angle(h, clock)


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
