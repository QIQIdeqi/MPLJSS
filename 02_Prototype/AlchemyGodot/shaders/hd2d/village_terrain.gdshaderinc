// Shared world-space grid keeps banks, fringe and worn paths aligned.
// 0 meadow, 1 wheel-worn earth, 2 paving, 3 furrows, 4 cut stone, 5 timber.
uniform int surface_id = 0;
uniform sampler2D ground_tile : source_color, repeat_enable, filter_nearest_mipmap_anisotropic;
uniform float tiles_per_unit = 0.4;
uniform float snow_retention = 0.9;
uniform sampler2D street_coverage : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform vec2 street_span = vec2(0.0);
uniform vec2 well_center = vec2(256.0);
uniform vec2 drill_targets[3];
uniform bool practice_marks = false;
global uniform vec4 hd2d_weather;
#include "res://shaders/hd2d/open_sky.gdshaderinc"
varying vec3 world_point;
varying vec3 world_normal;

float tile_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1171, 0.1379));
	q += dot(q, q.yzx + 37.21);
	return fract((q.x + q.y) * q.z);
}

float tile_noise(vec2 p) {
	vec2 a = floor(p);
	vec2 u = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(tile_hash(a), tile_hash(a + vec2(1.0, 0.0)), u.x),
			mix(tile_hash(a + vec2(0.0, 1.0)), tile_hash(a + 1.0), u.x), u.y);
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 xz = world_point.xz;
	vec2 cell = floor(xz * 38.0);
	vec2 p = (cell + 0.5) / 38.0;
	float broad = tile_noise(p * 0.74 + vec2(3.62, 7.34));
	float patch = tile_noise(p * 3.37 - vec2(1.0, 4.5));
	float grain = tile_hash(cell);
	float ink = 1.0 - smoothstep(0.024, 0.082, length(fwidth(xz)));
	float mottling = (grain - .5) * ink;
	vec3 pigment;
	float shade = 1.0;
	if (surface_id == 0) {
		float meadow = smoothstep(.18,.89,broad * .56 + patch * .44 + .13 * mottling);
		pigment = mix(vec3(.065,.126,.044), vec3(.34,.392,.067), meadow);
		shade = 0.88 + mottling * 0.18;
	} else if (surface_id == 1) {
		// Clusters of old setts emerge through the dirt. Worn centres stay
		// low contrast so actors and interaction markers remain readable.
		float wear = floor((broad * .63 + patch * .37) * 7.0) / 7.0;
		pigment = mix(vec3(.302,.136,.073), vec3(.688,.407,.187), wear);
		vec2 chips = (cell + .5) / vec2(6.0, 3.0);
		chips.x += mod(floor(chips.y), 2.0) * .5;
		float stone = tile_hash(floor(chips));
		float uncovered = smoothstep(.38, .72, patch * .62 + .32 * stone + .12 * broad);
		float grout = 1.0 - step(.168, min(fract(chips.x),fract(chips.y)));
		float edge = step(.822, fract(chips.y));
		shade = 0.98 + mottling * .08 + (stone - .5) * .103;
		shade += uncovered * ink * (.068 * edge - .156 * grout + .04);
		shade += ink * (step(.958, stone) * .092 - step(.967, 1.0 - stone) * .12);
		// Keep the centre of the lane quiet. Break up the shoulders with
		// isolated patches of ochre aggregate and worn, sunken setts.
		float clay = smoothstep(.47,.79, broad*.44 + patch*.35 + stone*.21);
		pigment = mix(pigment,vec3(.48,.27,.127),clay*.35);
		if (practice_marks) {
			vec2 drill = p - drill_targets[0];
			for (int k = 1; k < 3; k++) {
				vec2 candidate = p - drill_targets[k];
				if (dot(candidate,candidate) < dot(drill,drill)) drill = candidate;
			}
			float radius = length(drill);
			float chalk = 1.0 - smoothstep(.018,.049,abs(radius-1.39));
			float wear_line = (.32 + .36*patch + mottling*.24) * smoothstep(.84,1.18,drill.y);
			pigment = mix(pigment,vec3(.87,.66,.39),chalk*wear_line);
			shade *= 1. - (1.0-smoothstep(.20,.43,radius))*.36;
		}
	} else if (surface_id == 2 || surface_id == 4) {
		// Staggered pavers; strata on risers continue around corners.
		vec2 planar = abs(world_normal.y) > .5 ? p : vec2(
				dot(world_point.xz, vec2(world_normal.z, -world_normal.x)), world_point.y);
		vec2 joint = planar * (surface_id == 4 ? vec2(3.85, 7.1) : vec2(5.0, 8.0));
		float run = floor(joint.y);
		joint.x = joint.x * (.88 + .24 * tile_hash(vec2(run, 3.0))) + mod(run, 2.0) * .5;
		vec2 block = fract(joint);
		float value = tile_hash(floor(joint));
		float mortar = 1.0 - smoothstep(.035,.085,min(block.x,block.y));
		float bevel = step(.79,block.y) + step(.89,block.x);
		pigment = mix(vec3(.249,.172,.175), vec3(.592,.404,.272), value * .72 + broad * .28);
		shade = (1.0 + mottling * .075 + (.091 * bevel - .30 * mortar) * ink);
		if (surface_id == 2) {
			vec2 delta = (xz - well_center) / vec2(.88,.76);
			if (dot(delta,delta) <= 1.02) {
				// A small eight-point compass inset in the well surround.
				float dist = length(delta);
				float sector = atan(delta.y,delta.x) * 8.0 / 3.141593;
				float spike = abs(mod(sector,2.)-1.);
				float inlay = 1.-smoothstep(.013,.034,abs(dist-(.52+.27*spike)));
				float ring = step(.81,dist)-step(.905,dist);
				pigment = mix(pigment,vec3(.117,.205,.215),.82*ring);
				pigment = mix(pigment,vec3(.77,.46,.17),.77*inlay);
			}
		}
		if (surface_id == 4) {
			shade *= mix(.67, 1.16, COLOR.r);
		}
	} else if (surface_id == 3) {
		pigment = mix(vec3(.181,.072,.047), vec3(.408,.19,.089), patch * .68 + broad * .32);
		shade = mix(.45,1.0,COLOR.r) + mottling * .19;
	} else {
		float streak = tile_hash(floor(vec2(world_point.x + world_point.z,world_point.y * 49.0)));
		pigment = mix(vec3(.171,.05,.039),vec3(.46,.185,.05),streak);
		shade = 1.0 + mottling * .16;
	}
	// Mips of the surveyed footprint mix dust, mortar and moss in a
	// narrow band at ground level. Retaining walls keep their own finish.
	vec2 weather_mask = vec2(0.0);
	if (street_span.x > 0.0 && world_normal.y > .80 && surface_id <= 2) {
		vec2 uv = .5 + (xz + vec2(patch-.5,broad-.5)*.09) / street_span;
		vec4 cover = textureLod(street_coverage, uv, 2.65);
		weather_mask = cover.ba;
		float road = clamp(cover.r + cover.g, 0.0, 1.0);
		float shoulder = 1.0 - smoothstep(.06,.52,abs(road-.5));
		vec3 verge = mix(vec3(.175,.13,.048),vec3(.42,.284,.11), .60*patch + .40*broad);
		vec3 dust = mix(vec3(.359,.205,.113),vec3(.577,.333,.165), .48*broad + .52*patch);
		float join = smoothstep(.04,.48,min(cover.r,cover.g));
		pigment = mix(pigment,dust,join*.86);
		if (surface_id == 2) {
			// Warmer sandstone with exposed faces interrupted by ochre dust.
			pigment = mix(pigment,dust,.16+.18*smoothstep(.33,.70,patch));
			shade = mix(shade,1.,.15+.36*join);
		}
		pigment = mix(pigment,verge,shoulder*(.50+.29*patch));
		shade *= 1.0 - .085*shoulder;
	}
	if (surface_id <= 2) {
		float texture_grain = dot(texture(ground_tile, xz * tiles_per_unit).rgb, vec3(.32,.5,.18));
		shade *= .98 + .13 * texture_grain;
	}
	float catchment = snow_retention * max(0.0, world_normal.y);
	float snow = smoothstep(.06,.25,hd2d_weather.x * catchment - .39 * patch + .08 * mottling);
	// Compacted snow wears through where people walk. Keep routes readable
	// at full cover and let the original paving show through the ice.
	if (surface_id == 1 || surface_id == 2) {
		float drift = smoothstep(.28,.75,broad * .52 + patch * .48 + .14 * mottling);
		snow *= (surface_id == 1 ? .26 : .44) + drift * .31;
	}
	// Worn paths fill in at the wall, but stay sheltered beneath eaves.
	float drift_edge = weather_mask.y * smoothstep(.05,.45,hd2d_weather.x) * (.65 + .3 * broad);
	snow = mix(snow, 1.0, drift_edge) * (1.0 - .88 * weather_mask.x);
	bool stone = surface_id == 2 || surface_id == 4;
	bool soil = surface_id == 1 || surface_id == 3;
	float rain = hd2d_weather.z * (1.0 - .78 * weather_mask.x) * (1.0 - snow);
	vec3 wet_tint = soil ? vec3(.49,.55,.62) : vec3(.65,.73,.83);
	vec3 base = pigment * shade * mix(vec3(1.0), wet_tint, rain);
	ALBEDO = mix(base,(.88 + .11 * grain) * vec3(.78,.87,.98),snow) * sun_patch(world_point);
	EMISSION = ALBEDO * (vec3(.023,.032,.052) + vec3(.01,.023,.047) * hd2d_weather.y);
	ROUGHNESS = mix(.94, stone ? .39 + .12 * broad : (soil ? .76 : .58), rain);
	SPECULAR = .12 + (stone ? .34 : (soil ? .09 : .21)) * rain;
#ifdef HD2D_FRINGE
	ALPHA = smoothstep(.08, .93, COLOR.a + mottling * .16);
#endif
}
