shader_type spatial;
global uniform vec4 hd2d_weather;

uniform sampler2D wood_grain : repeat_enable, filter_linear_mipmap;
uniform vec4 oak : source_color = vec4(0.58, 0.40, 0.26, 1.0);
uniform float water_height = -0.13;
varying float world_height;

void vertex() {
	world_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	// Keep the grain quieter than the board seams and the natural variation between boards.
	float fiber = dot(texture(wood_grain, UV).rgb, vec3(0.30, 0.59, 0.11));
	float grain_value = mix(0.62, 1.19, smoothstep(0.27, 0.59, fiber));
	float dry = smoothstep(water_height, water_height + 0.07, world_height) * (1.0 - hd2d_weather.z);
	vec3 timber = oak.rgb * COLOR.rgb * grain_value;
	ALBEDO = timber * mix(vec3(0.58, 0.63, 0.67), vec3(1.0), dry);
	ROUGHNESS = mix(0.55, 0.89, dry);
	SPECULAR = 0.23;
}
