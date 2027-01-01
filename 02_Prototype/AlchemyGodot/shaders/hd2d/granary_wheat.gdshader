shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float wind;

// Deform solid stems in model space. The duel hides them around the exact
// live charge, symbols and actors, including the second leg of a turn.
vec3 bend_ear(vec3 v, vec4 stalk, float x) {
	float front = step(0.75, stalk.a);
	float gust = sin(wind * 2.67 - x * 1.74) + 0.28 * sin(wind * 4.1 + stalk.b * 6.28);
	float upper = clamp(v.y * 2.0, 0.0, 1.0);
	v.x += upper * upper * ((stalk.b - 0.5) * 0.1025 + 0.05 * gust);
	v *= mix(0.74, 1.04, front) * stalk.r * smoothstep(0.02, 0.85, stalk.g);
	return v;
}

#define HARVEST_VERGE
#include "res://shaders/hd2d/voxel.gdshaderinc"
