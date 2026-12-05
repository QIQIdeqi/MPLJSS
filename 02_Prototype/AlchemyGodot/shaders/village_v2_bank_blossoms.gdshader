shader_type spatial;
render_mode cull_disabled;

uniform sampler2D paint : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec4 petal_tint : source_color;
uniform vec4 crop_uv;
uniform int species;

void fragment() {
	vec4 ink = texture(paint, crop_uv.xy + UV * crop_uv.zw);
	vec3 pigment = OUTPUT_IS_SRGB ? ink.rgb : sqrt(max(ink.rgb, vec3(0.0)));
	// Keep the source leaves and flowers while removing the brown box rim between stems.
	float leaves = smoothstep(-0.025, 0.025, pigment.g - max(pigment.r * 0.95, pigment.b));
	float petals;
	if (species == 0) {
		petals = smoothstep(0.38, 0.68, min(pigment.r, pigment.g));
	} else if (species == 1) {
		petals = smoothstep(0.02, 0.18, pigment.r - max(pigment.g * 2.25, pigment.b * 1.98));
	} else {
		petals = smoothstep(0.00, 0.10, pigment.b - max(pigment.g * 1.3, pigment.r * 0.91));
	}
	ALPHA = ink.a * max(leaves, petals);
	ALPHA_SCISSOR_THRESHOLD = 0.43;
	float highlight = max(pigment.r, pigment.b);
	vec3 flower_color = petal_tint.rgb * (0.44 + 0.72 * highlight);
	ALBEDO = mix(ink.rgb, flower_color, petals * (species == 0 ? 0.36 : (species == 2 ? 0.63 : 0.92)));
	ROUGHNESS = 0.95;
}
