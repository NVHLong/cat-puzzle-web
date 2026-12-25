shader_type canvas_item;
render_mode blend_add, unshaded;

uniform sampler2D tex_a : filter_linear;
uniform sampler2D tex_b : filter_linear;
uniform vec4 tint_a : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform vec4 tint_b : source_color = vec4(1.0, 0.93, 0.80, 1.0);
uniform float weight_a : hint_range(0.0, 0.5) = 0.10;
uniform float weight_b : hint_range(0.0, 0.5) = 0.05;
uniform float phase = 0.0;
uniform vec2 drift_uv = vec2(0.012, 0.008);
uniform float scale_breath : hint_range(0.0, 0.15) = 0.03;
uniform float edge_zoom : hint_range(1.0, 1.2) = 1.05;

float soft_edge_fade(vec2 uv) {
	float fx = smoothstep(0.0, 0.04, uv.x) * (1.0 - smoothstep(0.95, 1.0, uv.x));
	float fy = smoothstep(0.0, 0.04, uv.y) * (1.0 - smoothstep(0.95, 1.0, uv.y));
	// Keep top-left anchor (0,0) bright so rays originate cleanly from top-left corner
	float tl_keep = (1.0 - smoothstep(0.0, 0.15, uv.x)) * (1.0 - smoothstep(0.0, 0.15, uv.y));
	return max(fx * fy, tl_keep);
}

void fragment() {
	float s1 = sin(phase);
	float c1 = cos(phase);

	// Opposite-phase breathing around top-left origin (0,0) + subtle cross-drift
	float zoom_a = edge_zoom + s1 * scale_breath;
	float zoom_b = edge_zoom - s1 * scale_breath;

	vec2 uv_a = UV / max(zoom_a, 0.5) + vec2(s1 * drift_uv.x, c1 * drift_uv.y);
	vec2 uv_b = UV / max(zoom_b, 0.5) + vec2(-c1 * drift_uv.x * 1.15, -s1 * drift_uv.y);

	vec2 uv_a_c = clamp(uv_a, vec2(0.0), vec2(1.0));
	vec2 uv_b_c = clamp(uv_b, vec2(0.0), vec2(1.0));

	vec3 col_a = texture(tex_a, uv_a_c).rgb * soft_edge_fade(uv_a_c);
	vec3 col_b = texture(tex_b, uv_b_c).rgb * soft_edge_fade(uv_b_c);

	vec3 light = col_a * tint_a.rgb * weight_a + col_b * tint_b.rgb * weight_b;
	// Oblique window bands fade before the front edge of the floor.
	float x = UV.x - UV.y * 1.04 + 0.016 * s1;
	float stripe = 1.0 - smoothstep(0.058, 0.12, abs(x + 0.28));
	stripe += 0.58 * (1.0 - smoothstep(0.018, 0.05, abs(x + 0.08)));
	stripe += 0.72 * (1.0 - smoothstep(0.046, 0.11, abs(x - 0.14)));
	float fade = 1.0 - smoothstep(0.64, 0.99, UV.y);
	light += tint_a.rgb * stripe * fade * (0.05 + weight_a * 0.4);
	COLOR = vec4(light, 1.0);
}
