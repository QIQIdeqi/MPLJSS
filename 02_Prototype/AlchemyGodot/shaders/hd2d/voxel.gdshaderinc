// RGB is the master sRGB palette, alpha stores one of four surface kinds.
// UV.x = baked corner light. UV.y = overhead sky exposure on upward faces.
global uniform vec4 hd2d_weather;
global uniform vec4 hd2d_air;
#include "res://shaders/hd2d/open_sky.gdshaderinc"
uniform vec4 pigment : source_color = vec4(1.0);
uniform float exposure_to_weather : hint_range(0.0, 1.0) = 1.0;
// 0 keeps authored emission everywhere, including windows and battle props.
// For a switched street lamp -1 is cold glass, +1 is a daylight flame.
uniform float road_glass = 0.0;
varying vec3 clay;
varying vec3 surface;
varying vec3 local;
varying vec3 world_pos;
varying vec3 world_n;
varying vec4 edge_m;
varying vec3 face_u;
varying vec3 face_v;

void vertex() {
	local = VERTEX;
#ifdef HARVEST_VERGE
	VERTEX = bend_ear(VERTEX, INSTANCE_CUSTOM, MODEL_MATRIX[3].x);
#endif
#ifdef ROUTE_LANDMARK
	VERTEX = lean_landmark(VERTEX, COLOR);
#endif
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge_m = CUSTOM0;
	face_u = normalize(MODELVIEW_NORMAL_MATRIX * abs(NORMAL.zxy));
	face_v = normalize(MODELVIEW_NORMAL_MATRIX * abs(NORMAL.yzx));
	int kind = int(round(COLOR.a * 3.0));
	surface = vec3(float(kind == 1), float(kind == 2), float(kind == 3));
	clay = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), COLOR.rgb)) * pigment.rgb;
	if (kind == 3 && road_glass != 0.0) {
		if (road_glass < 0.0) {
			surface.z = 0.0;
			clay = vec3(0.072, 0.098, 0.124) + clay * 0.045;
		} else {
			clay *= 1.65;
		}
	}
}

float chip(vec3 p) {
	vec3 q = fract(p * vec3(.1031,.1193,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	float fleck = chip(floor(local * 36.0 + .001));
	float tooth = chip(floor(local * 13.0 + .001));
	// Keep broken patches of leaf colour even at maximum cover. Use the
	// same local cells for solid and cutaway passes, independent of view.
	float sky = UV.y * exposure_to_weather * (1.0 - surface.z);
	float snow = smoothstep(0.03, 0.75, hd2d_weather.x - tooth * 0.18) * sky;
	snow *= 1.0 - surface.y * (.06 + .42 * tooth * tooth);
	float rain = hd2d_weather.z * (0.35 + 0.65 * max(world_n.y, 0.0)) * exposure_to_weather;
	rain *= (1.0 - snow) * (1.0 - surface.z);
	float patina = (fleck - 0.5) * 0.07 + (tooth - 0.5) * 0.10;
	float under = 1.0 - smoothstep(0.0, 0.17, local.y);
	float tuft = surface.y;
	float fire = surface.z;
	// Roll only silhouette edges into the key. Fade the roll as the bevel
	// becomes sub-pixel rather than turning it into a bright grid at distance.
	float width = mix(.0032, .0017, tuft);
	vec4 footprint = min(fwidth(edge_m) * .48, vec4(.012));
	vec4 rim = (1.0 - smoothstep(-footprint, vec4(width) + footprint, edge_m))
			* (1.0 - smoothstep(vec4(.003), vec4(.012), footprint));
	vec2 roll = (rim.zw - rim.xy) * (.59 + .12 * surface.x);
	NORMAL = normalize(NORMAL + face_u * roll.x + face_v * roll.y);
	float night = hd2d_weather.y;
	float daylight = (1.0 - night) * hd2d_air.w * exposure_to_weather;
	float ao = UV.x * (1.0 - under * 0.16);
	vec3 base = clay * (1.0 + patina) * mix(vec3(0.85, 0.88, 1.0), vec3(1.0), ao);
	base *= mix(vec3(1.0), vec3(0.72, 0.83, 0.93), rain);
	base *= 1.0 + tuft * (world_n.y * 0.14 + (tooth - 0.5) * 0.15);
	// The upward faces already receive direct sun. Keep a matte canopy
	// and reduce the extra warm rim on the repeating rows of roof tiles.
	base *= mix(vec3(1.0), vec3(.73,.84,.97), daylight * tuft * max(world_n.y,0.0));
	base = mix(base, vec3(0.78, 0.88, 0.99) * (0.95 + fleck * 0.08), snow * 0.94);
	base *= 1.0 - .19 * snow * daylight;
	ALBEDO = base * ao * (1.0 + mix(.18,.035,daylight) * length(roll));
	ALBEDO *= mix(vec3(1.0), sun_patch(world_pos), exposure_to_weather * (1.0 - fire));
	// A soft cool bounce keeps the shape of each voxel in shadow.
	float shimmer = sin(TIME * 2.7 + world_pos.x * 3.7 + world_pos.z * 2.3) * 0.035;
	EMISSION = base * (vec3(.026,.036,.061) * (1.0 - 0.42 * night)
			+ fire * (0.76 - .25 * daylight + 1.93 * night + shimmer) + tuft * 0.044);
	ROUGHNESS = clamp(0.88 - 0.41 * surface.x - (0.30 + .10 * tooth) * rain + snow * 0.19, 0.28, 0.98);
	METALLIC = surface.x * 0.35;
	SPECULAR = 0.18 + 0.31 * surface.x + 0.14 * rain;
#ifdef HD2D_TRANSLUCENT
	ALPHA = card_opacity;
#endif
}
