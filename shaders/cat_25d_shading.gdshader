shader_type canvas_item;

// Vertex jelly wobble (bottom-anchored inside current frame UV)
uniform float jelly_strength : hint_range(0.0, 1.5) = 0.0;
uniform float jelly_speed : hint_range(0.5, 25.0) = 12.0;
uniform float jelly_phase : hint_range(0.0, 6.283185) = 0.0;

// Current AtlasTexture frame UV bounds: (u0, v0, uw, vh)
uniform vec4 frame_uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
// Direction TOWARD top-left screen light, transformed into sprite-local UV space
uniform vec2 light_dir_local = vec2(-0.60, -0.80);

// Skin Recolor (1-pass, default OFF — zero HSV conversion when disabled)
uniform bool recolor_enabled = false;
uniform int recolor_mode = 1; // 0 = Hue Shift, 1 = Luminance-preserving Tint
uniform float hue_shift : hint_range(-0.5, 0.5) = 0.0;
uniform float sat_mult : hint_range(0.0, 2.0) = 1.0;
uniform float val_mult : hint_range(0.5, 2.0) = 1.0;
uniform vec3 tint_color : source_color = vec3(1.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.0;
uniform float outline_val_cutoff : hint_range(0.0, 0.6) = 0.26;
uniform float keep_white_min_val : hint_range(0.5, 1.0) = 0.85;
uniform float keep_white_max_sat : hint_range(0.0, 0.4) = 0.13;
uniform bool use_target_hue_mask = false;
uniform float target_hue : hint_range(0.0, 1.0) = 0.08;
uniform float target_hue_range : hint_range(0.01, 0.3) = 0.09;
uniform float target_hue_feather : hint_range(0.005, 0.1) = 0.03;
uniform float target_sat_min : hint_range(0.0, 0.8) = 0.15;
uniform bool protect_enabled = false;
uniform float protect_hue : hint_range(0.0, 1.0) = 0.96;
uniform float protect_hue_range : hint_range(0.01, 0.25) = 0.08;
uniform float protect_sat_min : hint_range(0.0, 0.8) = 0.18;

// 2.5D keyart_splash.webp soft shading controls (all color uniforms use : source_color)
uniform float shading_strength : hint_range(0.0, 2.0) = 0.85;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.45;
uniform vec4 rim_color : source_color = vec4(1.0, 0.965, 0.910, 1.0);    // #FFF6E8 warm cream
uniform vec4 shade_tint : source_color = vec4(0.557, 0.459, 0.600, 1.0); // #8E7599 soft lavender-plum

// Catnip dreamy pastel bliss
uniform float catnip_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 catnip_mint : source_color = vec4(0.48, 0.98, 0.78, 1.0);
uniform vec4 catnip_pink : source_color = vec4(1.0, 0.70, 0.88, 1.0);

// Sunbeam / sleep warmth & feedback overlays
uniform vec4 warm_tint_color : source_color = vec4(1.0, 0.94, 0.74, 1.0);
uniform float warm_tint_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 silhouette_color : source_color = vec4(0.45, 0.35, 0.75, 0.65);
uniform float silhouette_mix : hint_range(0.0, 1.0) = 0.0;

vec2 clamp_in_frame(vec2 uv, vec2 px_size) {
	vec2 half_px = px_size * 0.5;
	vec2 uv_min = frame_uv_rect.xy + half_px;
	vec2 uv_max = frame_uv_rect.xy + frame_uv_rect.zw - half_px;
	return clamp(uv, uv_min, max(uv_min, uv_max));
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

float hue_dist(float h1, float h2) {
	float d = abs(h1 - h2);
	return min(d, 1.0 - d);
}

vec3 apply_recolor(vec3 rgb) {
	if (!recolor_enabled) {
		return rgb;
	}
	vec3 hsv = rgb2hsv(rgb);

	// 1) Protect dark comic outlines
	float out_e0 = max(0.0, outline_val_cutoff - 0.04);
	float out_e1 = max(out_e0 + 0.001, outline_val_cutoff + 0.04);
	float mask = smoothstep(out_e0, out_e1, hsv.z);

	// 2) Protect bright desaturated white areas (sclera / white fur / speculars)
	float kw_v0 = max(0.0, keep_white_min_val - 0.05);
	float kw_v1 = max(kw_v0 + 0.001, keep_white_min_val + 0.02);
	float kw_s0 = max(0.0, keep_white_max_sat - 0.03);
	float kw_s1 = max(kw_s0 + 0.001, keep_white_max_sat + 0.03);
	float is_white = smoothstep(kw_v0, kw_v1, hsv.z) * (1.0 - smoothstep(kw_s0, kw_s1, hsv.y));
	mask *= (1.0 - is_white);

	// 3) Optional target hue isolation mask
	if (use_target_hue_mask) {
		float hd = hue_dist(hsv.x, target_hue);
		float f = min(target_hue_feather, max(0.001, target_hue_range - 0.001));
		float h_e0 = max(0.0, target_hue_range - f);
		float h_e1 = max(h_e0 + 0.001, target_hue_range + f);
		float h_mask = 1.0 - smoothstep(h_e0, h_e1, hd);
		float s_e0 = max(0.0, target_sat_min - 0.04);
		float s_e1 = max(s_e0 + 0.001, target_sat_min + 0.04);
		float s_mask = smoothstep(s_e0, s_e1, hsv.y);
		mask *= h_mask * s_mask;
	}

	// 4) Optional protected hue exclusion mask (e.g. pink nose/ears or eyes)
	if (protect_enabled) {
		float pd = hue_dist(hsv.x, protect_hue);
		float pf = min(0.025, max(0.001, protect_hue_range - 0.001));
		float p_e0 = max(0.0, protect_hue_range - pf);
		float p_e1 = max(p_e0 + 0.001, protect_hue_range + pf);
		float p_h = 1.0 - smoothstep(p_e0, p_e1, pd);
		float ps_e0 = max(0.0, protect_sat_min - 0.04);
		float ps_e1 = max(ps_e0 + 0.001, protect_sat_min + 0.04);
		float p_s = smoothstep(ps_e0, ps_e1, hsv.y);
		mask *= (1.0 - p_h * p_s);
	}

	vec3 recolored = rgb;
	if (recolor_mode == 0) {
		vec3 shifted = vec3(
			fract(hsv.x + hue_shift + 1.0),
			clamp(hsv.y * sat_mult, 0.0, 1.0),
			clamp(hsv.z * val_mult, 0.0, 1.0)
		);
		recolored = hsv2rgb(shifted);
	} else {
		vec3 t_hsv = rgb2hsv(tint_color);
		float new_s = clamp(mix(hsv.y, t_hsv.y, 0.72) * sat_mult, 0.0, 1.0);
		float new_v = clamp(hsv.z * val_mult, 0.0, 1.0);
		vec3 tinted = hsv2rgb(vec3(t_hsv.x, new_s, new_v));
		recolored = mix(rgb, tinted, clamp(tint_strength, 0.0, 1.0));
	}

	return mix(rgb, recolored, clamp(mask, 0.0, 1.0));
}

void vertex() {
	float local_v = (UV.y - frame_uv_rect.y) / max(frame_uv_rect.w, 0.0001);
	float top_weight = clamp(1.0 - local_v, 0.0, 1.0);
	float t = TIME * jelly_speed + jelly_phase;
	VERTEX.x += sin(t) * 8.0 * jelly_strength * top_weight;
	VERTEX.y += cos(t * 1.5) * 3.5 * jelly_strength * top_weight;
}

void fragment() {
	// Godot 4 canvas_item: COLOR is already straight-alpha texture(TEXTURE, UV) * vertex modulate!
	vec4 tex = COLOR;
	vec3 rgb = tex.rgb;
	float a = tex.a;
	vec2 px = TEXTURE_PIXEL_SIZE;

	if (a > 0.04) {
		// Apply skin recolor BEFORE 2.5D shading so rim light & underside tint wrap the new fur naturally
		rgb = apply_recolor(rgb);

		vec2 ldir = normalize(light_dir_local);
		vec2 lperp = vec2(-ldir.y, ldir.x);
		float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
		// Guard dark comic outlines so they stay crisp and never turn milky/jagged
		float outline_guard = smoothstep(0.11, 0.25, lum);

		// 1) Inner Top Rim Highlight (detects contour facing top-left light, clamped to frame_uv_rect)
		if (rim_strength > 0.001) {
			vec2 step_near = ldir * px * 2.2;
			vec2 step_far = ldir * px * 4.2;
			vec2 spread = lperp * px * 1.6;

			float a_out1 = texture(TEXTURE, clamp_in_frame(UV + step_near, px)).a;
			float a_out2 = texture(TEXTURE, clamp_in_frame(UV + step_far, px)).a;
			float a_out3 = texture(TEXTURE, clamp_in_frame(UV + step_far + spread, px)).a;
			float a_out4 = texture(TEXTURE, clamp_in_frame(UV + step_far - spread, px)).a;
			float avg_out = a_out1 * 0.34 + a_out2 * 0.28 + (a_out3 + a_out4) * 0.19;

			// Smooth inner band right inside the top-left contour
			float inner_rim = smoothstep(0.06, 0.62, a - avg_out) * outline_guard;
			rgb = mix(rgb, rim_color.rgb, inner_rim * rim_strength * 0.42);
		}

		// 2) Soft Belly / Underside Tint (subtle 10-15% warm mauve mix, NEVER dark multiply or pow)
		if (shading_strength > 0.001) {
			vec2 local_uv = (UV - frame_uv_rect.xy) / max(frame_uv_rect.zw, vec2(0.0001));
			vec2 centered = (local_uv - vec2(0.5)) * 2.0;
			float underside = smoothstep(-0.08, 0.98, dot(centered, -ldir));
			float belly_mix = underside * shading_strength * 0.14 * mix(0.30, 1.0, outline_guard);
			rgb = mix(rgb, shade_tint.rgb, clamp(belly_mix, 0.0, 0.24));
		}

		// 3) Catnip dreamy overlay (+10% saturation + animated mint/pastel-pink rim aura)
		if (catnip_mix > 0.001) {
			vec2 local_uv_c = (UV - frame_uv_rect.xy) / max(frame_uv_rect.zw, vec2(0.0001));
			rgb = mix(vec3(lum), rgb, 1.0 + 0.12 * catnip_mix);
			vec2 px2 = px * 2.5;
			float a_min = min(
				min(texture(TEXTURE, clamp_in_frame(UV + vec2(px2.x, 0.0), px)).a, texture(TEXTURE, clamp_in_frame(UV - vec2(px2.x, 0.0), px)).a),
				min(texture(TEXTURE, clamp_in_frame(UV + vec2(0.0, px2.y), px)).a, texture(TEXTURE, clamp_in_frame(UV - vec2(0.0, px2.y), px)).a)
			);
			float outer_ring = clamp(a - a_min, 0.0, 1.0);
			float wave = 0.5 + 0.5 * sin(TIME * 2.0 + local_uv_c.x * 4.5 + local_uv_c.y * 3.0);
			vec3 aura = mix(catnip_mint.rgb, catnip_pink.rgb, wave);
			rgb = mix(rgb, aura, outer_ring * catnip_mix * 0.52);
		}
	}

	// Soft warm sunbeam / sleep glow
	if (warm_tint_mix > 0.001) {
		rgb = mix(rgb, rgb * 0.94 + warm_tint_color.rgb * 0.12, clamp(warm_tint_mix, 0.0, 1.0));
	}

	// Feedback flash
	if (flash_mix > 0.001) {
		rgb = mix(rgb, flash_color.rgb, clamp(flash_mix, 0.0, 1.0));
	}

	// Hint ghost silhouette
	if (silhouette_mix > 0.001) {
		rgb = mix(rgb, silhouette_color.rgb, clamp(silhouette_mix, 0.0, 1.0));
		a = mix(a, a * silhouette_color.a, clamp(silhouette_mix, 0.0, 1.0));
	}

	COLOR = vec4(clamp(rgb, 0.0, 1.0), a);
}
