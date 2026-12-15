// Pigments below are in the art bible's sRGB space. Quantise *world* positions
// first, then decide the material. Streaming or moving the camera cannot move
// a paver, change a grass patch's phase or restart the river animation.
global uniform vec4 hd2d_weather;
#include "res://shaders/hd2d/open_sky.gdshaderinc"

float fleck(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float wash(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fleck(a), fleck(a + vec2(1,0)), f.x),
			mix(fleck(a + vec2(0,1)), fleck(a + vec2(1)), f.x), f.y);
}

vec3 linear_dye(vec3 dye) {
	vec3 c = clamp(dye, vec3(0.0), vec3(1.0));
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Stone joints have a light upper lip, a narrow dark lower cut and chips at
// the four corners. The pitch is shared across neighbouring ground patches.
vec3 dressed_stone(vec2 p, vec2 pitch, vec3 dye, float moss, float detail) {
	vec2 uv = p / pitch;
	float row = floor(uv.y);
	uv.x += mod(row,2.0) * 0.45 + 0.17 * fleck(vec2(row,38.0));
	vec2 q = fract(uv);
	vec2 edge = min(q, 1.0 - q) * pitch;
	float lip = min(min(edge.x,edge.y), (edge.x + edge.y) * 0.75 - 0.007);
	float value = fleck(floor(uv));
	float chips = step(lip, 0.009 + step(0.94, fleck(floor(p * 51.0))) * 0.018);
	float cut = (0.72 + value * 0.18);
	float highlight = (1.0 - chips) * step(min(q.y * pitch.y, q.x * pitch.x), 0.025);
	vec3 pigment = dye * (1.0 + detail * ((value - 0.5) * 0.17 + highlight * 0.105));
	vec3 joint = mix(pigment * cut, vec3(0.29,0.36,0.20), moss);
	return mix(pigment, joint, chips * detail);
}

vec3 meadow(vec2 p, vec3 grass, float stain, float grain, float detail) {
	float blade = fleck(floor(p * vec2(31.0, 49.0)) + 12.0);
	float bloom = step(0.986, grain) * step(0.66, stain);
	vec3 dye = mix(grass * vec3(0.73,0.84,0.90), grass * vec3(1.23,1.12,0.91), stain);
	dye += (step(0.76, blade) * 0.044 - step(blade, 0.13) * 0.038) * detail;
	return mix(dye, vec3(0.97,0.80,0.33), bloom * 0.71 * detail);
}

vec3 worn_earth(vec2 p, vec3 soil, float stain, float grain, float detail) {
	// Sparse buried pavers with a warm top lip and a shadow in the clay.
	// Vary the width, offset and broken corner independently per pebble.
	vec2 patch = p * vec2(4.4,7.8);
	patch.x += 0.55 * mod(floor(patch.y),2.0);
	vec2 cell = floor(patch);
	float value = fleck(cell);
	float size = fleck(cell + vec2(41.0,6.0));
	vec2 q = fract(patch) - 0.5 + (vec2(value, size) - 0.5) * 0.25;
	vec2 stone = abs(q) * vec2(1.3,1.0);
	float edge = max(max(stone.x,stone.y),(stone.x + stone.y) * 0.70);
	float face = 1.0-step(0.13 + size * 0.26,edge + (grain - 0.5) * 0.09);
	float chips = fleck(floor(p * vec2(13.0,20.0)));
	float dust = (0.76 + 0.22 * stain + 0.16 * step(0.40,stain));
	vec3 dye = soil * (dust + ((chips-0.5)*0.13 + (grain-0.5)*0.061) * detail);
	dye *= 1.0 - 0.15 * step(0.97,chips) * step(0.39,grain) * detail;
	vec3 flint = mix(soil * 0.78, vec3(0.91,0.77,0.59), size);
	flint *= 1.0 + 0.09 * step(q.y,-0.06) - 0.24 * step(0.13,q.y);
	return mix(dye,flint, face * step(0.78,value) * detail);
}

vec3 season(vec3 dye, float patch, float grain, float snow, float absorb) {
	float spread = smoothstep(0.018, 0.55, snow * 0.95 + patch * 0.22 + grain * 0.17 - 0.36);
	vec3 frost = mix(vec3(0.71,0.79,0.87), vec3(0.92,0.95,0.99), grain * 0.65 + patch * 0.35);
	vec3 wet = dye * mix(vec3(1.0), vec3(0.81,0.88,0.95), hd2d_weather.z);
	return linear_dye(mix(wet, frost, absorb * spread));
}
