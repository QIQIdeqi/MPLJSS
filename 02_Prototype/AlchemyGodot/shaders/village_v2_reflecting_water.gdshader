shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D bank_reflection : source_color, filter_linear, repeat_disable;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.82;
uniform bool near_dock = true;
uniform vec4 shallow_color : source_color = vec4(0.27, 0.60, 0.55, 1.0);
uniform vec4 deep_color : source_color = vec4(0.06, 0.26, 0.29, 1.0);
uniform vec4 foam_color : source_color = vec4(0.69, 0.86, 0.75, 1.0);
varying vec2 surface_position;

void vertex() {
	surface_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float flow = UV.x - TIME * 0.36;
	float ripple = sin(flow * 28.0 + sin(UV.y * 31.0) * 2.0);
	float cross_wave = cos(flow * 15.0 - UV.y * 66.0);
	float crest = smoothstep(0.80, 1.32, ripple * 0.70 + cross_wave * 0.46);
	float edge_wave = smoothstep(0.81, 1.0, across + ripple * 0.052) * (0.775 + cross_wave * 0.225);
	vec3 water = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.18, 1.0, across));
	vec3 bed = mix(water, foam_color.rgb, crest * 0.34 + edge_wave * 0.32);
	vec4 reflected = vec4(0.0);
	if (near_dock) {
		vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		vec2 wave = vec2(sin(surface_position.y * 23.0 + TIME * 1.6) + cross_wave * 0.45, ripple);
		uv += wave * vec2(2.0, 1.0) / VIEWPORT_SIZE;
		reflected = texture(bank_reflection, uv);
	}
	// The opaque surface writes the real river depth for the village DOF.
	// Leave the thin wave crests visible over darker timber and foliage.
	float reflected_amount = reflected.a * reflection_strength * (0.91 - 0.48 * crest);
	ALBEDO = bed * (1.0 - reflected_amount);
	EMISSION = water * 0.13 * (1.0 - reflected_amount)
		+ reflected.rgb * vec3(0.77, 0.91, 0.88) * reflected_amount;
	ROUGHNESS = 0.31;
	SPECULAR = 0.60;
}
