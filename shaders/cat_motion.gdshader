shader_type canvas_item;

uniform float jelly_strength : hint_range(0.0, 1.5) = 0.0;
uniform float jelly_speed : hint_range(0.5, 25.0) = 12.0;
uniform float jelly_phase : hint_range(0.0, 6.283185) = 0.0;

// Gentle 2.5D edge-only block shading (zero darkening on solid interior pixels!)
uniform float shading_strength : hint_range(0.0, 1.0) = 0.25;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.28;
uniform vec4 rim_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.68, 0.61, 0.78, 1.0);

// Catnip dreamy pastel bliss
uniform float catnip_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 catnip_mint : source_color = vec4(0.48, 0.98, 0.78, 1.0);
uniform vec4 catnip_pink : source_color = vec4(1.0, 0.70, 0.88, 1.0);

// Warm sunbeam / sleep tint & feedback flashes
uniform vec4 tint_color : source_color = vec4(1.0, 0.94, 0.74, 1.0);
uniform float tint_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 silhouette_color : source_color = vec4(0.45, 0.35, 0.75, 0.65);
uniform float silhouette_mix : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	float top_weight = clamp(1.0 - UV.y, 0.0, 1.0);
	float t = TIME * jelly_speed + jelly_phase;
	float wobble_x = sin(t) * 8.0 * jelly_strength * top_weight;
	float wobble_y = cos(t * 1.5) * 3.5 * jelly_strength * top_weight;
	VERTEX.x += wobble_x;
	VERTEX.y += wobble_y;
}

void fragment() {
	// In Godot 4 canvas_item shaders, COLOR already equals texture(TEXTURE, UV) * vertex modulate!
	vec4 tex = COLOR;
	vec3 rgb = tex.rgb;
	float a = tex.a;

	// Edge-only 2.5D top-left rim (+5..8%) and bottom-right soft mauve shade (-5..8%)
	// Interior pixels (where both TL & BR neighbors are opaque) stay 100% untouched!
	if (a > 0.05 && (shading_strength > 0.001 || rim_strength > 0.001 || catnip_mix > 0.001)) {
		vec2 px = TEXTURE_PIXEL_SIZE * 2.2;
		float a_tl = texture(TEXTURE, UV - px).a;
		float a_br = texture(TEXTURE, UV + px).a;
		float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
		float outline_guard = smoothstep(0.18, 0.36, lum);

		// Top-left rim light (only on 1-2px outer TL contour)
		float tl_edge = clamp(a - a_tl, 0.0, 1.0) * outline_guard;
		rgb = mix(rgb, rim_color.rgb, tl_edge * rim_strength * 0.28);

		// Bottom-right soft warm-purple edge shade (uses mix, NEVER dark multiply or pow!)
		float br_edge = clamp(a - a_br, 0.0, 1.0) * outline_guard;
		rgb = mix(rgb, shade_tint.rgb, br_edge * shading_strength * 0.26);

		// Catnip dreamy overlay: +10% saturation + soft mint/pastel-pink rim aura
		if (catnip_mix > 0.001) {
			rgb = mix(vec3(lum), rgb, 1.0 + 0.12 * catnip_mix);
			float outer_ring = clamp(max(a - a_tl, a - a_br), 0.0, 1.0);
			float wave = 0.5 + 0.5 * sin(TIME * 2.0 + UV.x * 4.5 + UV.y * 3.0);
			vec3 aura = mix(catnip_mint.rgb, catnip_pink.rgb, wave);
			rgb = mix(rgb, aura, outer_ring * catnip_mix * 0.52);
		}
	}

	// Soft warm lighting tint (SLEEP / sunbeam)
	if (tint_mix > 0.001) {
		rgb = mix(rgb, rgb * 0.90 + tint_color.rgb * 0.16, clamp(tint_mix, 0.0, 1.0));
	}

	// Flash overlay
	if (flash_mix > 0.001) {
		rgb = mix(rgb, flash_color.rgb, clamp(flash_mix, 0.0, 1.0));
	}

	// Silhouette tint (hint ghost)
	if (silhouette_mix > 0.001) {
		rgb = mix(rgb, silhouette_color.rgb, clamp(silhouette_mix, 0.0, 1.0));
		a = mix(a, a * silhouette_color.a, clamp(silhouette_mix, 0.0, 1.0));
	}

	COLOR = vec4(clamp(rgb, 0.0, 1.0), a);
}
