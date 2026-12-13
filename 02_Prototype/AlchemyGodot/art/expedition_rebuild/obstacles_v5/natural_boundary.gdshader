shader_type spatial;
render_mode cull_back;

// World-locked triplanar slate. Independent chunk meshes share grain at
// the same point, including across negative chunk coordinates.
uniform sampler2D slate_face : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slate_cap : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float units_per_pixel = 0.01;
uniform vec3 camera_eye = vec3(0.0);
uniform vec3 hero_focus = vec3(0.0, -10000.0, 0.0);
uniform float occluded_coverage = 0.45;
varying vec3 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz / units_per_pixel;
}

void fragment() {
	vec3 plane = normalize(cross(dFdx(ground_position), dFdy(ground_position)));
	if (plane.y < 0.0) {
		plane = -plane;
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * plane);
	// This mesh spans the entire chunk. A local sightline aperture preserves
	// distant cliffs. Shadow-map passes must keep the solid geometry.
	vec3 eye = camera_eye;
	vec3 aim = hero_focus - eye;
	vec3 point = ground_position * units_per_pixel - eye;
	float t = dot(point, aim) / max(0.001, dot(aim, aim));
	float radius = length(point - t * aim);
	if (distance(eye, INV_VIEW_MATRIX[3].xyz) < 0.25 && t > 0.0 && t < 1.0 && radius < 0.48 * t) {
		float coverage = mix(occluded_coverage, 1.0, smoothstep(0.24, 0.48, radius / t));
		float grain = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (grain > coverage) { discard; }
	}
	vec3 weights = pow(abs(plane), vec3(3.5));
	weights /= max(0.0001, dot(weights, vec3(1.0)));
	vec3 p = ground_position / vec3(360.0, 240.0, 360.0);
	float shift = 0.039 * sin((p.x + p.z) * 4.7);
	vec3 x = texture(slate_face, vec2(p.z, -p.y + shift)).rgb;
	vec3 z = texture(slate_face, vec2(p.x, -p.y + shift)).rgb;
	vec3 top = texture(slate_cap, p.xz).rgb;
	vec3 stone = x * weights.x + top * weights.y + z * weights.z;
	float toe = 1.0 - smoothstep(-2.0, 11.0, ground_position.y);
	vec3 grit = mix(vec3(0.12,0.084,0.055), vec3(0.067,0.089,0.045), COLOR.g);
	vec3 color = mix(stone, stone * COLOR.rgb, 0.58) * 0.77;
	color = mix(color, grit, toe * 0.53);
	// Cool atmospheric perspective down in the chasm, never black void.
	float depth = smoothstep(0.0, 210.0, -ground_position.y);
	color = mix(color, color * vec3(0.10,0.19,0.24) + vec3(0.009,0.021,0.032), depth);
	ALBEDO = color;
	EMISSION = color * 0.095;
	ROUGHNESS = 0.94;
	SPECULAR = 0.12;
}
