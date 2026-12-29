shader_type sky;
// 开场仰视镜头。云的采样与视线方向绑定，下摇时跟远山保持透视关系。
uniform float wind = 0.0;

float cloud_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031, .103, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float cloud_noise(vec2 p) {
	vec2 d = fract(p);
	d = d * d * (3.0 - 2.0 * d);
	vec2 k = floor(p);
	return mix(mix(cloud_hash(k), cloud_hash(k + vec2(1.0, 0.0)), d.x),
			mix(cloud_hash(k + vec2(0.0, 1.0)), cloud_hash(k + 1.0), d.x), d.y);
}

void sky() {
	float h = max(0.0, EYEDIR.y);
	vec3 c = mix(vec3(.94, .77, .565), vec3(.032, .219, .574), smoothstep(-.021, .535, h));
	float s = distance(EYEDIR, normalize(vec3(-.52, .42, -1.0)));
	c += vec3(.55, .42, .235) * exp(-4.2 * s);
	vec2 p = EYEDIR.xz / (.15 + h) * 3.2 + vec2(wind, 1.65);
	p = floor(p * 86.0) / 86.0;
	float density = cloud_noise(p) * .52 + cloud_noise(p * 2.2) * .28
			+ cloud_noise(p * 4.5) * .13 + cloud_noise(p * 11.0) * .07;
	float q = smoothstep(.49, .74, density) * smoothstep(.005, .24, h);
	vec3 cloud = mix(vec3(.56, .602, .648), vec3(1.035, .992, .916), smoothstep(.49, .70, density));
	COLOR = mix(c, cloud, q * .81);
}
