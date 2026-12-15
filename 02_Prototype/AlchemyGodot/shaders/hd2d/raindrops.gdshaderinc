// World-space splash cycles shared by the village stream and streamed fords.
// x is rain intensity, y decorative quality, z cloud cover, w outdoor visibility.
global uniform vec4 hd2d_air;

float rain_splashes(vec2 point) {
	if (hd2d_air.x <= 0.0 || hd2d_air.y < .45) {
		return 0.0;
	}
	vec2 q = point * 2.96;
	vec2 cell = floor(q);
	vec3 seed = fract(cell.xyx * vec3(.1321,.113,.0973));
	seed += dot(seed, seed.yzx + 33.33);
	seed = fract((seed.xxy + seed.yzz) * seed.zyx);
	vec2 d = fract(q) - .5 + (seed.xz - .5) * .34;
	float t = fract(hd2d_sun.w * (.78 + seed.z) + seed.y);
	float r = length(d);
	float stroke = 1.0 - smoothstep(.014,.051,abs(r - t * (.23 + .10 * seed.y)));
	float tip = (1.0 - smoothstep(.044,.102,r)) * (1.0 - smoothstep(.03,.17,t));
	float ring = stroke * (1.0 - smoothstep(.12,.9,t)) * (.42 + .39 * step(d.y,0.0));
	float active_cell = smoothstep(seed.x-.14, seed.x+.14, hd2d_air.x * hd2d_air.y * .8);
	return (ring + tip) * active_cell * smoothstep(0.,.27,hd2d_air.x);
}
