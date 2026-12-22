shader_type canvas_item;
render_mode blend_add;

uniform vec4 ray_color : source_color = vec4(1.0, 0.94, 0.74, 0.24);
uniform float ray_speed : hint_range(0.0, 3.0) = 0.35;
uniform float ray_angle : hint_range(-1.5, 1.5) = 0.42;
uniform float ray_density : hint_range(2.0, 24.0) = 7.5;
uniform float intensity : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	vec2 uv = UV;
	float diag = uv.x * cos(ray_angle) + uv.y * sin(ray_angle);
	float t = TIME * ray_speed;

	float wave1 = sin(diag * ray_density * 6.283185 + t) * 0.5 + 0.5;
	float wave2 = sin(diag * (ray_density * 0.57) * 6.283185 - t * 0.7 + 1.3) * 0.5 + 0.5;
	float beam = pow(wave1 * 0.65 + wave2 * 0.35, 2.4);

	// Soft fade towards bottom and outer horizontal edges
	float vertical_fade = smoothstep(1.0, 0.08, uv.y) * smoothstep(0.0, 0.12, uv.y);
	float edge_fade = smoothstep(0.0, 0.15, uv.x) * smoothstep(1.0, 0.85, uv.x);
	float alpha = beam * vertical_fade * edge_fade * ray_color.a * intensity;

	COLOR = vec4(ray_color.rgb, clamp(alpha, 0.0, 1.0));
}
