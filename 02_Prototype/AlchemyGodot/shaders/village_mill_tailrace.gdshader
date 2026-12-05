shader_type spatial;
render_mode cull_disabled;

uniform vec4 water : source_color = vec4(0.22, 0.57, 0.53, 1.0);
uniform vec4 foam : source_color = vec4(0.88, 0.96, 0.83, 1.0);

void fragment() {
	vec2 pixel = floor(UV * vec2(26.0, 100.0)) / vec2(26.0, 100.0);
	float travel = pixel.y - TIME * 0.49;
	float ripples = sin(travel * 32.0 + 2.2 * sin(pixel.x * 11.0 + travel * 7.0));
	float breaks = sin(pixel.x * 25.0 - travel * 8.0) * 0.48 + ripples;
	// Past the stone lip the white streaks break apart over the real river.
	if (pixel.y > 1.24 && breaks < mix(-1.48, 1.48, smoothstep(1.24, 1.38, pixel.y))) {
		discard;
	}
	float impact = max(1.0 - smoothstep(0.11, 0.39, pixel.y), smoothstep(1.08, 1.30, pixel.y));
	float white = smoothstep(0.79 - impact * 0.45, 1.18 - impact * 0.50, breaks);
	float edges = smoothstep(0.79, 1.0, abs(2.0 * pixel.x - 1.0));
	ALBEDO = mix(water.rgb, foam.rgb, max(white, edges * 0.37 + impact * 0.16));
	ROUGHNESS = 0.32;
	SPECULAR = 0.48;
}
