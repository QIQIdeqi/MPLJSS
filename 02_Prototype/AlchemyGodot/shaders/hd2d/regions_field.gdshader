shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/hd2d/regions_surface.gdshaderinc"
#include "res://shaders/hd2d/court_inlay.gdshaderinc"

uniform sampler2D tile_lookup : repeat_disable, filter_linear;
uniform sampler2DArray terrain_layers : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 map_origin;
uniform vec2 cell_size = vec2(1.0);
uniform float camera_detail_depth = 0.0;
uniform float ground_noise_scale = 1.0;
uniform float snow_cover = 0.0;
uniform int region = 0;
uniform bool practice = false;
uniform bool arena = false;
uniform vec2 arena_center = vec2(6.4,3.6);
varying vec3 world;
varying vec3 up;
varying float eye_depth;

// A small, repeating construction detail for each district. Keep inlays
// below the contrast and emission of a warning circle or pickup.
vec3 paving(vec2 p, vec2 pitch, vec3 stone, float moss, float detail) {
	vec3 blocks = dressed_stone(p, pitch, stone, moss, detail);
	if (region == 2) {
		// Green marble cabochons and fine brass corners across a pale estate court.
		vec2 hinges = abs(mod(p, vec2(0.96, 0.68)) - vec2(0.48, 0.34));
		float join = hinges.x + hinges.y;
		float inlay = 1.0 - smoothstep(0.062, 0.078, join);
		blocks = mix(blocks, vec3(0.26,0.38,0.36), inlay * 0.88 * detail);
		blocks = mix(blocks, vec3(0.78,0.61,0.40), step(abs(join-0.087), 0.012) * detail * 0.81);
	} else if (region == 3) {
		// Weathered transverse steps, with moss packed into their shaded lips.
		float tread = mod(p.y, 1.38);
		float sill = (1.0 - step(0.23, tread)) * detail;
		blocks = mix(blocks, blocks * vec3(0.81,0.89,0.95), sill);
		blocks *= 1.0 + 0.13 * step(tread,0.032) * detail - 0.17 * step(abs(tread-0.214),0.015)*detail;
	} else if (region == 4) {
		// Narrow city drainage grates sit between the kerbstones.
		float gutter = abs(mod(p.x, 3.70)-1.85);
		float iron = step(gutter,0.116) * detail;
		float slots = step(0.49,fract(p.y*8.0))*step(gutter,0.075);
		blocks = mix(blocks, vec3(0.40,0.35,0.31)*(1.0-0.42*slots), iron * 0.83);
		blocks *= 1.0 + step(abs(gutter-0.128),0.016) * detail * 0.15;
	}
	return blocks;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = MODEL_NORMAL_MATRIX * NORMAL;
	eye_depth = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec2 p = (floor(world.xz * 48.0) + 0.5) / 48.0;
	float grain = fleck(floor(p * 48.0));
	float detail = (1.0 - smoothstep(8.0,18.0,eye_depth)) * (0.62 + 0.38 * ground_noise_scale);
	float stain = wash(p * 0.64) * 0.64 + wash(p * 2.78) * 0.36;
	float chip = fleck(floor(p * 13.0));
	vec2 grid = (p - map_origin) / cell_size;
	vec2 nudge = vec2(stain, wash(p * 2.16 + 33.0)) - 0.5;
	vec2 extent = vec2(textureSize(tile_lookup,0));
	vec2 lookup = (grid + nudge * vec2(0.68,0.56) + (chip - 0.5) * 0.15) / extent;
	vec4 surface = texture(tile_lookup, lookup);
	vec3 weights = smoothstep(vec3(0.13), vec3(0.84), surface.rgb);
	weights /= max(0.0001,dot(weights,vec3(1.0)));
	float far_mix = camera_detail_depth > 0.0 ? smoothstep(camera_detail_depth - 5.0, camera_detail_depth, eye_depth) : 0.0;
	vec3 grass = vec3(0.46,0.60,0.24);
	vec3 soil = vec3(0.78,0.57,0.36);
	vec3 stone = vec3(0.69,0.56,0.45);
	vec2 pitch = vec2(0.28,0.17);
	if (region == 1) {
		grass = vec3(0.63,0.49,0.26);
		soil = vec3(0.74,0.50,0.32);
		stone = vec3(0.72,0.53,0.39);
		pitch = vec2(0.32,0.18);
	} else if (region == 2) {
		grass = vec3(0.30,0.51,0.31);
		soil = vec3(0.57,0.50,0.43);
		stone = vec3(0.54,0.57,0.60);
		pitch = vec2(0.48,0.34);
	} else if (region == 3) {
		grass = vec3(0.35,0.49,0.34);
		soil = vec3(0.52,0.46,0.44);
		stone = vec3(0.43,0.49,0.56);
		pitch = vec2(0.33,0.23);
	} else if (region == 4) {
		grass = vec3(0.27,0.40,0.35);
		soil = vec3(0.51,0.35,0.35);
		stone = vec3(0.40,0.39,0.48);
		pitch = vec2(0.37,0.21);
	}
	weights = mix(weights, region >= 2 ? vec3(0,0,1) : vec3(1,0,0), far_mix);
	float moss = smoothstep(0.55,0.84,stain) * (region == 3 ? 0.90 : 0.38);
	vec3 lawn = meadow(p,grass,stain,grain,detail);
	vec3 road = worn_earth(p,soil,stain,grain,detail);
	vec3 blocks = paving(p,pitch,stone,moss,detail);
	vec3 dye = weights.r * lawn + weights.g * road + weights.b * blocks;
	// Moss and broken grass blades soften the authored tile edge without
	// changing a footprint or the editor's footstep and grass layers.
	float verge = 4.0 * weights.r * (1.0-weights.r);
	dye = mix(dye, lawn * 0.87, verge * 0.53 * step(0.46, chip) * detail);
	dye *= 1.0 - verge * 0.10 * step(0.36,grain) * detail;
	if (region == 1) {
		// Paired, broken wheel tracks through the packing dust.
		float tracks = abs(abs(mod(p.y - sin(p.x * 0.154) * 1.1,7.2) - 3.6) - 0.32);
		dye *= 1.0 - smoothstep(0.30, 0.70, stain) * (1.0-smoothstep(0.022,0.056,tracks)) * 0.15;
	} else if (region == 2 || region == 4) {
		float leaves = step(0.68, stain) * step(0.965,chip) * step(0.23,grain);
		dye = mix(dye, vec3(0.72,0.22,0.26), leaves * detail);
	}
	if (arena || practice) {
		// Forged inset around the practice circle and the centre of the pit.
		// Narrow, broken bronze seams are kept below the telegraph brightness.
		vec2 delta = p - arena_center;
		float radius = length(delta);
		vec3 slate = region >= 2 ? blocks : dressed_stone(p,vec2(0.39,0.25),stone,moss,detail);
		float paving_mask = 1.0 - smoothstep(3.18, 3.50, radius + (stain-0.5)*0.24);
		dye = mix(dye, slate, paving_mask * (practice || region >= 2 ? 0.94 : 0.73));
		dye = court_inlay(dye, delta, region, practice, stain, grain);
	}
	float hillside = smoothstep(0.03,1.09,world.y);
	float cap = step(0.72,up.y);
	if (hillside > 0.0 || cap < 0.5) {
		vec2 side = vec2(abs(up.x) > 0.5 ? world.z : world.x, -world.y);
		vec3 rock = dressed_stone(side,vec2(0.59,0.19),stone * 0.72, moss,detail);
		dye = mix(rock, mix(dye,lawn,0.7*hillside),cap);
	}
	dye *= 0.955 + 0.08 * stain + (grain - 0.5) * 0.052 * detail;
	vec3 base = season(dye, stain, grain, max(snow_cover,hd2d_weather.x), cap * (0.68 + 0.26 * weights.r));
	if (surface.a > 0.0 && far_mix < 1.0) {
		ivec2 cell = clamp(ivec2(floor(lookup*extent)),ivec2(0),ivec2(extent)-ivec2(1));
		float layer = texelFetch(tile_lookup,cell,0).a - 1.0;
		if (layer >= 0.0) {
			vec3 custom = texture(terrain_layers,vec3(p*0.86,layer)).rgb;
			base = mix(base,custom,(1.0-far_mix) * (1.0-snow_cover*0.70));
		}
	}
	ALBEDO = base * sun_patch(world);
	EMISSION = base * vec3(0.042,0.045,0.058);
	SPECULAR = 0.17 + 0.10 * hd2d_weather.z;
	ROUGHNESS = 0.89 - 0.32 * hd2d_weather.z;
}
