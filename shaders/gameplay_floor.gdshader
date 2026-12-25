shader_type canvas_item;
render_mode unshaded;

uniform vec4 wood : source_color = vec4(0.95, 0.82, 0.68, 1.0);
uniform vec4 light_pool : source_color = vec4(1.0, 0.91, 0.65, 0.4);

void fragment() {
	// Keep the plank seams, but compress the contrast behind the cats.
	vec3 texel = texture(TEXTURE, UV).rgb;
	float grain = dot(texel, vec3(0.24, 0.63, 0.13)) - 0.85;
	vec3 floor_color = wood.rgb + grain * 0.66;
	vec2 p = (SCREEN_UV - vec2(0.5, 0.804)) / vec2(0.64, 0.162);
	p.y += p.x * 0.12;
	float pool = 1.0 - smoothstep(0.18, 1.0, length(p));
	vec3 lit = mix(floor_color, light_pool.rgb + grain * 0.46, pool * light_pool.a);
	float edge = smoothstep(0.68, 1.0, abs(SCREEN_UV.x * 2.0 - 1.0));
	float foot = smoothstep(0.92, 1.0, SCREEN_UV.y);
	COLOR = vec4(lit * (1.0 - edge * 0.065 - foot * 0.13), 1.0);
}
