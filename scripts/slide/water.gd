class_name Water
extends RefCounted
## Water-type surfaces (wet, pool, ice, slime) drawn with water.gdshader, plus waterfalls and
## spray. The approach and the baked textures (foam, ripple normals) come from Ferrymen
## (docs/WATER.md there; textures remade by tools/water/make_water_textures.py).
## Looks only: gameplay still reads the surface name (scripts/maps/surfaces.gd).

const SHADER := preload("res://scripts/slide/water.gdshader")
const FALL_SHADER := preload("res://scripts/slide/waterfall.gdshader")
const FOAM := preload("res://assets/textures/water/foam.png")
const RIPPLES := preload("res://assets/textures/water/ripples_normal.png")

## Shader settings per surface.
const LOOKS := {
	"wet": {"water_color": Color(0.16, 0.6, 0.95), "deep_color": Color(0.03, 0.33, 0.78), "speed": 3.5, "white": 0.6},
	"pool": {"water_color": Color(0.25, 0.72, 0.95), "deep_color": Color(0.06, 0.45, 0.85), "speed": 0.2,
		"white": 0.15, "rings": 0.6, "ripple_size": 4.0, "ripple_depth": 0.5},
	"ice": {"water_color": Color(0.88, 0.95, 1.0), "deep_color": Color(0.6, 0.8, 0.95), "speed": 0.0,
		"white": 0.35, "roughness_v": 0.12, "glint": 0.8, "ripple_depth": 0.25, "glow": 0.15},
	"slime": {"water_color": Color(0.5, 0.95, 0.22), "deep_color": Color(0.18, 0.55, 0.06),
		"foam_color": Color(0.85, 1.0, 0.6), "speed": 0.7, "white": 0.35, "roughness_v": 0.2, "bubbles": 0.8,
		"ripple_size": 4.0},
}

static var _cache := {}


static func is_water(surface: String) -> bool:
	return LOOKS.has(surface)


## The material for a water-type surface. use_uv: the mesh has UVs in metres (v uphill);
## otherwise the flow runs along the mesh's own -Z (box ramps are built that way).
static func material(surface: String, use_uv: bool) -> ShaderMaterial:
	var key := "%s#%s" % [surface, use_uv]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("foam_tex", FOAM)
	m.set_shader_parameter("ripples", RIPPLES)
	m.set_shader_parameter("use_uv", use_uv)
	for k in LOOKS[surface]:
		m.set_shader_parameter(k, LOOKS[surface][k])
	_cache[key] = m
	return m


## Water pouring over a lip at `top`, down `height` to the foot, `width` across; `out` is the
## way it pours (horizontal), `axis` runs along the lip. A sheet bowed out in the curve thrown
## water takes, clear of the face, glassy at the lip and white where it lands.
static func waterfall(top: Vector3, out: Vector3, axis: Vector3, width: float, height: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 10
	var hw := width / 2
	var pts: Array[Vector3] = []
	for i in rows + 1:
		var u := float(i) / rows
		# Thrown out a little, then falling.
		pts.append(top + out * (0.08 + 0.55 * sqrt(u)) + Vector3.DOWN * height * u)
	for i in rows:
		var a := pts[i]
		var b := pts[i + 1]
		var va := float(i) / rows
		var vb := float(i + 1) / rows
		var n := (b - a).cross(axis).normalized()
		for v in [[a - axis * hw, Vector2(0, va)], [a + axis * hw, Vector2(width, va)], [b + axis * hw, Vector2(width, vb)],
				[a - axis * hw, Vector2(0, va)], [b + axis * hw, Vector2(width, vb)], [b - axis * hw, Vector2(0, vb)]]:
			st.set_normal(n)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = FALL_SHADER
	m.set_shader_parameter("foam_tex", FOAM)
	m.set_shader_parameter("width", width)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## White spray where water lands.
static func spray(pos: Vector3, out: Vector3, width: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 32
	p.lifetime = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(width * 0.35, 0.1, width * 0.35)
	p.direction = (out + Vector3.UP * 1.5).normalized()
	p.spread = 35.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -9.8, 0)
	var drop := SphereMesh.new()
	drop.radius = 0.07
	drop.height = 0.14
	drop.radial_segments = 6
	drop.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.94, 0.97, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.mesh = drop
	p.material_override = m
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	return p
