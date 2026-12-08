shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Water (and ice, slime) on the slide. Flows downhill: on boxes "downhill" is model -Z,
// on swept curves and waterfalls the mesh carries UVs in metres (v increases uphill).

uniform vec4 deep : source_color = vec4(0.08, 0.42, 0.85, 1.0);
uniform vec4 shallow : source_color = vec4(0.40, 0.82, 1.0, 1.0);
uniform vec4 foam : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flow_speed = 1.4;      // how fast the pattern runs downhill
uniform float streak = 0.7;          // strength of the white flow streaks
uniform float stretch = 3.0;         // streaks stretched along the flow
uniform float roughness_v = 0.04;
uniform float sparkle = 0.0;         // ice: glints
uniform float bubbles = 0.0;         // slime: dark blobs
uniform float ripple = 0.0;          // pool: rings
uniform float glow = 0.12;           // self-light (waterfalls are bright in any light)
uniform bool use_uv = false;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_normal : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec2 flow_uv;

void vertex() {
	flow_uv = use_uv ? UV : vec2(VERTEX.x, VERTEX.z);
}

void fragment() {
	float t = TIME * flow_speed;
	vec2 base = flow_uv * vec2(0.22, 0.22 / stretch);
	vec2 uv1 = base + vec2(0.0, t * 0.10);
	vec2 uv2 = base * 1.9 + vec2(0.37, t * 0.17);
	float n1 = texture(noise, uv1).r;
	float n2 = texture(noise, uv2).r;
	float streaks = smoothstep(0.58, 0.82, n1 * 0.55 + n2 * 0.6);
	vec3 col = mix(deep.rgb, shallow.rgb, smoothstep(0.25, 0.75, n2));
	if (ripple > 0.0) {
		float r = sin(length(fract(flow_uv * 0.08) - 0.5) * 40.0 - TIME * 2.0) * 0.5 + 0.5;
		col = mix(col, foam.rgb, smoothstep(0.85, 1.0, r) * ripple * n1);
	}
	if (bubbles > 0.0) {
		float b = smoothstep(0.62, 0.7, texture(noise, flow_uv * 0.35 + vec2(0.0, t * 0.05)).r);
		col = mix(col, deep.rgb * 0.6, b * bubbles);
	}
	col = mix(col, foam.rgb, streaks * streak);
	if (sparkle > 0.0) {
		float g = smoothstep(0.86, 0.9, texture(noise, flow_uv * 1.7).r);
		col += vec3(g * sparkle);
	}
	ALBEDO = col;
	ROUGHNESS = roughness_v;
	SPECULAR = 0.75;
	NORMAL_MAP = normalize(texture(noise_normal, uv1).rgb + texture(noise_normal, uv2).rgb - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.5;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = col * glow + foam.rgb * fres * 0.12;
}
