shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform sampler2D scene_reflection : source_color, filter_linear, repeat_disable;
uniform bool reflection_enabled = false;
uniform float wetness;
uniform float rain_amount;
uniform float clock;
// XZ of each footfall, followed by its simulation time in seconds.
uniform vec3 latest_step = vec3(0.0, 0.0, -100.0);
uniform vec3 older_step = vec3(0.0, 0.0, -100.0);
varying vec2 ground_point;

void vertex() {
	ground_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

vec2 step_wave(vec3 event) {
	float age = clock - event.z;
	vec2 direction = ground_point - event.xy;
	float distance_to_foot = length(direction);
	float radius = age * 0.68;
	float spread = max(0.02, fwidth(distance_to_foot) * 1.7);
	float crest = 1.0 - smoothstep(0.0, spread, abs(distance_to_foot - radius));
	crest += 0.48 * (1.0 - smoothstep(0.0, spread, abs(distance_to_foot - radius + 0.085)));
	return direction / max(0.005, distance_to_foot) * crest
		* (1.0 - smoothstep(0.18, 0.86, age)) * smoothstep(0.0, 0.045, age);
}

void fragment() {
	float edge = length(UV);
	float feather = 1.0 - smoothstep(0.72, 1.0, edge);
	// Rain dimples have a different origin from the larger footfall rings.
	vec2 grid = ground_point * 2.9;
	vec2 cell = floor(grid);
	float noise = fract(sin(dot(cell, vec2(24.17, 79.21))) * 4375.38);
	vec2 offset = (vec2(noise, fract(noise * 11.73)) - 0.5) * 0.28;
	vec2 drop = fract(grid) - 0.5 - offset;
	float t = fract(clock * (0.76 + 0.28 * noise) + noise);
	float drip = (1.0 - smoothstep(0.012, max(0.055, fwidth(length(drop)) * 1.3),
		abs(length(drop) - t * 0.37))) * (1.0 - t) * rain_amount;
	vec2 wake = step_wave(latest_step) + step_wave(older_step);
	vec2 flow = 0.38 * vec2(sin(ground_point.y * 15.0 + clock * 2.0),
		cos(ground_point.x * 9.0 - clock));
	vec2 distortion = (flow + 3.0 * wake + 1.4 * drip * drop) / VIEWPORT_SIZE;
	vec2 uv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + distortion, vec2(0.002), vec2(0.998));
	vec3 reflection = vec3(0.30, 0.39, 0.39);
	if (reflection_enabled) {
		reflection = texture(scene_reflection, uv).rgb;
	}
	// Shallow water reveals more soil when seen from above. At grazing angles
	// reflected scenery is stronger, including the silhouettes on the far bank.
	vec3 eye = normalize(CAMERA_POSITION_WORLD - vec3(ground_point.x, NODE_POSITION_WORLD.y, ground_point.y));
	float grazing = pow(1.0 - clamp(eye.y, 0.0, 1.0), 2.0);
	ALBEDO = reflection * mix(vec3(0.46, 0.53, 0.52), vec3(0.78, 0.88, 0.91), grazing)
		+ (0.24 * length(wake) + 0.09 * drip) * (0.20 + reflection);
	ALPHA = feather * smoothstep(0.0, 0.14, wetness) * (0.43 + 0.25 * grazing + 0.14 * length(wake));
}
