shader_type canvas_item;

// Cool plum-lavender cast shadow matching keyart_splash.webp (NEVER black/grey)
uniform vec4 shadow_color : source_color = vec4(0.420, 0.337, 0.490, 1.0);
uniform float shadow_alpha : hint_range(0.0, 1.0) = 0.28;
uniform float feather_px : hint_range(0.0, 8.0) = 3.0;

// Current AtlasTexture frame UV bounds: (u0, v0, uw, vh) to prevent sampling neighbor frames
uniform vec4 frame_uv_rect = vec4(0.0, 0.0, 1.0, 1.0);

vec2 clamp_in_frame(vec2 uv, vec2 px_size) {
	vec2 half_px = px_size * 0.5;
	vec2 uv_min = frame_uv_rect.xy + half_px;
	vec2 uv_max = frame_uv_rect.xy + frame_uv_rect.zw - half_px;
	return clamp(uv, uv_min, max(uv_min, uv_max));
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 r = px * feather_px;
	vec2 d = r * 0.70710678;

	// Lightweight 9-tap soft silhouette blur (WebGL2 Compatibility friendly)
	float a = texture(TEXTURE, clamp_in_frame(UV, px)).a * 0.24;
	a += texture(TEXTURE, clamp_in_frame(UV + vec2(r.x, 0.0), px)).a * 0.12;
	a += texture(TEXTURE, clamp_in_frame(UV - vec2(r.x, 0.0), px)).a * 0.12;
	a += texture(TEXTURE, clamp_in_frame(UV + vec2(0.0, r.y), px)).a * 0.12;
	a += texture(TEXTURE, clamp_in_frame(UV - vec2(0.0, r.y), px)).a * 0.12;
	a += texture(TEXTURE, clamp_in_frame(UV + vec2(d.x, d.y), px)).a * 0.07;
	a += texture(TEXTURE, clamp_in_frame(UV + vec2(-d.x, d.y), px)).a * 0.07;
	a += texture(TEXTURE, clamp_in_frame(UV + vec2(d.x, -d.y), px)).a * 0.07;
	a += texture(TEXTURE, clamp_in_frame(UV + vec2(-d.x, -d.y), px)).a * 0.07;

	// Semi-crisp soft edge matching keyart_splash.webp
	float soft_a = smoothstep(0.04, 0.88, a);
	COLOR = vec4(shadow_color.rgb, clamp(soft_a * shadow_alpha, 0.0, 1.0));
}
