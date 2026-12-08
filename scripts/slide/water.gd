class_name Water
extends RefCounted
## Water-type surfaces (wet, pool, ice, slime) drawn with water.gdshader, plus waterfalls and
## spray. Looks only: gameplay still reads the surface name (scripts/maps/surfaces.gd).

const SHADER := preload("res://scripts/slide/water.gdshader")

## Shader settings per surface.
const LOOKS := {
	"wet": {"deep": Color(0.05, 0.38, 0.85), "shallow": Color(0.35, 0.8, 1.0), "flow_speed": 1.6, "streak": 0.75, "stretch": 3.5},
	"pool": {"deep": Color(0.1, 0.55, 0.9), "shallow": Color(0.45, 0.9, 1.0), "flow_speed": 0.15, "streak": 0.25, "stretch": 1.0, "ripple": 0.8},
	"ice": {"deep": Color(0.55, 0.78, 0.95), "shallow": Color(0.9, 0.97, 1.0), "foam": Color(1, 1, 1), "flow_speed": 0.0, "streak": 0.35, "stretch": 1.5, "roughness_v": 0.12, "sparkle": 0.8},
	"slime": {"deep": Color(0.2, 0.55, 0.08), "shallow": Color(0.55, 0.95, 0.25), "foam": Color(0.85, 1.0, 0.6), "flow_speed": 0.45, "streak": 0.4, "stretch": 2.0, "roughness_v": 0.2, "bubbles": 0.8},
	"waterfall": {"deep": Color(0.35, 0.72, 1.0), "shallow": Color(0.8, 0.96, 1.0), "flow_speed": 4.0, "streak": 1.0, "stretch": 5.0, "glow": 0.55},
}

static var _cache := {}
static var _noise: NoiseTexture2D
static var _noise_normal: NoiseTexture2D


static func is_water(surface: String) -> bool:
	return LOOKS.has(surface)


## The material for a water-type surface. use_uv: the mesh has UVs in metres (v uphill);
## otherwise the flow runs along the mesh's own -Z (box ramps are built that way).
static func material(surface: String, use_uv: bool) -> ShaderMaterial:
	var key := "%s#%s" % [surface, use_uv]
	if _cache.has(key):
		return _cache[key]
	_make_noise()
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("noise", _noise)
	m.set_shader_parameter("noise_normal", _noise_normal)
	m.set_shader_parameter("use_uv", use_uv)
	for k in LOOKS[surface]:
		m.set_shader_parameter(k, LOOKS[surface][k])
	_cache[key] = m
	return m


## A sheet of falling water from `top` down `height`, `width` wide, facing `out`.
static func waterfall(top: Vector3, out: Vector3, axis: Vector3, width: float, height: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width / 2
	var a0 := top - axis * hw + out * 0.06
	var a1 := top + axis * hw + out * 0.06
	var b0 := a0 + Vector3.DOWN * height + out * 0.25
	var b1 := a1 + Vector3.DOWN * height + out * 0.25
	# v is "uphill" (up the face), so the pattern runs down.
	for v in [[a0, Vector2(-hw, height)], [a1, Vector2(hw, height)], [b1, Vector2(hw, 0)],
			[a0, Vector2(-hw, height)], [b1, Vector2(hw, 0)], [b0, Vector2(-hw, 0)]]:
		st.set_normal(out)
		st.set_uv(v[1])
		st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material("waterfall", true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## White spray where water hits something.
static func spray(pos: Vector3, out: Vector3, width: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 28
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
	m.albedo_color = Color(0.92, 0.97, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.mesh = drop
	p.material_override = m
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	return p


static func _make_noise() -> void:
	if _noise:
		return
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	_noise = NoiseTexture2D.new()
	_noise.width = 256
	_noise.height = 256
	_noise.seamless = true
	_noise.noise = fn
	_noise_normal = NoiseTexture2D.new()
	_noise_normal.width = 256
	_noise_normal.height = 256
	_noise_normal.seamless = true
	_noise_normal.as_normal_map = true
	_noise_normal.bump_strength = 6.0
	_noise_normal.noise = fn
