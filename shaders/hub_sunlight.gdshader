shader_type canvas_item;
render_mode blend_add, unshaded;

uniform sampler2D dust : filter_linear;
uniform float phase : hint_range(-1.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 0.3) = 0.048;

// Soft morning rays focused near top-left window, dissolving gently before center UI.
float beam(float x, float center, float width) {
	return 1.0 - smoothstep(width * 0.45, width, abs(x - center));
}

void fragment() {
	float drift = phase * (3.0 / 720.0);
	float x = UV.x - UV.y * 1.05 + drift;
	float stripes = beam(x, -0.22, 0.045) + 0.85 * beam(x, -0.09, 0.085)
			+ 0.55 * beam(x, 0.04, 0.035);
	float v_falloff = 1.0 - smoothstep(0.06, 0.52, UV.y);
	float h_falloff = 1.0 - smoothstep(0.28, 0.76, UV.x);
	float falloff = v_falloff * h_falloff;
	vec3 glow = texture(dust, UV * 0.9 + vec2(drift, 0.01)).rgb * falloff;
	float breath = 0.90 + 0.10 * phase;
	COLOR = vec4((glow * 0.30 + vec3(1.0, 0.92, 0.72) * stripes * falloff) * strength * breath, 1.0);
}
