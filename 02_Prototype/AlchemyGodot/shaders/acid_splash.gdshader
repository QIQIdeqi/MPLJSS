shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color;
varying float tip;

void vertex() {
	tip = smoothstep(0.13, 0.93, VERTEX.y);
}

void fragment() {
	vec3 normal = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	float rim = pow(1.0 - abs(dot(normal, VIEW)), 2.7);
	float glint = smoothstep(0.48, 0.92, dot(normal, normalize(vec3(-0.45, 0.68, 0.58))));
	float edge = max(0.80 * rim, tip * (0.37 + 0.63 * glint));
	vec3 bright = mix(tint.rgb, vec3(1.0, 1.0, 0.83), 0.41);
	ALBEDO = mix(tint.rgb * 0.42, tint.rgb, tip);
	ROUGHNESS = 0.24;
	SPECULAR = 0.54;
	EMISSION = tint.rgb * (0.22 + 0.42 * tip) + bright * (1.75 * edge + 0.68 * glint);
}
