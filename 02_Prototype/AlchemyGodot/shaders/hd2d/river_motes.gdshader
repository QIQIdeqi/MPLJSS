shader_type spatial;
render_mode unshaded, cull_back;

global uniform vec4 hd2d_sun;
global uniform vec4 hd2d_weather;
global uniform vec4 hd2d_air;
instance uniform float card_opacity = 1.0;
uniform bool spray = false;
varying vec3 tint;

void vertex() {
	float clock = hd2d_sun.w;
	float night = hd2d_weather.y;
	float density = hd2d_air.y;
	vec3 seed = INSTANCE_CUSTOM.yzw;
	float t = fract(INSTANCE_CUSTOM.x + clock * (spray ? 1.35 : .177));
	float size = step(seed.z * .90,density);
	vec3 travel;
	if (spray) {
		// Parabolic droplets rise from the pool and settle back into it.
		travel = vec3(.74 * (seed.x - .5) + (seed.y - .5) * t * .42,
				(.13 + seed.z*.22)*4.*t*(1.-t), .08 + seed.y * t * .51);
		size *= (.022+.048*seed.y) * smoothstep(0.,.14,1.-t);
		tint = mix(vec3(.64,.98,.929),vec3(.22,.55,.61),night);
	} else {
		float phase = clock*1.57 + seed.y * 26.;
		travel = vec3((seed.x-.5)*2.56+.19*cos(phase), .18 + .66*seed.z + .15*sin(phase),
				(seed.y-.5)*1.24 + .12*sin(phase*.81));
		size *= .036*night*smoothstep(.22,.8,sin(t*3.14159))*(1.-hd2d_air.x);
		tint = vec3(1.95,1.58,.31) * (1.17+.59*sin(phase));
	}
	VERTEX = VERTEX*size + travel;
}

void fragment() {
	// Same coverage as the rock. Keep the stream in the opaque depth pass.
	if (card_opacity < 1. && fract(dot(floor(FRAGCOORD.xy), vec2(.75488, .56984))) > card_opacity) {
		discard;
	}
	ALBEDO = tint;
}
