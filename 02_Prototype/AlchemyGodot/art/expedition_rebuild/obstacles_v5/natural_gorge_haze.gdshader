shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D silt : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 world_at;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// A fixed illustration on a depth plane, not a solid cliff mesh.
	float fading = 0.5 + 0.5 * sin(world_at.x * 0.75 + sin(world_at.y * 0.77) * 0.72);
	vec3 gravel = texture(silt, world_at / 2.7).rgb;
	vec3 pigment = mix(vec3(0.021,0.037,0.042), vec3(0.048,0.070,0.071), fading);
	ALBEDO = pigment + gravel * vec3(0.070,0.091,0.090);
}
