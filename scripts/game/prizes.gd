class_name Prizes
extends Node3D
## Presents hidden on the climb, R.V. There Yet? style. Grab one and you unlock what's inside,
## and you're wearing it straight away (the whole team gets told). Everyone can get each
## present once, for themselves.
##
## Where they go comes from the seed but not from the course's own random numbers, so adding
## prizes never changes the course: the top of each route's steep shortcut (the hard way pays),
## blind valleys between rollers, and the summit (always the crown). Which item is in which
## present: the findable items, shuffled, round again if there are more presents than items.
## Who found which is a host decision (Run.request_find → host check → _ev_found).

const REACH := 1.3              ## touch a present from this close (to the middle of you)
const HOST_REACH := 4.0         ## the host's check (your position there is a little behind)
const PER_ZONE := 2

var run: Node
var spots: Array[Vector3] = []
var items: Array[String] = []
var found := {}                 ## prize index -> Array of peers who've got it
var _nodes: Array[Node3D] = []
var _asked := {}                ## prize index -> when we last asked the host (seconds)
var _t := 0.0


func setup(r: Node, slide: SlideBuilder, seed_value: int) -> void:
	run = r
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7349 + 11
	for zi in slide.map.zones.size():
		var cands: Array[Vector3] = []
		for rt in slide.routes:
			if rt.zone == zi:
				cands.append(Vector3(rt.tops[rt.lanes.find("shortcut")]) + Vector3(rt.fwd) * 1.5)
		var valleys: Array[Vector3] = []
		for ro in slide.rollers:
			if ro.zone == zi:
				for v in ro.valleys:
					valleys.append(v)
		while not valleys.is_empty() and cands.size() < PER_ZONE:
			cands.append(valleys.pop_at(rng.randi() % valleys.size()))
		for c in cands.slice(0, PER_ZONE):
			spots.append(c + Vector3.UP * 1.1)
	var pool := Cosmetics.findable()
	pool.erase("crown")
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t := pool[i]
		pool[i] = pool[j]
		pool[j] = t
	for i in spots.size():
		items.append(pool[i % pool.size()])
	spots.append(slide.summit + Vector3(0, 0.3, 2.5))   # the summit present: the crown
	items.append("crown")
	for i in spots.size():
		var n := Node3D.new()
		var m := Cosmetics.model("prize")
		if m == null:
			var mi := MeshInstance3D.new()
			mi.mesh = BoxMesh.new()
			m = mi
		m.scale = Vector3.ONE * (1.5 if items[i] == "crown" else 1.0)
		n.add_child(m)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.85, 0.5)
		light.omni_range = 3.0
		light.light_energy = 1.2
		n.add_child(light)
		add_child(n)
		n.global_position = spots[i]
		_nodes.append(n)
		found[i] = []


func found_by(i: int, peer: int) -> bool:
	return (found.get(i, []) as Array).has(peer)


func _physics_process(delta: float) -> void:
	_t += delta
	var local: Player = run.local if run else null
	for i in _nodes.size():
		var n := _nodes[i]
		n.visible = local == null or not found_by(i, local.owner_peer)
		n.rotation.y = _t * 1.6 + i
		n.position.y = spots[i].y + 0.12 * sin(_t * 2.2 + i)
		if local and n.visible and local.global_position.distance_to(spots[i] - Vector3.UP * 0.2) < REACH + 0.9:
			if _t - float(_asked.get(i, -10.0)) > 0.5:
				_asked[i] = _t
				run.request_find(i, local)


## For the desync check: who found which.
func signature() -> String:
	var parts: Array[String] = []
	for i in found:
		if not (found[i] as Array).is_empty():
			var ps: Array = (found[i] as Array).duplicate()
			ps.sort()
			parts.append("%d:%s" % [i, ",".join(ps.map(func(x): return str(x)))])
	return ";".join(parts)
