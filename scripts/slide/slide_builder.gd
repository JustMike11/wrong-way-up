class_name SlideBuilder
extends Node3D
## Turns any MapDef + seed into a greybox slide. The course follows a heading that can
## turn, built from pieces each zone picks by weight (ZoneDef.pieces):
##   straight  a ramp, maybe with foothold ridges
##   turn      a banked curve (zones with `spiral` always turn the same way: helter-skelter)
##   step      a sheer wall with a lip on top: jump and grab, boost, or get hauled up
##   split     two lanes side by side: a steep fast chute, or gentler ridged ramps with a step
## Rest ledges between pieces, a camp (checkpoint) at the end of each zone, the summit at
## the top. Ramps are U-shaped troughs; `tube` zones get a roof. Pillars drop into the clouds.

signal camp_reached(index: int, body: Player)
signal summit_reached(body: Player)

const RAMP_THICKNESS := 0.6
const SIDE_HEIGHT := 1.5
const SIDE_LEAN := 35.0          ## degrees the trough sides lean outwards
const TUBE_HEIGHT := 2.8
const BARRIER_HEIGHT := 3.0      ## invisible upright wall along each side of a ramp
const LEDGE_LENGTH := 3.0
const CAMP_LENGTH := 10.0
const RIDGE_SPACING := 3.0
const STEP_LANDING := 1.8        ## flat top of a step
const PILLAR_FLOOR := -60.0      ## pillars stop in the clouds
const MAX_HEADING := deg_to_rad(110.0)  ## turns steer back once the route swings this far

var map: MapDef
var rng := RandomNumberGenerator.new()
## One entry per ramp: {zone, index, a, b, normal, right, surface, slope_deg, ridges, grabs, width,
## kind (straight / turn / chute / lane)}
var segments: Array[Dictionary] = []
## One entry per camp: {zone, respawn, heading}
var camps: Array[Dictionary] = []
## Every step's lip (for tests / screenshots): {zone, lip, height}
var steps: Array[Dictionary] = []
var splits: Array[Dictionary] = []
var spawn := Vector3.ZERO
var summit := Vector3.ZERO

var _p := Vector3.ZERO             ## where the course has got to (top surface)
var _yaw := 0.0                    ## heading as a yaw angle (0 = +Z)
var _materials := {}
var _piece_index := 0
var _pillars: Array = []           ## [top, below]: placed at the end, once we know what's underneath


func build(p_map: MapDef, seed_value: int) -> void:
	map = p_map
	rng.seed = seed_value
	for c in get_children():
		c.queue_free()
	segments.clear()
	camps.clear()
	steps.clear()
	splits.clear()
	_p = Vector3.ZERO
	_yaw = 0.0
	_pillars.clear()

	# Splash pool at the bottom: a big flat landing.
	_flat(_p + Vector3(0, 0, -7), Vector3(16, 1, 14), "pool", "pool")
	spawn = _p + Vector3(0, 1.2, -8)

	for zi in map.zones.size():
		var zone: ZoneDef = map.zones[zi]
		var turn_dir := 1.0 if rng.randf() < 0.5 else -1.0
		for pi in zone.segments:
			_piece_index = pi
			var kind := _pick(zone.pieces)
			if pi == 0 and kind in ["step", "split"]:
				kind = "straight"   # start each zone gently
			match kind:
				"turn":
					_turn(zi, zone, turn_dir if zone.spiral else 0.0)
				"step":
					_step(zi, zone)
				"split":
					_split(zi, zone)
				_:
					_straight(zi, zone)
			var last := pi == zone.segments - 1
			if not last and (pi + 1) % zone.rest_every == 0:
				_flat(_p + _fwd() * LEDGE_LENGTH / 2, Vector3(zone.width, 1, LEDGE_LENGTH), "dry", "ledge")
				_p += _fwd() * LEDGE_LENGTH
		# Camp at the end of each zone. The final zone ends at the summit instead.
		if zi < map.zones.size() - 1:
			var size := Vector3(zone.width + 4, 1, CAMP_LENGTH)
			var centre := _p + _fwd() * CAMP_LENGTH / 2
			_flat(centre, size, "dry", "camp")
			_pillar(centre, 0.6)
			var respawn := centre + Vector3(0, 1.2, 0)
			camps.append({"zone": zi, "respawn": respawn, "heading": _fwd()})
			_trigger(centre, size, func(body: Player): camp_reached.emit(zi, body))
			_p += _fwd() * CAMP_LENGTH
	var top_size := Vector3(14, 1, 12)
	var top_centre := _p + _fwd() * 6
	_flat(top_centre, top_size, "dry", "summit")
	_pillar(top_centre, 0.8)
	_trigger(top_centre, top_size, func(body: Player): summit_reached.emit(body))
	summit = top_centre + Vector3(0, 1.2, 0)
	_place_pillars()


func height() -> float:
	return summit.y - spawn.y


## Down-the-slope direction at a position: from the nearest ramp.
func downhill_at(pos: Vector3) -> Vector3:
	var best: Dictionary = {}
	var best_d := INF
	for seg in segments:
		var a: Vector3 = seg.a
		var b: Vector3 = seg.b
		var ab := b - a
		var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := pos.distance_squared_to(a + ab * t)
		if d < best_d:
			best_d = d
			best = seg
	if best.is_empty():
		return Vector3(0, -0.4, -0.92).normalized()
	return (best.a - best.b).normalized()


## The lip just below camp `zone + 1`: the top of the ramp or step that leads onto it.
func camp_lip(zone: int) -> GrabLine:
	var camp: Vector3 = camps[zone].respawn
	var best: GrabLine = null
	var best_d := INF
	for n in get_children():
		var g := n as GrabLine
		if g == null or g.kind != "lip" or g.global_position.y > camp.y:
			continue
		var d := g.global_position.distance_to(camp)
		if d < best_d:
			best = g
			best_d = d
	return best


# --- Pieces -----------------------------------------------------------------

func _straight(zi: int, zone: ZoneDef, lip := true) -> void:
	var length := rng.randf_range(zone.segment_length.x, zone.segment_length.y)
	var angle := deg_to_rad(rng.randf_range(zone.slope_deg.x, zone.slope_deg.y))
	var surface := _pick(zone.surfaces)
	var ridged := rng.randf() < zone.ridge_chance
	var seg := _ramp(zi, zone, _p, _fwd(), length, angle, zone.width, surface, ridged)
	_p = seg.b
	if lip:
		_end_lip(zi, zone, seg)


## A banked curve. dir = +1 right, -1 left, 0 = pick (steering back towards the middle).
func _turn(zi: int, zone: ZoneDef, dir: float) -> void:
	if dir == 0.0:
		dir = 1.0 if rng.randf() < 0.5 else -1.0
		if absf(_yaw) > MAX_HEADING * 0.6:
			dir = -signf(_yaw)
	var total := deg_to_rad(rng.randf_range(60.0, 110.0)) * dir
	if not zone.spiral and absf(_yaw + total) > MAX_HEADING:
		total = -total
	var arc := rng.randf_range(14.0, 22.0)
	var parts := 10
	var angle := deg_to_rad(rng.randf_range(zone.slope_deg.x, lerpf(zone.slope_deg.x, zone.slope_deg.y, 0.5)))
	var surface := _pick(zone.surfaces)
	var seg: Dictionary
	for i in parts:
		_yaw += total / parts / 2.0
		seg = _ramp(zi, zone, _p, _fwd(), arc / parts, angle, zone.width, surface, false,
			-signf(total) * deg_to_rad(zone.bank_deg), absf(total / parts) * zone.width * 0.5 + 0.15, "turn")
		_yaw += total / parts / 2.0
		_p = seg.b
	_end_lip(zi, zone, seg)


## A sheer wall: a short run-up, then a face of `height` with a lip to grab on top.
func _step(zi: int, zone: ZoneDef) -> void:
	_straight(zi, zone, false)   # the run-up ends at the foot of the wall, not at a lip
	var h := rng.randf_range(zone.step_height.x, zone.step_height.y)
	_build_step(zi, zone, _p, _fwd(), zone.width, h)
	_p += Vector3.UP * h + _fwd() * STEP_LANDING


func _build_step(zi: int, zone: ZoneDef, at: Vector3, fwd: Vector3, width: float, h: float) -> void:
	var basis := _flat_basis(fwd)
	var size := Vector3(width, h + 1.0, STEP_LANDING)
	_box(Transform3D(basis, at + fwd * STEP_LANDING / 2 + Vector3.UP * (h - size.y / 2)), size, "dry", "step")
	# Side cheeks so the step reads as part of the trough.
	for side: float in [-1.0, 1.0]:
		_box(Transform3D(basis, at + basis.x * side * (width / 2 + 0.15) + fwd * STEP_LANDING / 2 + Vector3.UP * (h + 0.4 - size.y / 2)),
			Vector3(0.3, size.y + 0.8, STEP_LANDING), "dry", "wall")
	var lip := _grab_line(at + Vector3.UP * h, Vector3.DOWN, basis.x, width - 0.3, "lip", fwd)
	steps.append({"zone": zi, "lip": lip, "height": h})
	_pillar(at + fwd * STEP_LANDING / 2, h + 0.5)


## Two lanes from a wide fork ledge to a wide merge ledge: a steep chute (fast, slippery,
## no holds) or gentler ridged ramps with a step in the middle.
func _split(zi: int, zone: ZoneDef) -> void:
	var fwd := _fwd()
	var right := _flat_basis(fwd).x
	var lane_w := maxf(zone.width * 0.6, 4.0)
	var gap := 1.2
	var span := lane_w * 2 + gap
	_flat(_p + fwd * 1.5, Vector3(span + 1.0, 1, 3.0), "dry", "ledge")
	var start := _p + fwd * 3.0
	var dist := rng.randf_range(16.0, 22.0)
	var chute_angle := deg_to_rad(minf(zone.slope_deg.y + 6.0, 38.0))
	var rise := dist * tan(chute_angle)
	var chute_side := 1.0 if rng.randf() < 0.5 else -1.0
	var offset := (lane_w + gap) / 2
	# The chute.
	var chute_surface := "slime" if zone.surfaces.has("slime") else ("ice" if zone.surfaces.has("ice") else "wet")
	var a1 := start + right * offset * chute_side
	var chute := _ramp(zi, zone, a1, fwd, dist / cos(chute_angle), chute_angle, lane_w, chute_surface, false, 0.0, 0.0, "chute")
	# The steps lane: ramp, step, ramp.
	var step_h := clampf(rise * 0.3, zone.step_height.x, zone.step_height.y)
	var ramp_rise := (rise - step_h) / 2.0
	var ramp_run := (dist - STEP_LANDING) / 2.0
	var easy_angle := atan2(ramp_rise, ramp_run)
	var a2 := start - right * offset * chute_side
	var r1 := _ramp(zi, zone, a2, fwd, Vector2(ramp_run, ramp_rise).length(), easy_angle, lane_w, "dry", true, 0.0, 0.0, "lane")
	_build_step(zi, zone, r1.b, fwd, lane_w, step_h)
	var r2_start: Vector3 = r1.b + Vector3.UP * step_h + fwd * STEP_LANDING
	var r2 := _ramp(zi, zone, r2_start, fwd, Vector2(ramp_run, ramp_rise).length(), easy_angle, lane_w, "dry", true, 0.0, 0.0, "lane")
	# Merge ledge, with lips on both lanes.
	var top: Vector3 = start + fwd * dist + Vector3.UP * rise
	_flat(top + fwd * 1.5, Vector3(span + 1.0, 1, 3.0), "dry", "ledge")
	_end_lip(zi, zone, chute, true)
	_end_lip(zi, zone, r2, true)
	splits.append({"zone": zi, "chute": chute, "steps": [r1, r2], "fork": _p, "merge": top, "fwd": fwd})
	_p = top + fwd * 3.0


# --- Building blocks --------------------------------------------------------

## A ramp starting at `a`, heading `fwd` (horizontal), rising at `angle`. U-shaped trough
## (or a tube in tube zones), optional foothold ridges. `bank` rolls it towards the inside
## of a turn; `extend` lengthens the box forwards so curve pieces overlap.
func _ramp(zi: int, zone: ZoneDef, a: Vector3, fwd: Vector3, length: float, angle: float, width: float,
		surface: String, ridged: bool, bank := 0.0, extend := 0.0, kind := "straight") -> Dictionary:
	var b := a + fwd * length * cos(angle) + Vector3.UP * length * sin(angle)
	var f := (b - a).normalized()
	var x := Vector3.UP.cross(fwd).normalized()
	var y := f.cross(x).normalized()
	var basis := Basis(x, y, f)
	if bank != 0.0:
		basis = basis.rotated(f, bank)
	var mid := (a + b) / 2 + f * extend / 2
	var full := length + extend
	_box(Transform3D(basis, mid - basis.y * RAMP_THICKNESS / 2), Vector3(width, RAMP_THICKNESS, full), surface, surface)
	if zone.tube:
		for side: float in [-1.0, 1.0]:
			_box(Transform3D(basis, mid + basis.x * side * (width / 2 + 0.15) + basis.y * (TUBE_HEIGHT / 2 - 0.2)),
				Vector3(0.3, TUBE_HEIGHT, full), "dry", "wall")
		_box(Transform3D(basis, mid + basis.y * TUBE_HEIGHT), Vector3(width + 0.6, 0.25, full), "dry", "tube", true)
	else:
		for side: float in [-1.0, 1.0]:
			# The leaning side is looks only; an upright invisible barrier does the work, so a
			# fast slide can't ride up the lean like a ramp and fly off the course.
			var sb := basis.rotated(f, -side * deg_to_rad(SIDE_LEAN))
			var pos: Vector3 = mid + basis.x * side * (width / 2) + sb.y * (SIDE_HEIGHT / 2 - 0.15)
			_box(Transform3D(sb, pos), Vector3(0.25, SIDE_HEIGHT, full), "dry", "wall", false)
			_barrier(Transform3D(basis, mid + basis.x * side * (width / 2 + 0.2) + basis.y * (BARRIER_HEIGHT / 2 - 0.3)),
				Vector3(0.4, BARRIER_HEIGHT, full))
	var grabs: Array[GrabLine] = []
	if ridged:
		var t := RIDGE_SPACING
		while t < length - 1.0:
			var pos := a + (b - a) * (t / length) + basis.y * 0.1
			# Ridges are handholds, not walls: no collision, so a slide carries on over them.
			_box(Transform3D(basis, pos), Vector3(width - 0.2, 0.2, 0.3), "dry", "ridge", false)
			grabs.append(_grab_line(pos + basis.y * 0.1, -f, basis.x, width - 0.2, "ridge"))
			t += RIDGE_SPACING
	if segments.size() % 2 == 0:
		_pillar(a, RAMP_THICKNESS)
	var seg := {
		"zone": zi, "index": _piece_index, "a": a, "b": b, "normal": basis.y, "right": basis.x,
		"surface": surface, "slope_deg": rad_to_deg(angle), "ridges": ridged, "grabs": grabs, "width": width,
		"kind": kind,
	}
	segments.append(seg)
	return seg


## The lip at the top of a ramp, when what follows is flat (ledge, camp, step top, summit).
func _end_lip(zi: int, zone: ZoneDef, seg: Dictionary, force := false) -> void:
	var last := _piece_index == zone.segments - 1
	if force or last or (_piece_index + 1) % zone.rest_every == 0:
		var a: Vector3 = seg.a
		var b: Vector3 = seg.b
		seg.grabs.append(_grab_line(b, (a - b).normalized(), seg.right, float(seg.width) - 0.3, "lip"))


## A grab line across the course at `at`. `downhill` is the way down the surface below it,
## `axis` runs along it, `climb` is where you go when you pull up over it.
func _grab_line(at: Vector3, downhill: Vector3, axis: Vector3, width: float, kind: String, climb := Vector3.ZERO) -> GrabLine:
	var line := GrabLine.new()
	line.position = at
	line.half_width = width / 2
	line.axis = axis.normalized()
	line.downhill = downhill.normalized()
	line.normal = (-line.downhill).cross(line.axis).normalized()
	line.climb = climb if climb != Vector3.ZERO else -line.downhill
	line.kind = kind
	add_child(line)
	return line


## A flat platform with its top at centre.y, lined up with the current heading.
func _flat(centre: Vector3, size: Vector3, surface: String, colour_key: String) -> void:
	_box(Transform3D(_flat_basis(_fwd()), centre - Vector3(0, size.y / 2, 0)), size, surface, colour_key)


## Ask for a support pillar under `top` (placed by _place_pillars at the end).
func _pillar(top: Vector3, below: float) -> void:
	_pillars.append([top, below])


## Pillars from just under each requested point down into the clouds (looks only), unless
## another part of the route runs underneath: a pillar must never go through the slide.
func _place_pillars() -> void:
	for item in _pillars:
		var top: Vector3 = item[0]
		var blocked := false
		for seg in segments:
			var a: Vector3 = seg.a
			var b: Vector3 = seg.b
			if minf(a.y, b.y) > top.y - 3.0:
				continue
			var a2 := Vector2(a.x, a.z)
			var ab := Vector2(b.x, b.z) - a2
			var p2 := Vector2(top.x, top.z)
			var t := clampf((p2 - a2).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			if p2.distance_to(a2 + ab * t) < float(seg.width) / 2.0 + 1.5:
				blocked = true
				break
		if not blocked:
			_add_pillar(top, float(item[1]))


func _add_pillar(top: Vector3, below: float) -> void:
	var height := top.y - below - PILLAR_FLOOR
	if height < 2.0:
		return
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.5
	cyl.height = height
	cyl.radial_segments = 12
	mesh.mesh = cyl
	mesh.position = Vector3(top.x, PILLAR_FLOOR + height / 2, top.z)
	mesh.material_override = _material("pillar")
	add_child(mesh)


func _fwd() -> Vector3:
	return Vector3(sin(_yaw), 0, cos(_yaw))


func _flat_basis(fwd: Vector3) -> Basis:
	var x := Vector3.UP.cross(fwd).normalized()
	return Basis(x, Vector3.UP, fwd)


func _pick(weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var r := rng.randf() * total
	for k in weights:
		r -= float(weights[k])
		if r <= 0.0:
			return k
	return weights.keys()[0]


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


## Collision only, nothing drawn.
func _barrier(xform: Transform3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.transform = xform
	body.set_meta("surface", "dry")
	body.set_meta("piece", "barrier")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)


## Calls on_enter(player) when a climber walks onto it.
func _trigger(centre: Vector3, size: Vector3, on_enter: Callable) -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2   # players
	area.transform = Transform3D(_flat_basis(_fwd()), centre + Vector3(0, 1.0, 0))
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
