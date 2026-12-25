shader_type canvas_item;
render_mode unshaded;

// Recolour the pink fabric only. Preserve the original inky contours and seams.
uniform vec4 dye : source_color = vec4(0.62, 0.50, 0.83, 1.0);

void fragment() {
	vec4 cloth = texture(TEXTURE, UV);
	float luma = dot(cloth.rgb, vec3(0.27, 0.59, 0.14));
	vec3 dyed = dye.rgb + (luma - 0.72) * 0.94;
	COLOR = vec4(mix(cloth.rgb, dyed, smoothstep(0.28, 0.52, luma)), cloth.a);
}
