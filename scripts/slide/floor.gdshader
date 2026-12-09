shader_type spatial;
// The slide's floor: a skin (what the slide is made of) with the surface on top of it.
//   style 0 fibreglass  glossy moulded panels, seams across, bolts beside the seams
//   style 1 vinyl       inflatable: fat quilted tubes across the slide, alternating colours
//   style 2 worn        fibreglass that's seen some weather: faded, scuffed, scratched
// Surface layers (gameplay reads the surface name; this is looks only):
//   wet    a thin film of running water over the skin: tint, foam streaks, ripples
//   slime  green gloop mostly hiding the skin
//   ice    frosted over, with glints
//   pad    orange non-slip rubber with moulded dimples
// Metres come from UVs on swept curves, or the mesh's own xz on box ramps (y = uphill).
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D foam_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform int style = 0;
uniform vec3 base_color : source_color = vec3(1.0, 0.78, 0.2);
uniform vec3 alt_color : source_color = vec3(1.0, 0.86, 0.4);
uniform vec3 seam_color : source_color = vec3(0.35, 0.3, 0.25);
uniform float panel = 3.0;           // metres along per moulded panel
uniform float wear = 0.0;
uniform float wet = 0.0;
uniform float slime = 0.0;
uniform float ice = 0.0;
uniform float pad = 0.0;
uniform vec3 water_color : source_color = vec3(0.2, 0.62, 1.0);
uniform vec3 slime_color : source_color = vec3(0.45, 0.92, 0.2);
uniform vec3 pad_color : source_color = vec3(1.0, 0.55, 0.15);
uniform float speed = 3.5;
uniform bool use_uv = false;

varying vec2 m;

void vertex() {
	m = use_uv ? UV : VERTEX.xz;
}

void fragment() {
	float d = -m.y;
	float mottle = texture(foam_tex, m / 7.0).r;
	vec3 col;
	float rough = 0.45;   // glossy, but not a mirror: at grazing angles it would just show the sky
	float spec = 0.3;

	if (style == 1) {
		// Inflatable: tubes 0.9 m apart, alternating colours, shaded round with a highlight.
		float q = fract(m.y / 0.9);
		float idx = floor(m.y / 0.9);
		col = mix(base_color, alt_color, mod(idx, 2.0));
		col *= 0.72 + 0.28 * sin(q * 3.14159);
		col += vec3(0.16) * smoothstep(0.22, 0.32, q) * (1.0 - smoothstep(0.32, 0.45, q));
		col = mix(col, seam_color, (1.0 - smoothstep(0.0, 0.04, q)) * 0.6);
		rough = 0.3;
	} else {
		// Fibreglass panels with seams across and a bolt either side every metre.
		float idx = floor(m.y / panel);
		float s = abs(fract(m.y / panel + 0.5) - 0.5) * panel;   // metres from the nearest seam
		col = mix(base_color, alt_color, mod(idx, 2.0) * 0.5);
		col *= 0.95 + 0.08 * mottle;
		float seam = 1.0 - smoothstep(0.012, 0.035, s);
		float bolt = 1.0 - smoothstep(0.022, 0.032, length(vec2(fract(m.x) - 0.5, s - 0.12)));
		col = mix(col, seam_color, seam * 0.75);
		col = mix(col, vec3(0.85, 0.85, 0.88), bolt);
		if (style == 2) {
			// Weathered: faded, grimy patches, scratches running down the slope.
			float grime = smoothstep(0.35, 0.8, texture(foam_tex, m / 5.0 + 0.3).r);
			float scratch = smoothstep(0.78, 0.9, texture(foam_tex, vec2(m.x / 0.6, m.y / 9.0)).r);
			col = mix(col, vec3(dot(col, vec3(0.33))), 0.35 * wear);
			col *= 1.0 - grime * 0.3 * wear;
			col = mix(col, vec3(0.9), scratch * 0.35 * wear);
			rough = mix(0.45, 0.7, wear);
		}
	}

	if (pad > 0.0) {
		vec2 c = fract(m / 0.16) - 0.5;
		float dimple = 1.0 - smoothstep(0.18, 0.28, length(c));
		col = pad_color * (0.92 + 0.1 * mottle) * (1.0 - dimple * 0.2);
		rough = 0.85;
		spec = 0.2;
	}
	if (ice > 0.0) {
		float frost = texture(foam_tex, m / 2.0).r;
		col = mix(col, vec3(0.86, 0.94, 1.0), 0.7 + 0.2 * frost);
		col += vec3(smoothstep(0.9, 0.96, texture(foam_tex, m / 0.7).r) * 0.8);
		rough = 0.1;
	}
	float foam = 0.0;
	if (wet > 0.0) {
		// A thin running film: you still see the slide through it.
		float t = TIME * speed;
		float streak = texture(foam_tex, vec2(m.x / 3.0, (d - t) / 14.0)).r * 0.6
				+ texture(foam_tex, vec2(m.x / 1.4 + 0.37, (d - t) / 6.0)).r * 0.4;
		foam = smoothstep(0.66, 0.9, streak) * 0.4 * wet;
		float depth = texture(foam_tex, vec2(m.x / 9.0, (d - t * 0.3) / 9.0)).r;
		// Clear water: darkens and deepens the colour underneath a touch, barely tints it.
		col = mix(col, col * col * 1.1, 0.35 * wet);
		col = mix(col, water_color, (0.06 + 0.08 * depth) * wet);
		col = mix(col, vec3(0.95, 0.98, 1.0), foam);
		rough = mix(0.18, 0.6, foam);
		spec = 0.4;
		vec2 rp = vec2(m.x, d - t * 0.6) / 2.5;
		vec3 n1 = texture(ripples, rp).rgb;
		vec3 n2 = texture(ripples, rp * 0.53 + vec2(0.41, 0.17)).rgb;
		NORMAL_MAP = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 0.35 * wet;
	}
	if (slime > 0.0) {
		float t = TIME * 0.5;
		float gloop = texture(foam_tex, vec2(m.x / 3.0, (d - t) / 3.0)).r;
		float cover = smoothstep(0.15, 0.45, gloop);
		vec3 g = slime_color * (0.75 + 0.4 * gloop);
		float bubble = smoothstep(0.7, 0.76, texture(foam_tex, vec2(m.x / 1.5, (d - t * 0.7) / 1.5)).r);
		g = mix(g, slime_color * 0.45, bubble);
		col = mix(col, g, (0.55 + 0.45 * cover) * slime);
		rough = 0.15;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = col * 0.05;
}
