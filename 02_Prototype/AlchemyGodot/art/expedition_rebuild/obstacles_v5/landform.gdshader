shader_type spatial;
render_mode cull_back;

// Short, organic brush-like variation on stable world coordinates. Vertices
// carry the broad palette; this shader adds grain and soft lithic bedding.
uniform float surface_kind : hint_range(0.0, 2.0) = 0.0; // bark / stone / leaves
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
varying vec3 world_point;
varying vec3 world_normal;

float hash3(vec3 p) {
	vec3 a = fract(p * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yxz + 33.33);
	return fract((a.x + a.y) * a.z);
}

float soft_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mix(hash3(cell), hash3(cell + vec3(1,0,0)), f.x);
	float x1 = mix(hash3(cell + vec3(0,1,0)), hash3(cell + vec3(1,1,0)), f.x);
	float x2 = mix(hash3(cell + vec3(0,0,1)), hash3(cell + vec3(1,0,1)), f.x);
	float x3 = mix(hash3(cell + vec3(0,1,1)), hash3(cell + vec3(1,1,1)), f.x);
	return mix(mix(x0,x1,f.y), mix(x2,x3,f.y), f.z);
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// Dither keeps solid leaf lighting and depth when faded during occlusion.
	if (reveal < 0.995 && hash3(vec3(floor(FRAGCOORD.xy * 0.72), 1.0)) > reveal) {
		discard;
	}
	vec3 base = COLOR.rgb;
	float n0 = soft_noise(world_point * 6.0);
	float n1 = soft_noise(world_point * 21.0);
	float fine = mix(n0, n1, 0.52) - 0.5;
	if (surface_kind < 0.5) {
		vec3 elongated = world_point * vec3(22.0, 4.1, 22.0);
		float fibers = soft_noise(elongated);
		float drift = soft_noise(world_point * vec3(10.0, 2.9, 10.0));
		float grain = soft_noise(elongated * 1.9 + drift * 2.5);
		float bark = smoothstep(0.12, 0.83, fibers);
		base *= 0.81 + 0.21 * bark + 0.11 * drift + 0.07 * grain + fine * 0.10;
		float moss = (1.0 - smoothstep(0.06, 0.88, world_point.y)) * smoothstep(0.30,0.73, n0);
		base = mix(base, base * vec3(0.77,0.98,0.63), moss * 0.78);
	} else if (surface_kind < 1.5) {
		float t = world_point.y * 3.8 + world_point.x * 0.35 + world_point.z * 0.43;
		float bedding = fract(t + n0 * 0.28);
		float seam = (1.0 - smoothstep(0.03, 0.24, bedding)) * 0.18;
		float top = smoothstep(0.42, 0.94, abs(world_normal.y));
		base *= 1.0 + fine * 0.24 - seam * (1.0 - 0.51 * top);
		base = mix(base, base * vec3(0.82, 1.02, 0.73), top * smoothstep(0.47, 0.83, n0) * 0.45);
		float foot = 1.0 - smoothstep(-0.003, 0.31 + n0 * 0.13, world_point.y);
		vec3 peat = vec3(0.18,0.235,0.106) * (0.88 + n0 * 0.19 + fine * 0.25);
		base = mix(base,peat,foot * (0.74 + 0.10 * top));
	} else {
		base *= 0.92 + 0.18 * n0 + 0.19 * fine;
		// Small crowns read above the trunk even under a directional shadow,
		// without adding transparent leaf sheets or a bright flat emissive.
		EMISSION = base * (0.014 + n0 * 0.022);
	}
	ALBEDO = base;
	ROUGHNESS = 0.93;
	SPECULAR = 0.16;
}
