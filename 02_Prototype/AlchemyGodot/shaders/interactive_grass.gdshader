shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert, specular_disabled;

uniform vec3 actor_feet;
uniform vec3 trailing_feet;
uniform float snow_cover : hint_range(0.0, 1.0);
uniform float wind_strength = 1.0;
uniform sampler2D puddle_mask : hint_default_black, filter_linear, repeat_disable;
uniform vec4 puddle_uv;
uniform float puddle_spread = 0.0;
uniform vec4 root_color : source_color = vec4(0.36, 0.39, 0.18, 1.0);
uniform vec4 leaf_color : source_color = vec4(0.57, 0.64, 0.27, 1.0);
uniform vec4 dry_tip : source_color = vec4(0.72, 0.70, 0.37, 1.0);

varying float meadow_tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float tuft_height = length(MODEL_MATRIX[1].xyz);
	float sway = sin(TIME * 2.0 + dot(root.xz, vec2(2.1, 1.4)));
	float flutter = sin(TIME * 3.4 + root.z * 4.6 + UV.x * 2.5);
	vec2 wind = vec2(1.0, 0.45) * (0.085 * sway + 0.032 * flutter) * wind_strength;

	// A short waking trail eases bent blades upright after the feet have passed.
	vec2 trail = trailing_feet.xz - actor_feet.xz;
	float along = clamp(dot(root.xz - actor_feet.xz, trail) / max(dot(trail, trail), 0.00001), 0.0, 1.0);
	vec3 contact = mix(actor_feet, trailing_feet, along);
	vec2 away = root.xz - contact.xz;
	float distance_to_foot = length(away);
	float push = (1.0 - smoothstep(0.045, 0.36, distance_to_foot)) * (1.0 - along * 0.52);
	push *= 1.0 - smoothstep(0.12, 0.35, abs(root.y - contact.y));
	vec2 direction = away / max(0.02, distance_to_foot);
	float tip_weight = UV.y * UV.y;
	VERTEX.xz += (wind + direction * push * 0.82) * tuft_height * tip_weight;
	VERTEX.y -= push * tuft_height * 0.43 * tip_weight;
	if (puddle_spread > 0.0) {
		vec2 uv = (root.xz - puddle_uv.xy) * puddle_uv.zw;
		float depth = textureLod(puddle_mask, uv, 0.0).r;
		float flooded = smoothstep(0.015, 0.13, depth - (1.0 - puddle_spread));
		VERTEX = mix(VERTEX, root, flooded);
	}
	meadow_tint = clamp(0.48 + 0.30 * sin(dot(root.xz, vec2(1.38, 0.72))) + 0.22 * UV.x, 0.0, 1.0);
}

void fragment() {
	// Double-sided paper-thin leaves transmit sunlight through their reverse.
	// Restore the authored upward-biased blade normal on that side.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 tip = mix(leaf_color.rgb, dry_tip.rgb, meadow_tint * 0.62);
	vec3 blade = mix(root_color.rgb, tip, 0.15 + 0.85 * UV.y);
	float dust = smoothstep(0.16, 0.94, snow_cover) * smoothstep(0.12, 0.87, UV.y);
	ALBEDO = mix(blade, vec3(0.73, 0.83, 0.89), dust * 0.92);
	ROUGHNESS = 0.95;
}
