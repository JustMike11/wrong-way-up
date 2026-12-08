shader_type spatial;
// Water (and ice, slime) on the slide, after Ferrymen's chute.gdshader: the baked foam texture
// (assets/textures/water/foam.png) stretched along the slope and scrolling down it makes the
// white streaks, whiter where it runs faster; Ferrymen's baked ripple normals make the surface.
// Downhill is model -Z on box ramps; swept curves carry UVs in metres (v increases uphill).
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D foam_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 water_color : source_color = vec3(0.12, 0.55, 0.9);
uniform vec3 deep_color : source_color = vec3(0.04, 0.32, 0.72);
uniform vec3 foam_color : source_color = vec3(0.93, 0.96, 1.0);
uniform float speed = 3.5;           // m/s the water runs downhill (0: still)
uniform float white = 0.55;          // how white the streaks get
uniform float ripple_size = 2.5;     // metres per ripple-texture repeat
uniform float ripple_depth = 0.7;
uniform float roughness_v = 0.05;
uniform float glint = 0.0;           // ice: sparkles
uniform float bubbles = 0.0;         // slime: dark blobs drifting down
uniform float rings = 0.0;           // pool: spreading rings
uniform float glow = 0.1;
uniform bool use_uv = false;

varying vec2 m;   // metres: x across, y uphill

void vertex() {
	m = use_uv ? UV : VERTEX.xz;
}

void fragment() {
	float d = -m.y;                   // metres downhill
	float t = TIME * speed;
	// Streaks: the foam texture stretched along the run, scrolling down it (two scales).
	float streak = texture(foam_tex, vec2(m.x / 3.0, (d - t) / 14.0)).r * 0.6
			+ texture(foam_tex, vec2(m.x / 1.4 + 0.37, (d - t) / 6.0)).r * 0.4;
	float foam = smoothstep(0.62 - white * 0.35, 0.86 - white * 0.2, streak) * white;
	// Body colour: patchy deep / shallow, drifting slowly.
	float patch = texture(foam_tex, vec2(m.x / 9.0, (d - t * 0.3) / 9.0)).r;
	vec3 col = mix(deep_color, water_color, smoothstep(0.2, 0.7, patch));
	if (rings > 0.0) {
		vec2 cell = fract(m / 6.0) - 0.5;
		float r = sin(length(cell) * 38.0 - TIME * 2.2) * 0.5 + 0.5;
		foam = max(foam, smoothstep(0.92, 1.0, r) * rings * (1.0 - length(cell) * 1.6));
	}
	if (bubbles > 0.0) {
		float b = smoothstep(0.66, 0.74, texture(foam_tex, vec2(m.x / 2.0, (d - t * 0.4) / 2.0)).r);
		col = mix(col, deep_color * 0.55, b * bubbles);
	}
	ALBEDO = mix(col, foam_color, foam);
	if (glint > 0.0) {
		float g = smoothstep(0.9, 0.96, texture(foam_tex, m / 0.7).r);
		ALBEDO += vec3(g * glint);
	}
	ROUGHNESS = mix(roughness_v, 0.85, foam);
	SPECULAR = mix(0.65, 0.08, foam);
	vec2 rp = vec2(m.x, d - t * 0.6) / ripple_size;
	vec3 n1 = texture(ripples, rp).rgb;
	vec3 n2 = texture(ripples, rp * 0.53 + vec2(0.41, 0.17)).rgb;
	NORMAL_MAP = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = ripple_depth;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = ALBEDO * glow + foam_color * fres * 0.08;
}
