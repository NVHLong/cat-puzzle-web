shader_type canvas_item;

uniform float jelly_strength : hint_range(0.0, 1.5) = 0.0;
uniform float jelly_speed : hint_range(0.5, 25.0) = 12.0;
uniform float jelly_phase : hint_range(0.0, 6.283185) = 0.0;
uniform float catnip_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 silhouette_color : source_color = vec4(0.45, 0.35, 0.75, 0.65);
uniform float silhouette_mix : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	// Anchor bottom at UV.y = 1.0 so the cat stays planted on its paws while top wobbles
	float top_weight = clamp(1.0 - UV.y, 0.0, 1.0);
	float t = TIME * jelly_speed + jelly_phase;
	float wobble_x = sin(t) * 8.0 * jelly_strength * top_weight;
	float wobble_y = cos(t * 1.5) * 3.5 * jelly_strength * top_weight;
	VERTEX.x += wobble_x;
	VERTEX.y += wobble_y;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	vec3 rgb = tex.rgb;
	float a = tex.a;

	// Catnip iridescent pastel rainbow shimmer
	if (catnip_mix > 0.001) {
		float hue = fract(UV.x * 0.6 + UV.y * 0.4 + TIME * 0.85);
		vec3 rainbow = clamp(abs(fract(hue + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
		vec3 pastel = mix(vec3(1.0), rainbow, 0.55);
		rgb = mix(rgb, rgb * 0.65 + pastel * 0.55, catnip_mix * 0.72);
	}

	// Flash overlay (feedback on drop / satisfy / tap)
	if (flash_mix > 0.001) {
		rgb = mix(rgb, flash_color.rgb, clamp(flash_mix, 0.0, 1.0));
	}

	// Silhouette tint (hint ghost / locked anchor preview)
	if (silhouette_mix > 0.001) {
		rgb = mix(rgb, silhouette_color.rgb, clamp(silhouette_mix, 0.0, 1.0));
		a = mix(a, a * silhouette_color.a, clamp(silhouette_mix, 0.0, 1.0));
	}

	COLOR = vec4(rgb, a);
}
