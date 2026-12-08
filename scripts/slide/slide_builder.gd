class_name SlideBuilder
extends Node3D
## Turns any MapDef + seed into a greybox slide: splash pool, ramps, rest ledges,
## camps (checkpoints) and a summit. Straight up +Z for now; curves and tubes later.

signal camp_reached(index: int, body: Player)
signal summit_reached(body: Player)

const RAMP_THICKNESS := 0.6
const WALL_HEIGHT := 1.6
const LEDGE_LENGTH := 3.0
const CAMP_LENGTH := 10.0
const RIDGE_SPACING := 3.0

var map: MapDef
var rng := RandomNumberGenerator.new()
## One entry per ramp: {zone, index, a, b, normal, surface, slope_deg, ridges}
var segments: Array[Dictionary] = []
## One entry per camp: {zone, respawn}
var camps: Array[Dictionary] = []
var spawn := Vector3.ZERO
var summit := Vector3.ZERO
var _materials := {}


func build(p_map: MapDef, seed_value: int) -> void:
	map = p_map
	rng.seed = seed_value
	for c in get_children():
		c.queue_free()
	segments.clear()
	camps.clear()

	var p := Vector3.ZERO
	# Splash pool at the bottom: a big flat landing.
	_platform(p + Vector3(0, 0, -7), Vector3(16, 1, 14), "pool", "pool")
	spawn = p + Vector3(0, 1.2, -8)

	for zi in map.zones.size():
		var zone: ZoneDef = map.zones[zi]
		for si in zone.segments:
			var length := rng.randf_range(zone.segment_length.x, zone.segment_length.y)
			var angle := deg_to_rad(rng.randf_range(zone.slope_deg.x, zone.slope_deg.y))
			var surface := _pick_surface(zone.surfaces)
			var ridged := rng.randf() < zone.ridge_chance
			var b := p + Vector3(0, length * sin(angle), length * cos(angle))
			var grabs := _ramp(p, b, zone.width, surface, ridged)
			var last := si == zone.segments - 1
			var ledge_next := last or (si + 1) % zone.rest_every == 0
			if ledge_next:
				# The lip where this ramp meets a ledge, camp or the summit.
				grabs.append(_grab_line(b, p, b, zone.width, "lip"))
			segments.append({
				"zone": zi, "index": si, "a": p, "b": b,
				"normal": Basis(Vector3.RIGHT, -angle).y,
				"surface": surface, "slope_deg": rad_to_deg(angle), "ridges": ridged,
				"grabs": grabs,
			})
			p = b
			if not last and ledge_next:
				_platform(p + Vector3(0, 0, LEDGE_LENGTH / 2), Vector3(zone.width, 1, LEDGE_LENGTH), "dry", "ledge")
				p.z += LEDGE_LENGTH
		# Camp at the end of each zone. The final zone ends at the summit instead.
		if zi < map.zones.size() - 1:
			var size := Vector3(zone.width + 4, 1, CAMP_LENGTH)
			var centre := p + Vector3(0, 0, CAMP_LENGTH / 2)
			_platform(centre, size, "dry", "camp")
			var respawn := centre + Vector3(0, 1.2, 0)
			camps.append({"zone": zi, "respawn": respawn})
			_trigger(centre, size, func(body: Player): camp_reached.emit(zi, body))
			p.z += CAMP_LENGTH
	var top_size := Vector3(14, 1, 12)
	var top_centre := p + Vector3(0, 0, 6)
	_platform(top_centre, top_size, "dry", "summit")
	_trigger(top_centre, top_size, func(body: Player): summit_reached.emit(body))
	summit = top_centre + Vector3(0, 1.2, 0)


## Down-the-slope direction at a position: from the ramp you're on (or the nearest one).
func downhill_at(pos: Vector3) -> Vector3:
	var best: Dictionary = {}
	var best_d := INF
	for seg in segments:
		var a: Vector3 = seg.a
		var b: Vector3 = seg.b
		var d := 0.0
		if pos.z < a.z:
			d = a.z - pos.z
		elif pos.z > b.z:
			d = pos.z - b.z
		if d < best_d:
			best_d = d
			best = seg
			if d == 0.0:
				break
	if best.is_empty():
		return Vector3(0, -0.4, -0.92).normalized()
	return (best.a - best.b).normalized()


func height() -> float:
	return summit.y - spawn.y


func _pick_surface(weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var r := rng.randf() * total
	for k in weights:
		r -= float(weights[k])
		if r <= 0.0:
			return k
	return weights.keys()[0]


## A sloped ramp whose top surface runs from a to b, with side walls and optional ridges.
## Returns the ridges' grab lines, bottom first.
func _ramp(a: Vector3, b: Vector3, width: float, surface: String, ridged: bool) -> Array[GrabLine]:
	var grabs: Array[GrabLine] = []
	var length := a.distance_to(b)
	var angle := atan2(b.y - a.y, b.z - a.z)
	var basis := Basis(Vector3.RIGHT, -angle)
	var mid := (a + b) / 2
	_box(Transform3D(basis, mid - basis.y * RAMP_THICKNESS / 2), Vector3(width, RAMP_THICKNESS, length), surface, surface)
	for side: float in [-1.0, 1.0]:
		var wall_pos: Vector3 = mid + basis.x * side * (width / 2 + 0.2) + basis.y * (WALL_HEIGHT / 2 - 0.1)
		_box(Transform3D(basis, wall_pos), Vector3(0.4, WALL_HEIGHT, length), "dry", "wall")
	if ridged:
		var t := RIDGE_SPACING
		while t < length - 1.0:
			var pos := a + (b - a) * (t / length) + basis.y * 0.1
			# Ridges are handholds, not walls: no collision, so a slide carries on over them.
			_box(Transform3D(basis, pos), Vector3(width - 0.2, 0.2, 0.3), "dry", "ridge", false)
			grabs.append(_grab_line(pos + basis.y * 0.1, a, b, width - 0.2, "ridge"))
			t += RIDGE_SPACING
	return grabs


## A grab line across the slide at `at`, on the slope running from a up to b.
func _grab_line(at: Vector3, a: Vector3, b: Vector3, width: float, kind: String) -> GrabLine:
	var line := GrabLine.new()
	line.position = at
	line.half_width = width / 2
	line.downhill = (a - b).normalized()
	line.normal = (-line.downhill).cross(line.axis).normalized()
	line.kind = kind
	add_child(line)
	return line


## A flat platform with its top at centre.y.
func _platform(centre: Vector3, size: Vector3, surface: String, colour_key: String) -> void:
	_box(Transform3D(Basis.IDENTITY, centre - Vector3(0, size.y / 2, 0)), size, surface, colour_key)


func _box(xform: Transform3D, size: Vector3, surface: String, colour_key: String, collide := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = xform
	body.set_meta("surface", surface)
	body.set_meta("piece", colour_key)
	if collide:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _material(colour_key)
	body.add_child(mesh)
	add_child(body)
	return body


## Calls on_enter(player) when a climber walks onto it.
func _trigger(centre: Vector3, size: Vector3, on_enter: Callable) -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2   # players
	area.position = centre + Vector3(0, 1.0, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 2.0, size.z)
	shape.shape = box
	area.add_child(shape)
	area.body_entered.connect(func(body: Node3D):
		if body is Player:
			on_enter.call(body))
	add_child(area)


func _material(key: String) -> StandardMaterial3D:
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = map.colour(key)
		m.roughness = 0.15 if key in ["wet", "ice", "slime", "pool"] else 0.7
		_materials[key] = m
	return _materials[key]
