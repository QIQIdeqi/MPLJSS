shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Lightweight pieces of husk, never a collider or damage source. The phase
// comes from the room's paused encounter clock, not the global TIME builtin.
uniform float opening;
uniform vec2 half_room;
varying float opacity;
varying float hue;
void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec2 span = half_room * 2.0;
	float x = (seed.x - 0.5) * (span.x + 0.45);
	float wave = (opening - 3.82) / 1.21;
	float drift = sin(2.1 * x + wave * 3.0) * 0.055 + (seed.y - 0.5) * 0.17;
	float z = -half_room.y + (wave + drift) * span.y;
	x += 0.11 * cos(seed.w * 6.28 + opening * 6.2);
	float height = 0.04 + seed.z * seed.z * 0.36;
	float spin = seed.w * 6.28 + opening * (6.0 + seed.z * 3.0);
	vec2 blade = mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin))) * VERTEX.xy;
	VERTEX = vec3(x, height, z) + vec3(blade.x, blade.y, -blade.y) * (0.38 + seed.y);
	opacity = smoothstep(-0.15, 0.05, wave) * (1.0 - smoothstep(0.94, 1.19, wave));
	hue = seed.z;
	if (opening > 8.0) {
		// A second cross-draft blows a few flecks past the door as it opens.
		float gust = clamp((opening - 8.39) / 0.58, 0.0, 1.0);
		float across = (0.52 - gust) * 10.0 + (seed.x - 0.5) * 5.35;
		float lift = seed.y * 1.78 + 0.25 * sin(seed.x * 12.0 + opening * 10.0);
		blade = vec2(VERTEX.x - x, VERTEX.y - height);
		VERTEX = vec3(across, lift, -half_room.y + 1.37 + seed.z * 0.34)
				+ vec3(blade.x, blade.y, 0.0);
		opacity = (1.0 - step(0.19, seed.w)) * sin(gust * 3.14159) * 0.81;
	}
}
void fragment() {
	vec2 leaf = abs(UV - vec2(0.5));
	ALPHA = (1.0 - smoothstep(0.40, 0.54, leaf.x + leaf.y)) * opacity;
	ALBEDO = mix(vec3(1.0,0.32,0.025),vec3(1.0,0.93,0.41),hue) * 1.55;
}
