shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/hd2d/regions_surface.gdshaderinc"

uniform vec2 half_room;
uniform vec2 feet;
uniform float snow_cover = 0.0;
varying vec2 yard;
varying vec3 world;
varying vec3 face;

void vertex() {
	yard = VERTEX.xz;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	// Work in yard metres to keep fine stones stable at remote Wilds gates.
	vec2 p = (floor(yard * 48.0) + 0.5) / 48.0;
	float grain = fleck(floor(p * 48.0));
	float stain = wash(p * 0.64) * 0.64 + wash(p * 2.78) * 0.36;
	vec2 side = abs(yard) - half_room;
	float edge = max(side.x, side.y);
	float verge = smoothstep(-0.31, 0.37, edge + (stain - 0.5) * 0.73);
	vec3 grass = meadow(p, vec3(0.43, 0.53, 0.24), stain, grain, 1.0);
	vec3 clay = worn_earth(p, vec3(0.65, 0.50, 0.40), stain, grain, 0.84);
	clay = mix(clay, vec3(0.64, 0.49, 0.39), 0.24);
	vec3 stone = dressed_stone(p, vec2(0.27, 0.16), vec3(0.56, 0.48, 0.45), 0.14, 0.91);
	// Remnants of the flagstone path, worn through on the threshing floor.
	float sill = 1.0 - smoothstep(0.57, 1.04, abs(p.x) + (stain - 0.5) * 0.55);
	sill *= smoothstep(-0.68, 0.11, side.y + (stain - 0.5) * 0.59);
	float flints = smoothstep(0.68, 0.88, stain) * smoothstep(-2.1, -0.48, edge);
	vec3 dye = mix(mix(clay, grass, verge), stone, max(sill, flints));
	// Low contrast ruts sit below the ground-warning pass.
	float radius = length(p / (half_room - vec2(0.55, 0.48)));
	float rut = abs(abs(radius - 1.0) - 0.029);
	dye *= 1.0 - (1.0 - smoothstep(0.004, 0.017, rut)) * (0.07 + 0.14 * stain);
	dye *= 1.0 - 0.13 * smoothstep(-0.28, 0.33, edge);
	if (face.y < 0.5) {
		vec2 rock = vec2(abs(face.x) > 0.5 ? p.y : p.x, -world.y);
		dye = dressed_stone(rock, vec2(0.62, 0.19), vec3(0.39, 0.36, 0.35), 0.32, 0.68);
	}
	vec3 base = season(dye, stain, grain, max(snow_cover, hd2d_weather.x), face.y * (0.64 + 0.27 * verge));
	ALBEDO = base * sun_patch(world);
	ROUGHNESS = 0.89 - 0.32 * hd2d_weather.z;
	SPECULAR = 0.17 + 0.10 * hd2d_weather.z;

	float near_actor = 1.0 - smoothstep(0.65, 1.85, length(yard - feet));
	float line = 1.0 - smoothstep(0.009, 0.026 + fwidth(edge), abs(edge));
	float haze = 1.0 - smoothstep(0.0, 0.13, abs(edge));
	EMISSION = base * vec3(0.042, 0.045, 0.058)
			+ vec3(0.87, 0.46, 0.13) * near_actor * (0.55 * line + 0.1 * haze);
}
