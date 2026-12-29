uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform int atlas_frame = 0;
uniform float age = 0.0;
uniform float strength = 1.0;
uniform vec4 accent : source_color = vec4(0.74, 0.93, 0.21, 1.0);
uniform bool branch_palette = false;
uniform bool mist = false;
uniform bool hollow = false;
uniform float lane = 0.0; // half-length of the straight part, in radii
uniform float boil = 0.0;

float cell_seed(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 137.356);
}

// Original mist film, with its PixelFX plume animated separately above ground.
vec4 vapour_film(vec2 p, float r) {
	vec2 flow_uv = p;
	if (lane > 0.0) { flow_uv.x = sin(p.x * 1.2); }
	float angle = atan(flow_uv.y, flow_uv.x + 0.0001);
	float bank = 0.94 + 0.06 * sin(angle * 5.0 + sin(angle * 9.0) + age * 0.6);
	float border = 1.0 - smoothstep(bank - 0.13, bank, r);
	vec2 drift = p + vec2(sin(p.y * 3.0 + age), cos(p.x * 3.1 - age)) * 0.1;
	if (lane > 0.0) { drift *= vec2(0.22,0.46); }
	float flow = sin(drift.x * 10.0 + drift.y * 5.0 + age * 1.8) * sin(drift.y * 8.0 - drift.x * 4.0 - age);
	float clouds = smoothstep(-0.35, 0.82, flow + cell_seed(floor(p * 44.0)) * 0.18);
	float opacity = (1.0 - smoothstep(0.0, 0.80, r)) * 0.24 + clouds * border * 0.43;
	vec2 tile = vec2(float(atlas_frame % 8), float(atlas_frame / 8));
	vec2 texel = floor(vec2(109.0,70.0) + flow_uv * vec2(81.0,54.0)) + 0.5;
	vec4 art = texture(atlas, (tile * vec2(248.0,152.0) + texel) / vec2(textureSize(atlas, 0)));
	vec3 color = mix(vec3(0.065,0.36,0.46),vec3(0.57,0.96,1.0),clouds);
	float wisps = art.a * (lane > 0.0 ? 0.33 : 0.62);
	color = mix(color, art.rgb, wisps);
	return vec4(color, strength * max(wisps, opacity) * border);
}

vec4 acid_pool(vec2 uv) {
	// Nearest-neighbour cells preserve the scale of the original 97-pixel-wide pool.
	vec2 plane = (uv * 2.0 - 1.0) * vec2(1.0 + lane, 1.0);
	vec2 p = (floor(plane * 48.0) + 0.5) / 48.0;
	float r = length(vec2(max(0.0,abs(p.x) - lane),p.y));
	if (r > 1.0 || (hollow && r < 0.61)) {
		return vec4(0.0);
	}
	if (mist) { return vapour_film(p, r); }
	// Sample small, nearly native-size patches of the original 10-pixel-high
	// liquid bed. Each patch has a different position and animation phase.
	vec2 grid = p * 2.35 + vec2(0.24, 0.63);
	vec2 cell = floor(grid);
	float seed = cell_seed(cell);
	float other = cell_seed(cell + vec2(3.4, 1.7));
	vec2 patch = fract(grid) - 0.5 - 0.27 * (vec2(seed, other) - 0.5);
	float angle = (other - 0.5) * 2.4;
	patch = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * patch;
	vec2 source_pixel = vec2(mix(40.0, 100.0, seed), 70.0) + patch * vec2(22.0, 20.0);
	float wet_patch = 1.0 - smoothstep(0.65, 1.0, length(patch * vec2(2.2, 5.0)));
	int current_frame = (atlas_frame + int(floor(seed * 24.0))) % 24;
	vec2 tile = vec2(float(current_frame % 8), float(current_frame / 8));
	vec2 coord = (tile * vec2(140.0, 100.0) + floor(source_pixel) + 0.5) / vec2(textureSize(atlas, 0));
	vec4 wet = texture(atlas, coord);
	float luma = dot(wet.rgb, vec3(0.22, 0.70, 0.08));
	vec3 color = branch_palette ? accent.rgb * luma * 1.3 : wet.rgb;
	float depth = sin(p.x * 4.8 + p.y * 2.6 + sin(p.y * 5.4)) + 0.58 * sin(p.y * 6.2 - p.x * 2.7 + age * 0.34);
	vec3 film = accent.rgb * (0.036 + 0.029 * step(-0.30, depth) + 0.023 * step(0.85, depth));
	color = mix(film, max(color, film * 0.56), wet_patch * wet.a);

	float direction = atan(p.y, p.x + 0.0001);
	float bank = 0.94 + 0.036 * sin(direction * 5.0) + 0.022 * sin(direction * 13.0 + depth);
	float film_alpha = 0.42 + 0.29 * wet.a * wet_patch + 0.14 * smoothstep(-0.4, 0.8, depth);
	if (boil > 0.0) {
		vec2 bubbles = p * 4.8;
		float phase = fract(age * 2.4 + cell_seed(floor(bubbles)));
		vec2 center = fract(bubbles) - 0.5 + 0.33 * (vec2(seed, other) - 0.5);
		float edge = length(center) - 0.31 * sqrt(phase);
		float foam = (1.0 - smoothstep(0.02,0.09,abs(edge))) * (1.0 - smoothstep(0.7,1.0,phase));
		float crest = (1.0 - smoothstep(-0.15,0.12,center.y)) * foam;
		color += (vec3(0.05,0.16,0.025) + vec3(0.32,0.85,0.19) * foam + vec3(0.45,0.39,0.41) * crest) * boil;
		film_alpha += foam * 0.16 * boil;
	}
	return vec4(color, strength * film_alpha * (1.0 - smoothstep(bank - 0.10, bank, r)));
}
