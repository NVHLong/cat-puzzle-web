shader_type canvas_item;

uniform sampler2D pillow_normal : filter_linear;
uniform float use_normal_map = 1.0;
uniform float flip_sign = 1.0;
uniform float rig_rot_rad = 0.0;
uniform float shade_strength : hint_range(0.0, 1.5) = 0.85;
uniform vec4 highlight_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.54, 0.48, 0.66, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.97, 0.90, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.26;
uniform float warm_tint : hint_range(0.0, 1.0) = 0.0;
uniform float catnip_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_mix : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// In Godot 4 canvas_item shaders, COLOR already equals texture(TEXTURE, UV) * vertex modulate!
	vec4 tex = COLOR;
	vec3 rgb = tex.rgb;
	float a = tex.a;

	if (a > 0.01 && use_normal_map > 0.5 && shade_strength > 0.001) {
		vec3 n = texture(pillow_normal, UV).rgb * 2.0 - 1.0;
		// Flip-safe & rotation-safe screen-space normal alignment
		n.x *= flip_sign;
		float cs = cos(rig_rot_rad);
		float sn = sin(rig_rot_rad);
		vec2 rxy = vec2(n.x * cs - n.y * sn, n.x * sn + n.y * cs);
		n = normalize(vec3(rxy.x, rxy.y, max(n.z, 0.05)));

		// Key light from top-left (~10-11 o'clock), matching concept_keyart_iso.jpg
		vec3 key_dir = normalize(vec3(-0.62, -0.72, 0.55));
		float ndl = dot(n, key_dir);

		// Outline preservation: dark comic outline stays thick, warm, and unwashed
		float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
		float outline_guard = smoothstep(0.18, 0.36, lum);

		// Soft matte-satin 3-tone falloff (zero harsh plastic specular)
		float hi_band = smoothstep(0.45, 0.92, ndl) * 0.18 * shade_strength * outline_guard;
		float sh_band = smoothstep(0.28, -0.38, ndl) * 0.30 * shade_strength;

		// Soft inner rim light hugging top-left edge inside the comic outline
		float rim_edge = pow(clamp(1.0 - n.z, 0.0, 1.0), 1.65);
		float rim_dir = smoothstep(0.10, 0.72, ndl);
		float rim = rim_edge * rim_dir * rim_strength * outline_guard;

		// Apply warm cream highlight, mauve-lavender bottom-right shadow, and inner rim
		vec3 shaded = mix(rgb, rgb * shadow_tint.rgb * 1.12, sh_band * mix(0.45, 1.0, outline_guard));
		shaded = mix(shaded, mix(shaded, highlight_color.rgb, 0.62), hi_band);
		shaded += rim_color.rgb * rim * 0.42;
		rgb = clamp(shaded, 0.0, 1.0);
	}

	// Warm sunbeam / sleep tint
	if (warm_tint > 0.001) {
		rgb = mix(rgb, rgb * 0.86 + vec3(1.0, 0.92, 0.70) * 0.24, clamp(warm_tint, 0.0, 1.0));
	}

	// Catnip iridescent rainbow shimmer
	if (catnip_mix > 0.001) {
		float hue = fract(UV.x * 0.6 + UV.y * 0.4 + TIME * 0.85);
		vec3 rainbow = clamp(abs(fract(hue + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
		vec3 pastel = mix(vec3(1.0), rainbow, 0.55);
		rgb = mix(rgb, rgb * 0.65 + pastel * 0.55, catnip_mix * 0.72);
	}

	// Flash overlay
	if (flash_mix > 0.001) {
		rgb = mix(rgb, flash_color.rgb, clamp(flash_mix, 0.0, 1.0));
	}

	COLOR = vec4(rgb, a);
}
