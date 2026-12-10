class_name SlideBuilder
extends Node3D
## Turns any MapDef + seed into a greybox slide. The course follows a heading that can
## turn, built from pieces each zone picks by weight (ZoneDef.pieces):
##   straight  a ramp, maybe with foothold ridges
##   turn      a banked curve (zones with `spiral` always turn the same way: helter-skelter)
##   step      a sheer wall with a lip on top: jump and grab, boost, or get hauled up
##   split     two lanes side by side: a steep fast chute, or gentler ridged ramps with a step
##   wide      the slide flares out into an open section full of features: pick your route
##   pinch     it narrows to one steep gap the whole team has to get through
##   balls     Total Wipeout's big red balls: bounce across three of them over a sunken splash
##             pool to a high ledge. Fall in and you climb back out and try again
##   sweeper   a raised arena over a splash moat with a spinning arm (Hazards): jump it
##   punch     a ramp with boxing gloves punching out of both walls on a beat (Hazards)
##   cannon    a long ramp with foam cannons at the top bowling foam balls down it (Hazards)
## Plain ramps get things on them too (bumps, grip islands, nets, handles, shelves: Features).
## Rest ledges between pieces, a camp (checkpoint) at the end of each zone, the summit at
## the top. Ramps are U-shaped troughs; `tube` zones get a roof; turns are smooth swept
## curves. Platforms sit on puffs of cloud.

signal camp_reached(index: int, body: Player)
signal summit_reached(body: Player)

const RAMP_THICKNESS := 0.6
const SIDE_HEIGHT := 1.5
const SIDE_LEAN := 35.0          ## degrees the trough sides lean outwards
const TUBE_HEIGHT := 2.8
const BARRIER_HEIGHT := 3.0      ## invisible upright wall along each side of a ramp
const TURN_SAMPLES := 24         ## smoothness of curves
const LEDGE_LENGTH := 3.0
const CAMP_LENGTH := 10.0
const RIDGE_SPACING := 3.0
const STEP_LANDING := 1.8        ## flat top of a step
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
var routes: Array[Dictionary] = []       ## three-lane forks: {zone, lanes: [kind...], fork, merge}
var rollers: Array[Dictionary] = []      ## {zone, crests: [Vector3], valleys: [Vector3]}
var spawn := Vector3.ZERO
var summit := Vector3.ZERO

var _p := Vector3.ZERO             ## where the course has got to (top surface)
var _yaw := 0.0                    ## heading as a yaw angle (0 = +Z)
var _materials := {}
var _piece_index := 0
var _vis := RandomNumberGenerator.new()  ## looks-only randomness, so dressing never changes the layout
## Flat places for dressing: {kind (pool / ledge / camp / summit / fork / merge), centre, size, heading}
var platforms: Array[Dictionary] = []
var features: Features
var hazards: Hazards
## Wipeout pieces, for tests and screenshots: {kind, zone, centre, fwd, ...}
var wipeouts: Array[Dictionary] = []
var _skin := {}                    ## the current zone's floor skin (Floor)
var _skin_key := ""


func build(p_map: MapDef, seed_value: int) -> void:
	map = p_map
	rng.seed = seed_value
	for c in get_children():
		c.queue_free()
	segments.clear()
	camps.clear()
	platforms.clear()
	steps.clear()
	splits.clear()
	routes.clear()
	rollers.clear()
	_p = Vector3.ZERO
	_yaw = 0.0
	_vis.seed = seed_value * 7919 + 13
	_skin = {}
	features = Features.new(self)
	wipeouts.clear()
	hazards = Hazards.new()
	hazards.name = "Hazards"
	add_child(hazards)

	# Splash pool at the bottom: a big flat landing.
	_flat(_p + Vector3(0, 0, -7), Vector3(16, 1, 14), "pool", "pool")
	_puff(_p + Vector3(0, -1, -7), Vector3(18, 1, 16))
	spawn = _p + Vector3(0, 1.2, -8)

	for zi in map.zones.size():
		var zone: ZoneDef = map.zones[zi]
		_skin = Floor.skin_for(map, zone)
		_skin_key = "%s/%d" % [map.id, zi]
		var turn_dir := 1.0 if rng.randf() < 0.5 else -1.0
		var weights := zone.pieces.duplicate()
		for k in zone.course_kit:
			if not zone.tube or k == "rollers":
				weights[k] = weights.get(k, 0) + zone.course_kit[k]
		for pi in zone.segments:
			_piece_index = pi
			var kind := _pick(weights)
			if pi == 0 and kind in ["step", "split", "balls", "sweeper", "routes", "gauntlet"]:
				kind = "straight"   # start each zone gently
			match kind:
				"rollers":
					_rollers(zi, zone)
				"routes":
					_routes(zi, zone)
				"gauntlet":
					_gauntlet(zi, zone)
				"turn":
					_turn(zi, zone, turn_dir if zone.spiral else 0.0)
				"step":
					_step(zi, zone)
				"split":
					_split(zi, zone)
				"punch":
					_punch(zi, zone)
				"cannon":
					_cannon(zi, zone)
				"balls":
					_balls(zi, zone) if not zone.tube else _straight(zi, zone)
				"sweeper":
					_sweeper(zi, zone) if not zone.tube else _straight(zi, zone)
				"wide", "pinch":
					if zone.tube:
						_straight(zi, zone)
					else:
						_flared(zi, zone, kind)
				_:
					_straight(zi, zone)
			var last := pi == zone.segments - 1
			if not last and (pi + 1) % zone.rest_every == 0:
				_flat(_p + _fwd() * LEDGE_LENGTH / 2, Vector3(zone.width, 1, LEDGE_LENGTH), "dry", "ledge")
				_puff(_p + _fwd() * LEDGE_LENGTH / 2 + Vector3.DOWN * 0.8, Vector3(zone.width, 1, LEDGE_LENGTH + 1))
				_p += _fwd() * LEDGE_LENGTH
		# Camp at the end of each zone. The final zone ends at the summit instead.
		if zi < map.zones.size() - 1:
			var size := Vector3(zone.width + 4, 1, CAMP_LENGTH)
			var centre := _p + _fwd() * CAMP_LENGTH / 2
			_flat(centre, size, "dry", "camp")
			_puff(centre, size)
			var respawn := centre + Vector3(0, 1.2, 0)
			camps.append({"zone": zi, "respawn": respawn, "heading": _fwd()})
			_trigger(centre, size, func(body: Player): camp_reached.emit(zi, body))
			_p += _fwd() * CAMP_LENGTH
	var top_size := Vector3(14, 1, 12)
	var top_centre := _p + _fwd() * 6
	_flat(top_centre, top_size, "dry", "summit")
	_puff(top_centre, top_size)
	_trigger(top_centre, top_size, func(body: Player): summit_reached.emit(body))
	summit = top_centre + Vector3(0, 1.2, 0)
	var dressing := Dressing.new()
	dressing.name = "Dressing"
	add_child(dressing)
	dressing.dress(self, _vis)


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
	var open := not zone.tube and rng.randf() < zone.open_chance
	var seg := _ramp(zi, zone, _p, _fwd(), length, angle, zone.width, surface, ridged, 0.0, 0.0, "straight", open)
	if not ridged:
		features.scatter(seg, zone)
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
	var angle := deg_to_rad(rng.randf_range(zone.slope_deg.x, lerpf(zone.slope_deg.x, zone.slope_deg.y, 0.5)))
	var surface := _pick(zone.surfaces)
	# Sample the curve finely; the bank eases in and out so it meets straight ramps cleanly.
	var steps := TURN_SAMPLES
	var ds := arc / steps
	var bank := -signf(total) * deg_to_rad(zone.bank_deg)
	var frames: Array = []
	var pos := _p
	var yaw0 := _yaw
	for i in steps + 1:
		var u := float(i) / steps
		var yaw := yaw0 + total * u
		var h := Vector3(sin(yaw), 0, cos(yaw))
		var f := (h * cos(angle) + Vector3.UP * sin(angle)).normalized()
		var r := Vector3.UP.cross(h).normalized().rotated(f, bank * sin(PI * u))
		frames.append({"c": pos, "f": f, "r": r, "n": f.cross(r).normalized()})
		if i < steps:
			var hm := Vector3(sin(yaw + total / steps / 2.0), 0, cos(yaw + total / steps / 2.0))
			pos += hm * ds * cos(angle) + Vector3.UP * ds * sin(angle)
	_sweep(frames, zone.width, surface, zone.tube)
	var seg: Dictionary
	for i in steps:
		seg = {
			"zone": zi, "index": _piece_index, "a": frames[i].c, "b": frames[i + 1].c,
			"normal": frames[i].n, "right": frames[i].r, "surface": surface, "slope_deg": rad_to_deg(angle),
			"ridges": false, "grabs": [] as Array[GrabLine], "width": zone.width, "kind": "turn",
		}
		segments.append(seg)
	_p = pos
	_yaw = yaw0 + total
	_end_lip(zi, zone, seg)


## A straight stretch whose width eases out to the zone's wide_width (an open section with
## lots of features to pick a route through) or in to its pinch_width (one steep, slippery gap
## with only a few holds), and back again.
func _flared(zi: int, zone: ZoneDef, kind: String) -> void:
	var wide := kind == "wide"
	var mid_w := zone.wide_width if wide else minf(zone.pinch_width, zone.width)
	var flare := 6.0
	var middle := rng.randf_range(18.0, 26.0) if wide else rng.randf_range(9.0, 13.0)
	var lo := zone.slope_deg.x
	var hi := zone.slope_deg.y
	var angle := deg_to_rad(rng.randf_range(lo, lerpf(lo, hi, 0.5)) if wide else minf(hi + 3.0, 36.0))
	# Slippery, so the features matter: never plain dry or a pad.
	var slick := {}
	for k in zone.surfaces:
		if not (k in ["dry", "pad"]):
			slick[k] = zone.surfaces[k]
	var surface := _pick(slick) if not slick.is_empty() else "wet"
	var fwd := _fwd()
	var x := Vector3.UP.cross(fwd).normalized()
	var f := (fwd * cos(angle) + Vector3.UP * sin(angle)).normalized()
	var n := f.cross(x).normalized()
	var total := flare * 2 + middle
	var marks: Array[float] = []
	for i in 9:
		marks.append(flare * i / 8.0)
	for i in 9:
		marks.append(flare + middle + flare * i / 8.0)
	var frames: Array = []
	for d in marks:
		var u := 1.0
		if d < flare:
			u = d / flare
		elif d > flare + middle:
			u = (total - d) / flare
		frames.append({"c": _p + f * d, "f": f, "r": x, "n": n, "w": lerpf(zone.width, mid_w, smoothstep(0.0, 1.0, u))})
	_sweep(frames, zone.width, surface, false)
	var seg: Dictionary
	for i in frames.size() - 1:
		seg = {
			"zone": zi, "index": _piece_index, "a": frames[i].c, "b": frames[i + 1].c,
			"normal": n, "right": x, "surface": surface, "slope_deg": rad_to_deg(angle),
			"ridges": false, "grabs": [] as Array[GrabLine], "width": minf(frames[i].w, frames[i + 1].w), "kind": kind,
		}
		segments.append(seg)
		if i == 8:   # the long middle stretch
			if wide:
				features.scatter(seg, zone, 2.6)
			elif rng.randf() < 0.6:
				features.scatter(seg, zone, 0.5, ["net", "handles", "island"])
	_p = _p + f * total
	_end_lip(zi, zone, seg)


## One smooth trough (or tube) swept along `frames` ({c, f, r, n, optional w}: centre of the
## floor, forwards, right, up, width there). Drawn as one smooth mesh. Collision is solid overlapping blocks, one
## per sample, for the floor, the invisible upright barriers and a tube's roof: a thin
## triangle-mesh floor let fast slides (ice, 18 m/s) tunnel through.
func _sweep(frames: Array, width: float, surface: String, tube: bool) -> void:
	var hw := width / 2
	var lean := 0.0 if tube else deg_to_rad(SIDE_LEAN)
	var side_h := TUBE_HEIGHT if tube else SIDE_HEIGHT
	var floor_st := SurfaceTool.new()
	floor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side_st := SurfaceTool.new()
	side_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof_st := SurfaceTool.new()
	roof_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.set_meta("surface", surface)
	body.set_meta("piece", surface)
	var walls := StaticBody3D.new()
	walls.set_meta("surface", "dry")
	walls.set_meta("piece", "barrier")
	var t := RAMP_THICKNESS
	var along := 0.0
	for i in frames.size() - 1:
		var A: Dictionary = frames[i]
		var B: Dictionary = frames[i + 1]
		var ha: float = A.get("w", width) / 2.0
		var hb: float = B.get("w", width) / 2.0
		hw = maxf(ha, hb)
		var an: Vector3 = A.n
		var bn: Vector3 = B.n
		var ar: Vector3 = A.r
		var br: Vector3 = B.r
		var ac: Vector3 = A.c
		var bc: Vector3 = B.c
		# Collision blocks for this step, lined up with the average frame and lengthened so
		# the outside of the curve overlaps the next block.
		var f := (bc - ac).normalized()
		var r := (ar + br).normalized()
		var n := f.cross(r).normalized()
		r = n.cross(f).normalized()
		var bas := Basis(r, n, f)
		var turn := ar.angle_to(br)
		var length := ac.distance_to(bc) + hw * turn + 0.2
		var mid := (ac + bc) / 2
		body.add_child(_block(Transform3D(bas, mid - n * t / 2), Vector3(hw * 2 + 0.1, t, length)))
		for side: float in [-1.0, 1.0]:
			# Barriers follow the edge itself, so they stay sealed where the width changes.
			var ea := ac + ar * side * (ha + 0.4)
			var eb := bc + br * side * (hb + 0.4)
			var ez := (eb - ea).normalized()
			var ex := n.cross(ez).normalized()
			walls.add_child(_block(Transform3D(Basis(ex, n, ez), (ea + eb) / 2 + n * (BARRIER_HEIGHT / 2 - 0.3)),
				Vector3(0.4, BARRIER_HEIGHT, ea.distance_to(eb) + hw * turn + 0.4)))
		if tube:
			walls.add_child(_block(Transform3D(bas, mid + n * (side_h + 0.15)), Vector3(hw * 2 + 0.6, 0.3, length)))
		# Floor (top), with UVs in metres (u across, v along) for the water flow, and its underside.
		var va := along
		along += ac.distance_to(bc)
		for v in [[ac - ar * ha, an, Vector2(-ha, va)], [ac + ar * ha, an, Vector2(ha, va)], [bc + br * hb, bn, Vector2(hb, along)],
				[ac - ar * ha, an, Vector2(-ha, va)], [bc + br * hb, bn, Vector2(hb, along)], [bc - br * hb, bn, Vector2(-hb, along)]]:
			floor_st.set_normal(v[1])
			floor_st.set_uv(v[2])
			floor_st.add_vertex(v[0])
		_strip(side_st, ac - ar * ha - an * t, ac + ar * ha - an * t, bc - br * hb - bn * t, bc + br * hb - bn * t, -an, -bn)
		for side: float in [-1.0, 1.0]:
			var ea := ac + ar * ha * side
			var eb := bc + br * hb * side
			var ta := ea + ar * side * side_h * sin(lean) + an * side_h * cos(lean)
			var tb := eb + br * side * side_h * sin(lean) + bn * side_h * cos(lean)
			_strip(side_st, ea, ta, eb, tb, -ar * side, -br * side)          # the side, inner face
			# Outer face, a panel's thickness out, lit from outside; and the rim along the top.
			var oa := ar * side * 0.2
			var ob := br * side * 0.2
			_strip(side_st, ea + oa - an * t, ta + oa, eb + ob - bn * t, tb + ob, ar * side, br * side)
			_strip(side_st, ta, ta + oa, tb, tb + ob, an, bn)
			_strip(side_st, ea - an * t, ea, eb - bn * t, eb, ar * side, br * side)   # floor edge
		if tube:
			var ra := ac + an * side_h
			var rb := bc + bn * side_h
			_strip(roof_st, ra - ar * ha, ra + ar * ha, rb - br * hb, rb + br * hb, -an, -bn)
	var mesh := ArrayMesh.new()
	floor_st.commit(mesh)
	mesh.surface_set_material(0, Floor.material(surface, _skin, _skin_key, true) if Floor.is_floor(surface) \
		else (Water.material(surface, true) if Water.is_water(surface) else _material(surface)))
	side_st.commit(mesh)
	mesh.surface_set_material(1, _material("wall"))
	if tube:
		roof_st.commit(mesh)
		mesh.surface_set_material(2, _material("tube"))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	add_child(body)
	add_child(walls)


## Two triangles joining edge (a0, a1) at one frame to edge (b0, b1) at the next.
func _strip(st: SurfaceTool, a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, na: Vector3, nb: Vector3,
		faces: PackedVector3Array = PackedVector3Array()) -> void:
	for v in [[a0, na], [a1, na], [b1, nb], [a0, na], [b1, nb], [b0, nb]]:
		st.set_normal(v[1])
		st.add_vertex(v[0])
	faces.append_array([a0, a1, b1, a0, b1, b0])


func _block(xform: Transform3D, size: Vector3) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var col := CollisionShape3D.new()
	col.shape = box
	col.transform = xform
	return col


# --- Rollers, routes and gauntlets (the shared course kit, every map) ------------

## Rollers: steep blind rises over crests. From the foot of a rise you see only the rise and
## sky; what's in the valley behind (a bump, an island, handles, nothing) shows at the brow.
## Sliding back down, you go fast down the rises and get flung over the crests.
func _rollers(zi: int, zone: ZoneDef) -> void:
	var humps := rng.randi_range(zone.roller_humps.x, zone.roller_humps.y)
	var up := clampf(zone.slope_deg.y + 4.0, 24.0, 34.0)
	var sections: Array = []
	for h in humps:
		sections.append({"len": rng.randf_range(7.0, 10.0), "deg": up, "tag": "up"})
		sections.append({"len": 1.5, "deg": 0.0, "tag": "crest"})
		sections.append({"len": rng.randf_range(4.0, 5.5), "deg": -rng.randf_range(10.0, 13.0), "tag": "dip"})
		sections.append({"len": 2.5, "deg": 0.0, "tag": "valley"})
	sections.append({"len": rng.randf_range(7.0, 9.0), "deg": up, "tag": "up"})
	var out := _profile(zi, zone, _p, _fwd(), sections, zone.width, _roller_surface(zone), "roller")
	for v: Dictionary in out.valleys:
		_surprise(zone, v)
	_p = out.end
	_end_lip(zi, zone, out.segs.back())


## A three-way fork: lanes side by side from a wide fork ledge to a wide merge ledge, each a
## different way up. Slow and safe (ridges, a rest in the middle), rollers, or a steep
## shortcut with a tall step that needs a boost or a haul. Pick your way, or split up.
func _routes(zi: int, zone: ZoneDef) -> void:
	var fwd := _fwd()
	var right := _flat_basis(fwd).x
	var lane_w := maxf(zone.width * 0.5, 4.0)
	var gap := 1.0
	var span := lane_w * 3 + gap * 2
	var ledge := Vector3(span + 1.0, 1, 3.0)
	_flat(_p + fwd * 1.5, ledge, "dry", "ledge", "fork")
	_edge_walls(_p, fwd, ledge.x, zone.width)                                     # back: only the way down is open
	_edge_walls(_p + fwd * 3.0, fwd, ledge.x, -1.0, lane_w, gap)                   # front: only the lanes
	var start := _p + fwd * 3.0
	var dist := rng.randf_range(24.0, 30.0)
	var avg := deg_to_rad(clampf(lerpf(zone.slope_deg.x, zone.slope_deg.y, 0.5), 14.0, 24.0))
	var rise := dist * tan(avg)
	var kinds := ["ridges", "rollers", "shortcut"]
	_shuffle(kinds)
	for i in 3:
		var a := start + right * (i - 1) * (lane_w + gap)
		var first_seg := segments.size()
		match kinds[i]:
			"ridges":
				# Two ridged ramps with a grip pad to rest on between: slow, sure, grip-hungry.
				var run := (dist - 2.0) / 2.0
				var ang := atan2(rise, dist - 2.0)
				var r1 := _ramp(zi, zone, a, fwd, run / cos(ang), ang, lane_w, "wet", true, 0.0, 0.0, "lane")
				_box(Transform3D(_flat_basis(fwd), r1.b + fwd * 1.0 - Vector3.UP * 0.5), Vector3(lane_w, 1.0, 2.0), "pad", "pad")
				var r2 := _ramp(zi, zone, r1.b + fwd * 2.0, fwd, run / cos(ang), ang, lane_w, "wet", true, 0.0, 0.0, "lane")
				_end_lip(zi, zone, r2, true)
			"rollers":
				var sections: Array = [
					{"len": 0.0, "deg": 0.0, "tag": "up"},
					{"len": 1.0, "deg": 0.0, "tag": "crest"},
					{"len": 4.5, "deg": -14.0, "tag": "dip"},
					{"len": 2.0, "deg": 0.0, "tag": "valley"},
					{"len": 0.0, "deg": 0.0, "tag": "up"},
				]
				var ups := (dist - 7.5) / 2.0
				var need := rad_to_deg(atan2(rise + 4.5 * tan(deg_to_rad(14.0)), ups * 2.0))
				sections[0].len = ups
				sections[0].deg = need
				sections[4].len = ups
				sections[4].deg = need
				var out := _profile(zi, zone, a, fwd, sections, lane_w, _roller_surface(zone), "lane", rise)
				for v: Dictionary in out.valleys:
					_surprise(zone, v)
				_end_lip(zi, zone, out.segs.back(), true)
			"shortcut":
				# Steep and plain, then a tall step: quickest, if someone boosts or hauls you.
				var h := zone.step_height.y
				var ang := atan2(rise - h, dist - STEP_LANDING)
				var run := dist - STEP_LANDING
				var c := _ramp(zi, zone, a, fwd, run / cos(ang), ang, lane_w, "wet", false, 0.0, 0.0, "lane")
				_build_step(zi, zone, c.b, fwd, lane_w, h)
		for k in range(first_seg, segments.size()):
			segments[k]["route_lane"] = [routes.size(), i]   # lanes run side by side, not one after another
	var top := start + fwd * dist + Vector3.UP * rise
	_flat(top + fwd * 1.5, ledge, "dry", "ledge", "merge")
	_edge_walls(top, fwd, ledge.x, -1.0, lane_w, gap)                              # back: only the lanes
	_edge_walls(top + fwd * 3.0, fwd, ledge.x, zone.width)                         # front: only the way on
	var tops: Array[Vector3] = []
	for i in 3:
		tops.append(top + right * (i - 1) * (lane_w + gap))
	routes.append({"zone": zi, "lanes": kinds, "fork": _p, "merge": top, "fwd": fwd, "tops": tops})
	_p = top + fwd * 3.0


## Low walls along the edge of a wide ledge (at `at`, across `fwd`), leaving open either the
## middle `open_w` metres (where a narrower ramp joins) or, with lane_w, the three lanes (walling
## the gaps between them). A fast slide hits a wall instead of flying off into the sky.
func _edge_walls(at: Vector3, fwd: Vector3, span: float, open_w: float, lane_w := 0.0, gap := 0.0) -> void:
	var basis := _flat_basis(fwd)
	var pieces: Array = []   # [centre offset across, width]
	if lane_w > 0.0:
		for side: float in [-1.0, 1.0]:
			pieces.append([side * (lane_w / 2.0 + gap / 2.0), gap + 0.2])                     # between lanes
			var outer := lane_w * 1.5 + gap
			pieces.append([side * (outer + span / 2.0) / 2.0, span / 2.0 - outer])             # past the outer lanes
	else:
		for side: float in [-1.0, 1.0]:
			var w := span / 2.0 - open_w / 2.0
			pieces.append([side * (open_w / 2.0 + w / 2.0), w])
	for pc in pieces:
		if float(pc[1]) <= 0.05:
			continue
		var c: Vector3 = at + basis.x * float(pc[0])
		_box(Transform3D(basis, c + Vector3.UP * 0.4), Vector3(float(pc[1]), 0.8, 0.3), "dry", "wall")
		_barrier(Transform3D(basis, c + Vector3.UP * (BARRIER_HEIGHT / 2 - 0.3)), Vector3(float(pc[1]), BARRIER_HEIGHT, 0.4))


## A chained run, Total Wipeout style: blind rollers straight into the zone's hazards, back to
## back, no ledge between. You find out what's next at the crest.
func _gauntlet(zi: int, zone: ZoneDef) -> void:
	var pool: Array = []
	for k in ["punch", "cannon", "sweeper", "balls", "pinch"]:
		if zone.pieces.has(k) and not zone.tube:
			pool.append(k)
	if pool.is_empty():
		pool = ["pinch"]
	var links := 2 if rng.randf() < 0.5 else 3
	for i in links:
		_rollers(zi, zone)
		if i == links - 1 and links == 3:
			break
		match pool[rng.randi() % pool.size()]:
			"punch": _punch(zi, zone)
			"cannon": _cannon(zi, zone)
			"sweeper": _sweeper(zi, zone)
			"balls": _balls(zi, zone)
			_: _flared(zi, zone, "pinch")


## What's waiting in a valley: a bump or a grip island off to one side (steer into it to stop a
## slide, or fly on down the middle), handles to grab, or nothing.
func _surprise(zone: ZoneDef, v: Dictionary) -> void:
	var pick := _pick({"bump": 3, "island": 2, "handles": 2, "none": 2})   # rng: same course everywhere
	var w := float(v.w)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var p: Vector3 = v.c
	match pick:
		"bump":
			var bw := minf(3.0, w * 0.35)
			features._bump(p + v.r * side * (w / 2 - bw / 2 - 0.3), v.f, v.r, v.n, bw)
		"island":
			features._island(p + v.r * side * (w / 2 - 1.6), v.f, v.r, v.n, 1.2)
		"handles":
			features._handles(p, v.f, v.r, v.n, w)


func _roller_surface(zone: ZoneDef) -> String:
	var s := _pick(zone.surfaces)
	return "wet" if s in ["dry", "pad", "slime"] else s


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


## A trough following a height profile: `sections` [{len (horizontal m), deg, tag}] joined with
## smooth bends. Rises over 18° get ridges. If `rise` is given the profile is evened out to
## end exactly that much higher. Returns {end, segs, valleys: [frame], crests: [Vector3]}.
func _profile(zi: int, zone: ZoneDef, start: Vector3, fwd: Vector3, sections: Array, width: float,
		surface: String, kind: String, rise := INF) -> Dictionary:
	var ds := 0.6
	var total := 0.0
	for sec in sections:
		total += float(sec.len)
	var n := maxi(4, ceili(total / ds))
	ds = total / n
	var raw: Array[float] = []
	var tags: Array[String] = []
	for i in n:
		var d := (i + 0.5) * ds
		var acc := 0.0
		var hit: Dictionary = sections.back()
		for sec in sections:
			acc += float(sec.len)
			if d < acc:
				hit = sec
				break
		raw.append(deg_to_rad(float(hit.deg)))
		tags.append(String(hit.tag))
	# Smooth the bends (about 1.8 m either side), then walk up the heights.
	var ys: Array[float] = [0.0]
	for i in n:
		var sum := 0.0
		var cnt := 0
		for k in range(i - 3, i + 4):
			if k >= 0 and k < n:
				sum += raw[k]
				cnt += 1
		ys.append(ys[i] + ds * tan(sum / cnt))
	if rise != INF:
		var fix := rise - ys[n]
		for i in n + 1:
			ys[i] += fix * float(i) / n
	var r := Vector3.UP.cross(fwd).normalized()
	var cs: Array[Vector3] = []
	for i in n + 1:
		cs.append(start + fwd * ds * i + Vector3.UP * ys[i])
	var frames: Array = []
	for i in n + 1:
		var f := (cs[mini(i + 1, n)] - cs[maxi(i - 1, 0)]).normalized()
		frames.append({"c": cs[i], "f": f, "r": r, "n": f.cross(r).normalized(), "w": width})
	_sweep(frames, width, surface, zone.tube)
	var segs: Array = []
	var valleys: Array = []
	var crests: Array = []
	var feet: Array = []
	var since_ridge := RIDGE_SPACING * 0.5
	for i in n:
		var f := (cs[i + 1] - cs[i]).normalized()
		var deg := rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))
		var seg := {
			"zone": zi, "index": _piece_index, "a": cs[i], "b": cs[i + 1], "normal": frames[i].n, "right": r,
			"surface": surface, "slope_deg": absf(deg), "ridges": false, "grabs": [] as Array[GrabLine],
			"width": width, "kind": kind,
		}
		segments.append(seg)
		segs.append(seg)
		# Ridges up the steep rises: handholds, no collision.
		if deg > 18.0 and tags[i] == "up":
			since_ridge += ds
			if since_ridge >= RIDGE_SPACING:
				since_ridge = 0.0
				var bas := Basis(r, frames[i].n, f)
				var pos: Vector3 = cs[i] + frames[i].n * 0.1
				_box(Transform3D(bas, pos), Vector3(width - 0.2, 0.2, 0.3), "dry", "ridge", false)
				seg.grabs.append(_grab_line(pos + frames[i].n * 0.1, -f, r, width - 0.2, "ridge"))
				seg.ridges = true
		else:
			since_ridge = RIDGE_SPACING * 0.5
		# The foot of each rise, the middle of each valley, and the top of each crest.
		if tags[i] == "up" and (i == 0 or tags[i - 1] != "up"):
			feet.append(cs[i])
		if tags[i] == "valley" and (i + 1 >= n or tags[i + 1] != "valley"):
			var back := 0
			while i - back - 1 >= 0 and tags[i - back - 1] == "valley":
				back += 1
			valleys.append(frames[i - back / 2])
		if tags[i] == "crest" and (i + 1 >= n or tags[i + 1] != "crest"):
			crests.append(cs[i])
	if kind == "roller":
		rollers.append({"zone": zi, "crests": crests, "feet": feet, "valleys": valleys.map(func(v): return v.c),
			"start": start, "end": cs[n], "fwd": fwd})
	return {"end": cs[n], "segs": segs, "valleys": valleys, "crests": crests}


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
	if zone.surfaces.has("wet"):
		# Water spilling over the step: a sheet down the face and spray at the foot.
		add_child(Water.waterfall(at + Vector3.UP * h, -fwd, basis.x, width - 0.6, h))
		add_child(Water.spray(at - fwd * 0.4 + Vector3.UP * 0.1, -fwd, width - 1.0))
	steps.append({"zone": zi, "lip": lip, "height": h})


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
	var r1 := _ramp(zi, zone, a2, fwd, Vector2(ramp_run, ramp_rise).length(), easy_angle, lane_w, "wet", true, 0.0, 0.0, "lane")
	_build_step(zi, zone, r1.b, fwd, lane_w, step_h)
	var r2_start: Vector3 = r1.b + Vector3.UP * step_h + fwd * STEP_LANDING
	var r2 := _ramp(zi, zone, r2_start, fwd, Vector2(ramp_run, ramp_rise).length(), easy_angle, lane_w, "wet", true, 0.0, 0.0, "lane")
	# Merge ledge, with lips on both lanes.
	var top: Vector3 = start + fwd * dist + Vector3.UP * rise
	_flat(top + fwd * 1.5, Vector3(span + 1.0, 1, 3.0), "dry", "ledge")
	_end_lip(zi, zone, chute, true)
	_end_lip(zi, zone, r2, true)
	splits.append({"zone": zi, "chute": chute, "steps": [r1, r2], "fork": _p, "merge": top, "fwd": fwd})
	_p = top + fwd * 3.0


## Big red balls: a short landing, then a sunken splash pool with three giant bouncy balls
## standing in it, then a high ledge. The near wall has a lip (climb back out after a dunking);
## the far wall is too tall to reach from the water without a boost.
func _balls(zi: int, zone: ZoneDef) -> void:
	var fwd := _fwd()
	var basis := _flat_basis(fwd)
	var w := zone.width
	var top := _p.y
	var start := _p
	var pool_len := 11.0
	var depth := 2.6
	var rise := 1.2
	var radius := 1.3
	# Near landing, solid down to the pool floor, with a lip on its pool side.
	var near_c := start + fwd * 1.5
	_box(Transform3D(basis, near_c + Vector3.DOWN * depth / 2), Vector3(w, depth, 3.0), "dry", "ledge")
	platforms.append({"kind": "ledge", "centre": near_c, "size": Vector3(w, 1, 3.0), "heading": fwd})
	_grab_line(start + fwd * 3.0, Vector3.DOWN, basis.x, w - 0.3, "lip", -fwd)
	# The pool.
	var pool_c := start + fwd * (3.0 + pool_len / 2) + Vector3.DOWN * depth
	_flat(pool_c, Vector3(w, 1, pool_len), "pool", "pool", "splash")   # not dressed like the start pool
	for side: float in [-1.0, 1.0]:
		# Visible side walls, and tall invisible ones: bouncing high mustn't fling you off.
		_box(Transform3D(basis, pool_c + basis.x * side * (w / 2 + 0.15) + Vector3.UP * (depth + 0.6) / 2),
			Vector3(0.3, depth + 0.6, pool_len), "dry", "wall")
		_barrier(Transform3D(basis, pool_c + basis.x * side * (w / 2 + 0.3) + Vector3.UP * 4.0), Vector3(0.4, 8.0, pool_len + 6.0))
	# Three balls, tops a little above the landing, 3.3 m apart.
	var balls: Array[Vector3] = []
	for i in 3:
		var c := start + fwd * (3.0 + 2.2 + 3.3 * i) + basis.x * rng.randf_range(-0.6, 0.6) \
			+ Vector3.UP * (0.25 - radius)
		balls.append(c)
		var ball := StaticBody3D.new()
		ball.position = c
		ball.set_meta("surface", "slime")      # nothing to hold: bounce or slide off
		ball.set_meta("piece", "ball")
		ball.set_meta("bounce", Player.BOUNCE_VELOCITY)
		var col := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = radius
		col.shape = sphere
		ball.add_child(col)
		var model := features._model("big_ball")
		if model:
			model.position = Vector3.DOWN * radius
			model.scale = Vector3.ONE * radius
			ball.add_child(model)
		else:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = radius
			sm.height = radius * 2
			mi.mesh = sm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.9, 0.08, 0.06)
			m.roughness = 0.2
			mi.material_override = m
			ball.add_child(mi)
		add_child(ball)
		# A post holding it up out of the water.
		var post_h := c.y - radius - (top - depth) + 0.3
		var pm := features._model("ball_post")
		if pm:
			pm.position = Vector3(c.x, top - depth, c.z)
			pm.scale = Vector3(1, post_h, 1)
			add_child(pm)
	# Far ledge: higher, solid down to the pool floor, with its lip for the last jump.
	var far := start + fwd * (3.0 + pool_len)
	var far_top := top + rise
	var far_c := Vector3(far.x, far_top, far.z) + fwd * 1.5
	_box(Transform3D(basis, far_c + Vector3.DOWN * (depth + rise) / 2), Vector3(w, depth + rise, 3.0), "dry", "ledge")
	platforms.append({"kind": "ledge", "centre": far_c, "size": Vector3(w, 1, 3.0), "heading": fwd})
	_grab_line(Vector3(far.x, far_top, far.z), Vector3.DOWN, basis.x, w - 0.3, "lip", fwd)
	var end := Vector3(far.x, far_top, far.z) + fwd * 3.0
	segments.append({
		"zone": zi, "index": _piece_index, "a": start, "b": end, "normal": Vector3.UP, "right": basis.x,
		"surface": "pool", "slope_deg": 0.0, "ridges": false, "grabs": [] as Array[GrabLine], "width": w, "kind": "balls",
	})
	wipeouts.append({"kind": "balls", "zone": zi, "start": start, "fwd": fwd, "balls": balls, "pool_y": top - depth,
		"far_lip": Vector3(far.x, far_top, far.z)})
	_p = end


## Sweeper: a raised arena (flush with the route at both ends) over a splash moat, with a padded
## arm spinning round a post in the middle. Knocked off the side = in the water; climb back up.
func _sweeper(zi: int, zone: ZoneDef) -> void:
	var fwd := _fwd()
	var basis := _flat_basis(fwd)
	var length := 13.0
	var arena_w := maxf(zone.width, 9.0)
	var moat_w := arena_w + 6.0
	var drop := 1.4
	var start := _p
	var centre := start + fwd * length / 2
	_flat(centre + Vector3.DOWN * drop, Vector3(moat_w, 1, length), "pool", "pool", "splash")
	_puff(centre + Vector3.DOWN * (drop + 0.5), Vector3(moat_w, 1, length))
	_box(Transform3D(basis, centre + Vector3.DOWN * drop / 2), Vector3(arena_w, drop, length), "dry", "ledge")
	platforms.append({"kind": "sweeper", "centre": centre, "size": Vector3(arena_w, 1, length), "heading": fwd})
	for side: float in [-1.0, 1.0]:
		_grab_line(centre + basis.x * side * arena_w / 2 + fwd * 0.0, Vector3.DOWN, fwd, length - 0.6, "lip", -basis.x * side)
	# The post.
	var post := StaticBody3D.new()
	post.position = centre
	post.set_meta("surface", "dry")
	post.set_meta("piece", "post")
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.45
	cyl.height = 2.4
	col.shape = cyl
	col.position = Vector3.UP * 1.2
	post.add_child(col)
	var hub := features._model("sweeper_hub")
	if hub:
		post.add_child(hub)
	add_child(post)
	var zone_speed := 0.3 + 0.08 * zi
	var speed := zone_speed * (1.0 if rng.randf() < 0.5 else -1.0)
	var reach := arena_w / 2 + 1.0
	hazards.add_sweeper(centre, reach, speed, rng.randf() * TAU)
	segments.append({
		"zone": zi, "index": _piece_index, "a": start, "b": start + fwd * length, "normal": Vector3.UP, "right": basis.x,
		"surface": "dry", "slope_deg": 0.0, "ridges": false, "grabs": [] as Array[GrabLine], "width": moat_w, "kind": "sweeper",
	})
	wipeouts.append({"kind": "sweeper", "zone": zi, "centre": centre, "fwd": fwd, "arena_w": arena_w, "hazard": hazards.list.size() - 1})
	_p = start + fwd * length


## Punch wall: a wet ramp with boxing gloves in both side walls, punching across on a beat,
## left and right in turn. Dash past between punches.
func _punch(zi: int, zone: ZoneDef) -> void:
	var length := rng.randf_range(14.0, 18.0)
	var angle := deg_to_rad(rng.randf_range(zone.slope_deg.x, lerpf(zone.slope_deg.x, zone.slope_deg.y, 0.5)))
	var seg := _ramp(zi, zone, _p, _fwd(), length, angle, zone.width, "wet", false, 0.0, 0.0, "punch", not zone.tube)
	var a: Vector3 = seg.a
	var e: Vector3 = seg.b
	var f := (e - a).normalized()
	var r: Vector3 = seg.right
	var n: Vector3 = seg.normal
	var period := rng.randf_range(2.2, 2.8)
	var count := int(length / 3.4)
	var base := rng.randf() * period
	for k in count:
		var side := 1.0 if k % 2 == 0 else -1.0
		var mount := a + f * (2.0 + k * 3.4) + r * side * (zone.width / 2) + n * 0.85
		hazards.add_punch(mount, -r * side, -f, zone.width * 0.45, period, base + k * period * 0.5)
	_p = seg.b
	_end_lip(zi, zone, seg)


## Foam cannons: a long ramp with a cannon either side at the top, each bowling foam balls down
## its own lane on its own beat. Dodge across between lanes.
func _cannon(zi: int, zone: ZoneDef) -> void:
	var length := rng.randf_range(18.0, 24.0)
	var angle := deg_to_rad(rng.randf_range(zone.slope_deg.x, zone.slope_deg.y))
	var seg := _ramp(zi, zone, _p, _fwd(), length, angle, zone.width, "wet", false,
		0.0, 0.0, "cannon", not zone.tube)
	var a: Vector3 = seg.a
	var e: Vector3 = seg.b
	var f := (e - a).normalized()
	var r: Vector3 = seg.right
	var n: Vector3 = seg.normal
	var period := rng.randf_range(3.0, 3.8)
	var base := rng.randf() * period
	for side: float in [-1.0, 1.0]:
		# At the top corners, aimed down and across: the two lanes cross mid-ramp.
		var muzzle := e - f * 1.6 + r * side * (zone.width / 2 - 0.9) + n * 0.9
		var run := length - 2.5
		var across := (zone.width - 2.4) / run
		var dir := (-f - r * side * across).normalized()
		hazards.add_cannon(muzzle, dir, run, 10.0, period, base + (0.5 if side > 0 else 0.0) * period)
	_p = seg.b
	_end_lip(zi, zone, seg)


# --- Building blocks --------------------------------------------------------

## A ramp starting at `a`, heading `fwd` (horizontal), rising at `angle`. U-shaped trough
## (or a tube in tube zones), optional foothold ridges. `bank` rolls it towards the inside
## of a turn; `extend` lengthens the box forwards so curve pieces overlap.
func _ramp(zi: int, zone: ZoneDef, a: Vector3, fwd: Vector3, length: float, angle: float, width: float,
		surface: String, ridged: bool, bank := 0.0, extend := 0.0, kind := "straight", open := false) -> Dictionary:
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
	elif open:
		# No sides at all: a slip or a punch can send you off into the sky. Hazard stripes
		# along the edges say so.
		for side: float in [-1.0, 1.0]:
			_box(Transform3D(basis, mid + basis.x * side * (width / 2 - 0.08) + basis.y * 0.02), Vector3(0.16, 0.05, full),
				"dry", "edge", false)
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
	var seg := {
		"zone": zi, "index": _piece_index, "a": a, "b": b, "normal": basis.y, "right": basis.x,
		"surface": surface, "slope_deg": rad_to_deg(angle), "ridges": ridged, "grabs": grabs, "width": width,
		"kind": kind, "open": open,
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


## A flat platform with its top at centre.y, lined up with the current heading, with
## invisible barriers along both sides (a slide coming off a turn mustn't skate off the edge).
func _flat(centre: Vector3, size: Vector3, surface: String, colour_key: String, kind := "") -> void:
	var basis := _flat_basis(_fwd())
	platforms.append({"kind": kind if kind != "" else colour_key, "centre": centre, "size": size, "heading": _fwd()})
	_box(Transform3D(basis, centre - Vector3(0, size.y / 2, 0)), size, surface, colour_key)
	for side: float in [-1.0, 1.0]:
		_barrier(Transform3D(basis, centre + basis.x * side * (size.x / 2 + 0.2) + Vector3.UP * (BARRIER_HEIGHT / 2 - 0.3)),
			Vector3(0.4, BARRIER_HEIGHT, size.z))


## A cluster of cloud puffs under a platform, so it looks like it rests on a cloud (looks only).
func _puff(centre: Vector3, size: Vector3) -> void:
	var basis := _flat_basis(_fwd())
	var count := 4 + int(size.x * size.z / 30.0)
	for i in mini(count, 12):
		var mesh := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var radius := _vis.randf_range(1.6, 3.2) * clampf(size.x / 10.0, 0.7, 1.4)
		sphere.radius = radius
		sphere.height = radius * 1.5
		sphere.radial_segments = 16
		sphere.rings = 8
		mesh.mesh = sphere
		var off := Vector3(_vis.randf_range(-0.5, 0.5) * size.x, -radius * 0.55 - _vis.randf_range(0.4, 1.4),
			_vis.randf_range(-0.5, 0.5) * size.z)
		mesh.position = centre + basis * off
		mesh.material_override = _material("cloud")
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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


func _material(key: String) -> Material:
	if Floor.is_floor(key) and not _skin.is_empty():
		return Floor.material(key, _skin, _skin_key, false)
	if Water.is_water(key):
		return Water.material(key, false)
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = map.colour(key)
		m.roughness = 0.15 if key in ["wet", "ice", "slime", "pool"] else 0.7
		m.cull_mode = BaseMaterial3D.CULL_DISABLED   # swept curves are drawn from both sides
		if key in ["wall", "tube"]:
			# Glossy white plastic: a little self-glow so curved sides never go murky in shade.
			m.emission_enabled = true
			m.emission = m.albedo_color * 0.35
		if key == "cloud":
			m.roughness = 1.0
			m.albedo_color = Color(1, 1, 1)
			m.rim_enabled = true
			m.rim = 0.6
		_materials[key] = m
	return _materials[key]
