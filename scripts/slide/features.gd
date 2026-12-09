class_name Features
extends RefCounted
## Things on the slide itself, so a ramp is more than "hold W": scattered over plain ramps
## and the open `wide` pieces, picked by each zone's ZoneDef.features weights.
##   bump     inflatable hump across part of the slide. Stops a slide; climb on top to rest
##   island   grip-pad patch: no drain, no slip. Stepping stones across wet / slime / ice
##   net      cargo net up the slope: a ladder of handholds. Slow but sure
##   handles  pool-noodle handles to grab
##   shelf    a flat ledge in the side wall with a lip: climb up into it and rest
## Layout uses the builder's seeded rng (every peer builds the same course); looks use models
## from assets/models/slide/ when they exist, simple shapes otherwise.

const MIN_GAP := 2.8
const NET_LENGTH := 6.0
const NET_WIDTH := 2.4
const NET_RUNG := 0.9
const SHELF_SIZE := Vector2(1.7, 2.4)   ## across, along

var b: SlideBuilder
var rng: RandomNumberGenerator
var _placed: Array[Vector3] = []


func _init(builder: SlideBuilder) -> void:
	b = builder
	rng = builder.rng


## Scatter features over a flat ramp segment between `from` and `length - margin` metres.
## `only` limits which kinds may appear.
func scatter(seg: Dictionary, zone: ZoneDef, density := 1.0, only: Array = []) -> void:
	var weights := {}
	for k in zone.features:
		if (only.is_empty() or k in only) and not (zone.tube and k in ["shelf", "net"]):
			weights[k] = zone.features[k]
	if weights.is_empty():
		return
	var a: Vector3 = seg.a
	var e: Vector3 = seg.b
	var length := a.distance_to(e)
	var from := 2.0
	var to := length - 2.5
	if to - from < 3.0:
		return
	var f := (e - a).normalized()
	var r: Vector3 = seg.right
	var n: Vector3 = seg.normal
	var width: float = seg.width
	var list: Array = seg.get("features", [])
	seg["features"] = list
	_placed.clear()
	var count := maxi(1, roundi((to - from) / zone.feature_every * density))
	for i in count:
		var kind := b._pick(weights)
		for attempt in 8:
			var top := to - (NET_LENGTH if kind == "net" else 0.0)
			if top <= from:
				break
			var t := rng.randf_range(from, top)
			var x := rng.randf_range(-1.0, 1.0) * maxf(width / 2 - 1.6, 0.0)
			if kind == "shelf":
				x = (width / 2 - SHELF_SIZE.x / 2 - 0.05) * (1.0 if rng.randf() < 0.5 else -1.0)
			var p := a + f * t + r * x
			var spots: Array[Vector3] = [p]
			if kind == "net":
				spots = [p, p + f * NET_LENGTH / 2, p + f * NET_LENGTH]
			if _clashes(spots):
				continue
			match kind:
				"bump":
					_bump(p, f, r, n, rng.randf_range(1.8, minf(3.4, width * 0.4)))
				"island":
					_island(p, f, r, n, rng.randf_range(1.0, 1.5))
				"net":
					_net(p, f, r, n)
				"handles":
					spots = _handles(p, f, r, n, width)
				"shelf":
					_shelf(p, f, r, x)
			_placed.append_array(spots)
			list.append({"kind": kind, "pos": p})
			break


func _clashes(spots: Array[Vector3]) -> bool:
	for s in spots:
		for q in _placed:
			if s.distance_to(q) < MIN_GAP:
				return true
	return false


# --- The features ------------------------------------------------------------

## Inflatable hump lying across the slide: a half-buried roll, `w` metres wide.
func _bump(p: Vector3, f: Vector3, r: Vector3, n: Vector3, w: float) -> void:
	var body := _body(Transform3D(Basis(r, n, f), p + n * 0.12), "pad", "bump")
	var shape := CylinderShape3D.new()
	shape.radius = 0.6
	shape.height = w
	var col := CollisionShape3D.new()
	col.shape = shape
	col.rotation.z = PI / 2   # cylinder lies along the slide's across axis
	body.add_child(col)
	var model := _model("bump")
	if model:
		model.scale = Vector3(w / 2.0, 1, 1)
		model.position = Vector3.DOWN * 0.6
		body.add_child(model)
	else:
		var cap := CapsuleMesh.new()
		cap.radius = 0.6
		cap.height = w
		_shape_mesh(body, cap, Color(1.0, 0.35, 0.3)).rotation.z = PI / 2


## Grip-pad patch: a thin round mat on the surface.
func _island(p: Vector3, f: Vector3, r: Vector3, n: Vector3, radius: float) -> void:
	var body := _body(Transform3D(Basis(r, n, f), p), "pad", "pad")
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.14
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var model := _model("grip_mat")
	if model:
		model.scale = Vector3(radius / 1.25, 1, radius / 1.25)
		model.position = Vector3.DOWN * 0.07
		body.add_child(model)
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = radius
		cyl.bottom_radius = radius
		cyl.height = 0.14
		_shape_mesh(body, cyl, b.map.colour("pad"))


## Cargo net pegged flat up the slope from p: rungs every NET_RUNG metres to hang from.
func _net(p: Vector3, f: Vector3, r: Vector3, n: Vector3) -> void:
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(r, n, f), p)
	b.add_child(holder)
	var model := _model("cargo_net")
	if model:
		holder.add_child(model)
	var d := 0.5
	while d < NET_LENGTH - 0.2:
		b._grab_line(p + f * d + n * 0.15, -f, r, NET_WIDTH, "ridge")
		if not model:
			var bar := BoxMesh.new()
			bar.size = Vector3(NET_WIDTH, 0.06, 0.06)
			_shape_mesh(holder, bar, Color(0.95, 0.85, 0.55)).position = Vector3(0, 0.1, d)
		d += NET_RUNG


## Two or three short handles, staggered up the slope. Returns where they went.
func _handles(p: Vector3, f: Vector3, r: Vector3, n: Vector3, width: float) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var count := rng.randi_range(2, 3)
	for i in count:
		var side := (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(0.5, minf(1.2, width / 2 - 1.0))
		var q := p + f * (i * 1.6) + r * side
		var holder := Node3D.new()
		holder.transform = Transform3D(Basis(r, n, f), q)
		b.add_child(holder)
		var model := _model("noodle_handle")
		if model:
			holder.add_child(model)
		else:
			var cap := CapsuleMesh.new()
			cap.radius = 0.09
			cap.height = 1.1
			var mi := _shape_mesh(holder, cap, Color(0.2, 0.85, 0.4))
			mi.rotation.z = PI / 2
			mi.position = Vector3(0, 0.3, 0)
		b._grab_line(q + n * 0.3, -f, r, 1.0, "ridge")
		spots.append(q)
	return spots


## A flat ledge built into the side wall. Its back edge meets the ramp; its front edge stands
## proud of the ramp below as a lip to grab and climb into.
func _shelf(p: Vector3, f: Vector3, r: Vector3, _x: float) -> void:
	var h := Vector3(f.x, 0, f.z).normalized()
	var rise := SHELF_SIZE.y * f.y / maxf(Vector2(f.x, f.z).length(), 0.1)
	var top := p.y + rise + 0.05
	var height := rise + 1.0
	var basis := Basis(r, Vector3.UP, h)
	var centre := Vector3(p.x, top - height / 2, p.z) + h * SHELF_SIZE.y / 2
	b._box(Transform3D(basis, centre), Vector3(SHELF_SIZE.x, height, SHELF_SIZE.y), "dry", "ledge")
	var lip := Vector3(p.x, top, p.z)
	b._grab_line(lip, Vector3.DOWN, r, SHELF_SIZE.x - 0.2, "lip", h)
	b.platforms.append({"kind": "shelf", "centre": lip + h * SHELF_SIZE.y / 2, "size": Vector3(SHELF_SIZE.x, 1, SHELF_SIZE.y), "heading": h})
	var model := _model("float_towel")
	if model:
		model.transform = Transform3D(basis, lip + h * SHELF_SIZE.y * 0.55)
		b.add_child(model)


# --- Helpers -----------------------------------------------------------------

func _body(xform: Transform3D, surface: String, piece: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = xform
	body.set_meta("surface", surface)
	body.set_meta("piece", piece)
	b.add_child(body)
	return body


func _shape_mesh(parent: Node3D, mesh: Mesh, colour: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.4
	mi.material_override = m
	parent.add_child(mi)
	return mi


## A model from assets/models/slide/<name>/<name>.glb, or null if it hasn't been built.
func _model(name: String) -> Node3D:
	var path := "res://assets/models/slide/%s/%s.glb" % [name, name]
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D
