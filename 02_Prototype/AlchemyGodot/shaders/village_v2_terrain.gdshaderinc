uniform sampler2D ground_tile : source_color, repeat_enable, filter_nearest_mipmap_anisotropic;
uniform float tiles_per_unit = 0.4;
uniform float snow_retention = 0.9;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
varying vec2 ground_xz;

float patch_seed(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float patch_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 weight = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(patch_seed(cell), patch_seed(cell + vec2(1.0, 0.0)), weight.x),
		mix(patch_seed(cell + vec2(0.0, 1.0)), patch_seed(cell + vec2(1.0)), weight.x), weight.y);
}

void vertex() {
	ground_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = ground_xz * tiles_per_unit;
	float patch = patch_noise(ground_xz * 0.72 + vec2(9.2, 17.6));
	vec3 base = texture(ground_tile, uv).rgb;
	// Irregular islands switch between two orientations of the same painted tile.
	vec3 alternate = texture(ground_tile, vec2(-uv.y, uv.x) * 0.83 + vec2(0.31, 0.63)).rgb;
	base = mix(base, alternate, smoothstep(0.39, 0.61, patch)) * mix(0.87, 1.10, patch);

	float relief = clamp(sqrt(dot(base, vec3(0.2126, 0.7152, 0.0722))), 0.0, 1.0);
	float drift = patch_noise(ground_xz * 1.85 + vec2(27.4, 8.1));
	float deposition = 0.10 + 0.65 * drift + relief * 0.45;
	float snow = smoothstep(-0.09, 0.12, snow_cover * snow_retention - deposition)
		* smoothstep(0.0, 0.18, snow_cover) * 0.92;
	vec3 frost = mix(vec3(0.64, 0.74, 0.79), vec3(0.92, 0.96, 0.98), relief * 0.85 + drift * 0.15);
	ALBEDO = mix(base, frost, snow);
	ROUGHNESS = mix(0.94, 0.81, snow);
	SPECULAR = 0.25;

	// Height from the painted grain gives raking light a shallow local response.
	vec3 du = dFdx(VERTEX);
	vec3 dv = dFdy(VERTEX);
	vec3 across = cross(dv, NORMAL);
	vec3 along = cross(NORMAL, du);
	float det = dot(du, across);
	float bump = relief * mix(0.012, 0.003, snow);
	vec3 gradient = across * dFdx(bump) + along * dFdy(bump);
	NORMAL = normalize(NORMAL - gradient * sign(det) / max(abs(det), 0.0000001));
#ifdef TERRAIN_FRINGE
	ALPHA = COLOR.a;
#endif
}
