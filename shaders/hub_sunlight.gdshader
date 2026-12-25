shader_type canvas_item;
render_mode blend_add, unshaded;

uniform sampler2D dust : filter_linear;
uniform float phase : hint_range(-1.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 0.3) = 0.14;

// Light through the gaps in the curtain, in portrait canvas coordinates.
float beam(float x, float center, float width) {
	return 1.0 - smoothstep(width * 0.48, width, abs(x - center));
}

void fragment() {
	float drift = phase * (4.0 / 720.0);
	float x = UV.x - UV.y * 1.07 + drift;
	float stripes = beam(x, -0.23, 0.044) + beam(x, -0.10, 0.09)
			+ 0.62 * beam(x, 0.025, 0.027) + 0.78 * beam(x, 0.16, 0.079);
	float falloff = 1.0 - smoothstep(0.12, 0.68, UV.y);
	vec3 glow = texture(dust, UV * 0.9 + vec2(drift, 0.01)).rgb;
	float alpha = 0.92 + 0.08 * phase;
	COLOR = vec4((glow * 0.55 + vec3(1.0, 0.86, 0.58) * stripes * falloff) * strength, alpha);
}
