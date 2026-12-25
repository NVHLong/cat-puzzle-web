shader_type canvas_item;

uniform float rect_h = 900.0;
uniform float top_feather_px = 0.0;
uniform float bottom_feather_px = 0.0;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	vec4 col = texture(TEXTURE, UV) * COLOR;
	float a = 1.0;
	if (top_feather_px > 0.5) {
		a *= smoothstep(0.0, top_feather_px, v_local_y);
	}
	if (bottom_feather_px > 0.5) {
		a *= smoothstep(0.0, bottom_feather_px, rect_h - v_local_y);
	}
	col.a *= a;
	COLOR = col;
}
