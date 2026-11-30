uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform int atlas_frame = 0;
uniform float age = 0.0;
uniform float strength = 1.0;
uniform vec4 accent : source_color = vec4(0.74, 0.93, 0.21, 1.0);
uniform bool branch_palette = false;

float cell_seed(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 137.356);
}

vec4 acid_pool(vec2 uv) {
	// Nearest-neighbour cells preserve the scale of the original 97-pixel-wide pool.
	vec2 p = (floor(uv * 96.0) + 0.5) / 48.0 - 1.0;
	float r = length(p);
	if (r > 1.0 || length(uv * 2.0 - 1.0) > 1.0) {
		return vec4(0.0);
	}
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
	float bank = 0.959 + 0.014 * sin(7.0 * direction) + 0.008 * sin(15.0 * direction);
	float flecks = sin(5.0 * direction + sin(10.0 * direction + age * 0.5)) + 0.52 * cos(13.0 * direction);
	float lip = 1.0 - step(0.014 + 0.010 * step(0.96, flecks), abs(r - bank));
	vec3 rim = accent.rgb * (0.15 + 0.22 * step(0.38, flecks) + 0.58 * step(0.96, flecks));
	color = mix(color, rim, lip);
	float outline = step(bank + 0.021, r);
	color = mix(color, accent.rgb * 0.025, outline);
	return vec4(color, strength * mix(0.68 + 0.21 * clamp(luma * wet_patch + lip, 0.0, 1.0), 0.73, outline));
}
