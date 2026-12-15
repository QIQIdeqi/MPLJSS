shader_type fog;
#include "res://shaders/hd2d/open_sky.gdshaderinc"
global uniform vec4 hd2d_weather;

// A sparse illuminated air volume travels with the visible play area.
// Density only varies across the light, not along a ray. This lets real
// rooflines and canopies cast continuous shafts through the moving haze.
void fog() {
	vec3 extent = abs(UVW * 2.0 - 1.0);
	float boundary = 1.0 - smoothstep(.50, .99, max(extent.x, max(extent.y, extent.z)));
	vec2 ray = WORLD_POSITION.xz - WORLD_POSITION.y * hd2d_sun.xy;
	float drift = hd2d_sun.w * .09;
	float scatter = .5 + .5 * sin(ray.x * 3.1 + ray.y * 1.36 + drift + 1.9 * cos(ray.y * .94));
	float wisp = smoothstep(.54, .99, scatter) * sky_gap(WORLD_POSITION);
	float strength = hd2d_sun.z * boundary;
	float dusk = hd2d_weather.w;
	ALBEDO = mix(vec3(1.0,.86,.59), vec3(1.0,.53,.31), dusk);
	DENSITY = (.001 + .023 * wisp) * strength;
	EMISSION = vec3(.027,.011,.003) * wisp * strength;
}
