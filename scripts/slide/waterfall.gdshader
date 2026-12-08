shader_type spatial;
// Water pouring over a step's lip, after Ferrymen's falling_water.gdshader: a curved sheet from
// the lip (UV.y = 0) down to the foot (UV.y = 1), UV.x metres across. Clear and glassy at the
// lip, streaking and breaking white as it falls, white where it lands. Ends fade out.
render_mode cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D foam_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec3 water_color : source_color = vec3(0.2, 0.6, 0.95);
uniform vec3 foam_color : source_color = vec3(0.94, 0.97, 1.0);
uniform float speed = 1.6;           // streak repeats a second
uniform float width = 6.0;           // metres, to fade the ends

void fragment() {
	float along = UV.y;
	float t = TIME * speed;
	float streak = texture(foam_tex, vec2(UV.x / 2.2, along * 0.45 - t * 0.6)).r * 0.6
			+ texture(foam_tex, vec2(UV.x / 1.1 + 0.37, along * 0.9 - t * 1.1)).r * 0.4;
	float foam = smoothstep(0.55 - along * 0.5, 0.85 - along * 0.35, streak) * smoothstep(0.0, 0.25, along);
	foam = max(foam, smoothstep(0.7, 1.0, along) * (0.6 + 0.4 * streak));
	float ends = smoothstep(0.0, 0.6, UV.x) * smoothstep(0.0, 0.6, width - UV.x);
	ALBEDO = mix(water_color, foam_color, foam);
	ROUGHNESS = mix(0.06, 0.65, foam);
	SPECULAR = mix(0.5, 0.1, foam);
	EMISSION = ALBEDO * 0.25;
	ALPHA = mix(0.7, 0.97, foam) * ends;
}
