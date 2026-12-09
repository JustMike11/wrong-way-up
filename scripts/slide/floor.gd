class_name Floor
extends RefCounted
## The slide floor's look: a skin per zone (fibreglass / vinyl / worn, colours) with the surface
## layered on top (floor.gdshader). Skins come from MapDef.skin, overridden by ZoneDef.skin.
## Looks only: gameplay still reads the surface name (scripts/maps/surfaces.gd).

const SHADER := preload("res://scripts/slide/floor.gdshader")
const STYLES := {"fibreglass": 0, "vinyl": 1, "worn": 2}
const SURFACES := ["dry", "wet", "ice", "slime", "pad"]
## Every uniform is set from here: the Compatibility renderer doesn't reliably give
## source_color uniforms their shader defaults.
const DEFAULTS := {
	"base_color": Color(1.0, 0.78, 0.2), "alt_color": Color(1.0, 0.88, 0.45), "seam_color": Color(0.35, 0.3, 0.25),
	"water_color": Color(0.2, 0.62, 1.0), "slime_color": Color(0.45, 0.92, 0.2), "pad_color": Color(1.0, 0.55, 0.15),
	"panel": 3.0, "wear": 0.0, "speed": 3.5,
}

static var _cache := {}


static func is_floor(surface: String) -> bool:
	return surface in SURFACES


## skin: {style, base, alt, seam, panel, wear}. key: names the skin for caching.
static func material(surface: String, skin: Dictionary, key: String, use_uv: bool) -> ShaderMaterial:
	var cache_key := "%s#%s#%s" % [surface, key, use_uv]
	if _cache.has(cache_key):
		return _cache[cache_key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("foam_tex", Water.FOAM)
	m.set_shader_parameter("ripples", Water.RIPPLES)
	m.set_shader_parameter("use_uv", use_uv)
	m.set_shader_parameter("style", STYLES.get(skin.get("style", "fibreglass"), 0))
	for k in DEFAULTS:
		m.set_shader_parameter(k, DEFAULTS[k])
	for k in ["base", "alt", "seam"]:
		if skin.has(k):
			m.set_shader_parameter(k + "_color", skin[k])
	for k in ["panel", "wear"]:
		if skin.has(k):
			m.set_shader_parameter(k, skin[k])
	# Every layer set explicitly (don't lean on shader defaults).
	for layer in ["wet", "slime", "ice", "pad"]:
		m.set_shader_parameter(layer, 1.0 if surface == layer else 0.0)
	_cache[cache_key] = m
	return m


## A zone's skin: the map's, with the zone's own keys on top.
static func skin_for(map: MapDef, zone: ZoneDef) -> Dictionary:
	var s := map.skin.duplicate()
	s.merge(zone.skin, true)
	return s
