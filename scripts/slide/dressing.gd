class_name Dressing
extends Node3D
## Props that make the slide look like a place: water park in the sky (or frozen mountain).
## Looks only: no collision, and its own random stream, so it never changes the layout.
## Models come from tools/blender/build_park.py (Ferrymen's kit) when they've been built; any
## that are missing fall back to simple primitives, so the game always runs.

const BRIGHTS := [Color(1.0, 0.3, 0.3), Color(1.0, 0.6, 0.15), Color(1.0, 0.85, 0.2), Color(1.0, 0.45, 0.75),
	Color(0.45, 0.85, 0.3), Color(0.6, 0.45, 1.0), Color(0.2, 0.8, 0.85)]
const BAND_SHADER := """
shader_type spatial;
uniform vec4 a : source_color;
uniform vec4 b : source_color;
uniform float bands = 6.0;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float ang = atan(p.z, p.x) / 6.2831853 + 0.5;
	ALBEDO = mod(floor(ang * bands), 2.0) < 1.0 ? a.rgb : b.rgb;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
}
"""
const FLAG_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 colour : source_color;
void vertex() {
	float k = clamp(UV.x, 0.0, 1.0);
	VERTEX.z += sin(TIME * 5.0 + UV.x * 6.0) * 0.12 * k;
}
void fragment() { ALBEDO = colour.rgb; ROUGHNESS = 0.8; }
"""

var rng: RandomNumberGenerator
var slide: SlideBuilder
var style := "water_park"
var sky_things: Array[Node3D] = []   ## the giant floating props (for screenshots)
var _mats := {}
var _band_shader: Shader
var _flag_shader: Shader


func dress(p_slide: SlideBuilder, p_rng: RandomNumberGenerator) -> void:
	slide = p_slide
	rng = p_rng
	style = slide.map.style
	_band_shader = Shader.new()
	_band_shader.code = BAND_SHADER
	_flag_shader = Shader.new()
	_flag_shader.code = FLAG_SHADER
	var camp_no := 0
	for pl in slide.platforms:
		match pl.kind:
			"pool":
				_dress_pool(pl)
			"camp":
				_dress_camp(pl, camp_no)
				camp_no += 1
			"summit":
				_dress_summit(pl)
			"ledge":
				if rng.randf() < 0.35:
					_small_thing(_at(pl, rng.randf_range(-0.6, 0.6), rng.randf_range(-0.3, 0.3)))
	_dress_sky()


# --- Places -------------------------------------------------------------------

func _dress_pool(pl: Dictionary) -> void:
	if style == "frozen":
		for i in 4:
			_snowman(_at(pl, rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, -0.2)), rng.randf_range(0.8, 1.1))
		for side in [-1.0, 1.0]:
			_pine(_at(pl, side * 0.92, 0.8), rng.randf_range(2.5, 4.0))
			_pine(_at(pl, side * 0.85, -0.85), rng.randf_range(2.0, 3.0))
		_sign(_at(pl, 0.0, -0.95), pl.heading, "WRONG WAY UP  ↑", Color(0.2, 0.45, 0.8))
		return
	for i in 6:
		var ring := _ring(rng.randf_range(0.5, 0.8), _bright())
		ring.position = _at(pl, rng.randf_range(-0.8, 0.8), rng.randf_range(-0.7, 0.3)) + Vector3.UP * 0.08
		ring.rotation = Vector3(rng.randf_range(-0.1, 0.1), rng.randf() * TAU, rng.randf_range(-0.1, 0.1))
	_lifeguard_chair(_at(pl, -0.85, -0.75), pl.heading)
	_umbrella(_at(pl, 0.85, -0.7), 1.6)
	_lounger(_at(pl, 0.7, -0.35), pl.heading)
	_palm(_at(pl, 0.92, 0.85))
	_palm(_at(pl, -0.92, 0.85))
	_sign(_at(pl, 0.0, -0.95), pl.heading, "NO RUNNING  ·  ONLY CLIMBING  ↑", Color(0.95, 0.3, 0.3))


func _dress_camp(pl: Dictionary, index: int) -> void:
	var zones := slide.map.zones
	var next: String = zones[mini(index + 1, zones.size() - 1)].title
	var c: Color = BRIGHTS[index % BRIGHTS.size()]
	for side in [-1.0, 1.0]:
		_flag(_at(pl, side * 0.9, 0.9), c if side < 0 else Color.WHITE)
		_flag(_at(pl, side * 0.9, -0.9), Color.WHITE if side < 0 else c)
	_sign(_at(pl, 0.0, 0.95), pl.heading, "CAMP %d  ·  NEXT: %s" % [index + 1, next.to_upper()], c)
	if style == "frozen":
		_pine(_at(pl, -0.8, 0.0), 3.0)
		_snowman(_at(pl, 0.75, -0.2), 1.0)
		return
	_umbrella(_at(pl, -0.75, -0.2), 1.5)
	_lounger(_at(pl, -0.75, 0.25), pl.heading)
	for i in 3:
		var ring := _ring(0.55, _bright())
		ring.position = _at(pl, 0.78, 0.1) + Vector3.UP * (0.12 + i * 0.26)
		ring.rotation.y = rng.randf() * TAU


func _dress_summit(pl: Dictionary) -> void:
	for i in 6:
		var a := TAU * i / 6.0
		_flag(_at(pl, cos(a) * 0.85, sin(a) * 0.85), BRIGHTS[i % BRIGHTS.size()])
	if style == "frozen":
		_snowman(_at(pl, 0.0, 0.3), 2.2)
	else:
		var duck := _duck(2.2)
		duck.position = _at(pl, 0.0, 0.45)
		duck.rotation.y = atan2(-pl.heading.x, -pl.heading.z)
	_sign(_at(pl, 0.0, -0.9), pl.heading, "SUMMIT!", Color(1.0, 0.75, 0.1))


## Giant floating things beside the route, each on its own cloud, bobbing gently.
func _dress_sky() -> void:
	var segs := slide.segments
	var i := 6
	while i < segs.size():
		var sg: Dictionary = segs[i]
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var pos: Vector3 = Vector3(sg.a) + Vector3(sg.right) * side * rng.randf_range(22.0, 36.0) + Vector3.UP * rng.randf_range(-6.0, 6.0)
		if _clear_of_route(pos, 14.0):
			var thing: Node3D
			var r := rng.randf()
			if style == "frozen":
				thing = _snowman(pos, rng.randf_range(3.0, 4.5)) if r < 0.5 else _ice_chunk(pos, rng.randf_range(3.0, 5.0))
			elif r < 0.4:
				thing = _duck(rng.randf_range(3.5, 5.0))
				thing.position = pos
			elif r < 0.75:
				thing = _beach_ball(rng.randf_range(2.0, 3.0))
				thing.position = pos + Vector3.UP * 1.5
			else:
				thing = _ring(rng.randf_range(2.5, 3.5), _bright())
				thing.position = pos + Vector3.UP * 0.4
			thing.rotation.y = rng.randf() * TAU
			slide._puff(pos + Vector3.DOWN * 0.5, Vector3(8, 1, 8))
			_bob(thing)
			sky_things.append(thing)
		i += rng.randi_range(10, 18)


func _clear_of_route(pos: Vector3, dist: float) -> bool:
	for sg in slide.segments:
		var a: Vector3 = sg.a
		if Vector2(a.x - pos.x, a.z - pos.z).length() < dist and absf(a.y - pos.y) < 12.0:
			return false
	return true


func _small_thing(pos: Vector3) -> void:
	if style == "frozen":
		_snowman(pos, 0.6)
	elif rng.randf() < 0.5:
		var ring := _ring(0.5, _bright())
		ring.position = pos + Vector3.UP * 0.12
		ring.rotation.y = rng.randf() * TAU
	else:
		var ball := _beach_ball(0.45)
		ball.position = pos + Vector3.UP * 0.45


# --- Props --------------------------------------------------------------------

## A built model (assets/models/<category>/<name>/<name>.glb), or null if it hasn't been built.
func _model(category: String, name: String, scale_by := 1.0) -> Node3D:
	var path := "res://assets/models/%s/%s/%s.glb" % [category, name, name]
	if not ResourceLoader.exists(path):
		return null
	var n := (load(path) as PackedScene).instantiate() as Node3D
	n.scale = Vector3.ONE * scale_by
	add_child(n)
	return n


## Wrap a bottom-origin model so the wrapper's origin is at its centre (things placed by
## their middle: balls, rings floating).
func _centred(model: Node3D, half_height: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	model.reparent(root, false)
	model.position = Vector3.DOWN * half_height
	return root


func _ring(radius: float, colour: Color) -> Node3D:
	var built := _model("park", "rubber_ring", radius / 0.55)
	if built:
		return _centred(built, 0.15 * radius / 0.55)
	var t := TorusMesh.new()
	t.outer_radius = radius
	t.inner_radius = radius * 0.52
	t.rings = 32
	t.ring_segments = 16
	var mi := _mesh(t, null)
	var m := ShaderMaterial.new()
	m.shader = _band_shader
	m.set_shader_parameter("a", colour)
	m.set_shader_parameter("b", Color.WHITE)
	m.set_shader_parameter("bands", 8.0)
	mi.material_override = m
	return mi


func _beach_ball(radius: float) -> Node3D:
	var built := _model("park", "beach_ball", radius / 0.5)
	if built:
		return _centred(built, radius)
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2
	var mi := _mesh(s, null)
	var m := ShaderMaterial.new()
	m.shader = _band_shader
	m.set_shader_parameter("a", _bright())
	m.set_shader_parameter("b", Color.WHITE)
	m.set_shader_parameter("bands", 6.0)
	mi.material_override = m
	return mi


func _duck(size: float) -> Node3D:
	var built := _model("park", "rubber_duck", size * 1.15)
	if built:
		return built
	var root := Node3D.new()
	add_child(root)
	var yellow := _mat(Color(1.0, 0.85, 0.15))
	var body := _sphere(size * 0.55, yellow, root)
	body.scale = Vector3(1.0, 0.75, 1.35)
	body.position = Vector3(0, size * 0.42, 0)
	var head := _sphere(size * 0.32, yellow, root)
	head.position = Vector3(0, size * 0.95, -size * 0.45)
	var beak := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = size * 0.05
	bm.bottom_radius = size * 0.16
	bm.height = size * 0.3
	beak.mesh = bm
	beak.material_override = _mat(Color(1.0, 0.45, 0.1))
	beak.position = Vector3(0, size * 0.9, -size * 0.8)
	beak.rotation.x = -PI / 2
	beak.scale = Vector3(1, 1, 0.5)
	root.add_child(beak)
	for side in [-1.0, 1.0]:
		var eye := _sphere(size * 0.05, _mat(Color(0.05, 0.05, 0.08)), root)
		eye.position = Vector3(side * size * 0.15, size * 1.05, -size * 0.72)
	var tail := _sphere(size * 0.18, yellow, root)
	tail.position = Vector3(0, size * 0.65, size * 0.68)
	tail.scale = Vector3(0.8, 1.2, 0.6)
	return root


func _umbrella(pos: Vector3, radius: float) -> void:
	var built := _model("park", "parasol", radius / 1.5)
	if built:
		built.position = pos
		built.rotation.y = rng.randf() * TAU
		return
	var pole := _cylinder(0.05, 2.4, _mat(Color.WHITE))
	pole.position = pos + Vector3.UP * 1.2
	var canopy := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = radius
	cone.height = 0.55
	cone.radial_segments = 24
	canopy.mesh = cone
	var m := ShaderMaterial.new()
	m.shader = _band_shader
	m.set_shader_parameter("a", _bright())
	m.set_shader_parameter("b", Color.WHITE)
	m.set_shader_parameter("bands", 10.0)
	canopy.material_override = m
	canopy.position = pos + Vector3.UP * 2.35
	add_child(canopy)


func _lounger(pos: Vector3, heading: Vector3) -> void:
	var built := _model("park", "lounger")
	if built:
		built.position = pos
		built.rotation.y = atan2(heading.x, heading.z) + PI / 2
		return
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	root.rotation.y = atan2(heading.x, heading.z) + PI / 2
	var white := _mat(Color.WHITE)
	var cushion := _mat(_bright())
	_box_at(root, Vector3(0.7, 0.08, 1.6), Vector3(0, 0.35, 0), white)
	_box_at(root, Vector3(0.6, 0.08, 1.2), Vector3(0, 0.42, 0.15), cushion)
	var back := _box_at(root, Vector3(0.6, 0.08, 0.7), Vector3(0, 0.65, -0.75), cushion)
	back.rotation.x = 0.9
	for x in [-0.3, 0.3]:
		for z in [-0.7, 0.7]:
			_box_at(root, Vector3(0.05, 0.35, 0.05), Vector3(x, 0.17, z), white)


func _lifeguard_chair(pos: Vector3, heading: Vector3) -> void:
	var built := _model("park", "lifeguard_chair")
	if built:
		built.position = pos
		built.rotation.y = atan2(heading.x, heading.z)
		_umbrella(pos + Vector3.UP * 2.65, 0.9)
		return
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	root.rotation.y = atan2(heading.x, heading.z) + PI
	var red := _mat(Color(0.95, 0.25, 0.2))
	var white := _mat(Color.WHITE)
	for x in [-0.45, 0.45]:
		for z in [-0.45, 0.45]:
			_box_at(root, Vector3(0.1, 2.0, 0.1), Vector3(x, 1.0, z), white)
	_box_at(root, Vector3(1.1, 0.12, 1.1), Vector3(0, 2.0, 0), red)
	_box_at(root, Vector3(1.1, 0.9, 0.1), Vector3(0, 2.5, 0.5), red)
	var label := Label3D.new()
	label.text = "LIFEGUARD"
	label.font_size = 40
	label.position = Vector3(0, 2.55, 0.44)
	label.rotation.y = PI
	label.modulate = Color.WHITE
	root.add_child(label)
	_umbrella(pos + Vector3.UP * 1.3, 1.0)


func _palm(pos: Vector3) -> void:
	var built := _model("park", "palm", rng.randf_range(0.9, 1.15))
	if built:
		built.position = pos
		built.rotation.y = rng.randf() * TAU
		return
	var pot := _cylinder(0.45, 0.6, _mat(Color(0.8, 0.42, 0.25)))
	pot.position = pos + Vector3.UP * 0.3
	var bark := _mat(Color(0.55, 0.38, 0.22))
	var lean := Vector3(rng.randf_range(-0.15, 0.15), 1.0, rng.randf_range(-0.15, 0.15)).normalized()
	var top := pos + Vector3.UP * 0.6
	for i in 5:
		var seg := _cylinder(0.16 - i * 0.015, 0.7, bark)
		seg.position = top + lean * 0.35
		seg.basis = Basis(Quaternion(Vector3.UP, lean))
		top += lean * 0.68
		lean = (lean + Vector3(lean.x, 0, lean.z) * 0.25).normalized()
	var leaf := _mat(Color(0.25, 0.7, 0.25))
	for i in 7:
		var a := TAU * i / 7.0
		var l := _box_at(self, Vector3(0.35, 0.05, 1.8), top + Vector3(cos(a), -0.3, sin(a)) * 0.8, leaf)
		l.rotation = Vector3(0.45, -a + PI / 2, 0)


func _flag(pos: Vector3, colour: Color) -> void:
	var built := _model("park", "flag_pole")
	if built:
		built.position = pos
	else:
		var pole := _cylinder(0.04, 3.2, _mat(Color.WHITE))
		pole.position = pos + Vector3.UP * 1.6
	var flag := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.1, 0.7)
	q.subdivide_width = 8
	q.orientation = PlaneMesh.FACE_Z
	flag.mesh = q
	var m := ShaderMaterial.new()
	m.shader = _flag_shader
	m.set_shader_parameter("colour", colour)
	flag.material_override = m
	flag.position = pos + Vector3(0.58, 2.8, 0)
	add_child(flag)


func _sign(pos: Vector3, heading: Vector3, text: String, colour: Color) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	root.rotation.y = atan2(heading.x, heading.z) + PI
	var width := maxf(2.0, text.length() * 0.17)
	var built := _model("park", "sign_board")
	if built:
		built.reparent(root, false)
		built.scale = Vector3(width / 2.0, 1.0, 1.0)
		# The board's face, painted the sign's colour.
		_box_at(root, Vector3(width - 0.12, 0.58, 0.1), Vector3(0, 2.0, 0), _mat(colour))
	else:
		_box_at(root, Vector3(width, 0.7, 0.1), Vector3(0, 2.0, 0), _mat(colour))
		for x in [-width / 2 + 0.15, width / 2 - 0.15]:
			_box_at(root, Vector3(0.08, 1.7, 0.08), Vector3(x, 0.85, 0), _mat(Color.WHITE))
	# Text on both faces, so the sign reads from either side.
	for face in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = text
		label.font_size = 96
		label.pixel_size = 0.0035
		label.outline_size = 8
		label.outline_modulate = colour.darkened(0.4)
		label.modulate = Color.WHITE
		label.double_sided = false
		label.position = Vector3(0, 2.0, face * 0.07)
		label.rotation.y = 0.0 if face > 0 else PI
		root.add_child(label)


func _pine(pos: Vector3, height: float) -> void:
	var green := _mat(Color(0.12, 0.42, 0.25))
	var snow := _mat(Color(0.95, 0.97, 1.0))
	var trunk := _cylinder(0.15, height * 0.25, _mat(Color(0.4, 0.28, 0.18)))
	trunk.position = pos + Vector3.UP * height * 0.12
	for i in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = height * (0.32 - i * 0.07)
		cm.height = height * 0.4
		cone.mesh = cm
		cone.material_override = snow if i == 2 else green
		cone.position = pos + Vector3.UP * height * (0.35 + i * 0.22)
		add_child(cone)


func _snowman(pos: Vector3, size: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	var snow := _mat(Color(0.96, 0.98, 1.0))
	var y := 0.0
	for r in [0.5, 0.36, 0.25]:
		var ball := _sphere(r * size, snow, root)
		y += r * size * (0.9 if y > 0.0 else 1.0)
		ball.position = Vector3(0, y, 0)
		y += r * size * 0.8
	var nose := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.05 * size
	cm.height = 0.3 * size
	nose.mesh = cm
	nose.material_override = _mat(Color(1.0, 0.5, 0.1))
	nose.position = Vector3(0, y - 0.25 * size, -0.3 * size)
	nose.rotation.x = -PI / 2
	root.add_child(nose)
	return root


func _ice_chunk(pos: Vector3, size: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	for i in 4:
		var r := size * rng.randf_range(0.3, 0.5)
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2
		sm.radial_segments = 6
		sm.rings = 3
		var s := _mesh(sm, _mat(Color(0.75, 0.9, 1.0)), root)
		s.position = Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.2, 0.8), rng.randf_range(-0.4, 0.4)) * size
	return root


# --- Helpers ------------------------------------------------------------------

## A point on a platform: lx, lz in -1..1 across / along it.
func _at(pl: Dictionary, lx: float, lz: float) -> Vector3:
	var h: Vector3 = pl.heading
	var x := Vector3.UP.cross(h).normalized()
	var size: Vector3 = pl.size
	return Vector3(pl.centre) + x * lx * size.x / 2 + h * lz * size.z / 2


func _bob(n: Node3D) -> void:
	var base := n.position
	var tw := create_tween().set_loops()
	tw.tween_property(n, "position", base + Vector3.UP * 0.6, rng.randf_range(1.8, 2.6)).set_trans(Tween.TRANS_SINE)
	tw.tween_property(n, "position", base, rng.randf_range(1.8, 2.6)).set_trans(Tween.TRANS_SINE)


func _bright() -> Color:
	var c: Color = BRIGHTS[rng.randi() % BRIGHTS.size()]
	return c


func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.35
		_mats[c] = m
	return _mats[c]


func _mesh(mesh: Mesh, mat: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	(parent if parent else self).add_child(mi)
	return mi


func _sphere(radius: float, mat: Material, parent: Node = null) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2
	return _mesh(s, mat, parent)


func _cylinder(radius: float, height: float, mat: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	return _mesh(c, mat)


func _box_at(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := _mesh(b, mat, parent)
	mi.position = pos
	return mi
