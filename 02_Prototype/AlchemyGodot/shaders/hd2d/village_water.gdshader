shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D bank_reflection : source_color, filter_linear, repeat_disable;
uniform bool near_dock = true;
global uniform vec4 hd2d_weather;
#include "res://shaders/hd2d/open_sky.gdshaderinc"
#include "res://shaders/hd2d/raindrops.gdshaderinc"
varying vec2 ground_xz;

void vertex() {
	ground_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float pebble(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1731,0.1193,0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	// Hold open-water colours in world space. Highlights travel downstream in
	// short broken strokes; the opaque surface still writes the true DOF depth.
	vec2 cell = floor(ground_xz * 38.0);
	vec2 grid = (cell + 0.5) / 38.0;
	float shore = abs(UV.y * 2.0 - 1.0);
	float drift = hd2d_sun.w * (0.28 + 0.13 * hd2d_weather.z);
	float angle = grid.x * 0.93 + grid.y * 0.36 - drift;
	float ripple = sin(angle * 17.0 + sin(grid.y * 34.0) * 1.33);
	float wave = cos(angle * 9.0 - grid.y * 36.0);
	float shallows = smoothstep(0.24, 1.0, shore + wave * 0.06);
	float bed = pebble(floor(grid * 5.5)) * 0.55 + pebble(floor(grid * 12.5)) * 0.45;
	vec3 blue = mix(vec3(0.006, 0.065, 0.099), vec3(0.021, 0.241, 0.229), shallows);
	vec3 water = blue * (0.80 + 0.29 * bed + 0.075 * ripple);
	float wet_edge = smoothstep(0.78, 1.01, shore + ripple * 0.06);
	float stroke = step(0.86, pebble(floor(vec2((cell.x - drift * 18.0) / 3.0, cell.y))));
	float foam = wet_edge * (0.20 + stroke * 0.44) + stroke * smoothstep(0.5, 1.55, ripple + wave) * 0.36;
	// Broken crests fan downstream from the spring and the mill wheel.
	vec2 spring = (grid - vec2(-14.99,-.14))*vec2(.82,1.28);
	vec2 wheel = (grid - vec2(-7.12,2.03))*vec2(.92,1.20);
	float pool = min(length(spring),length(wheel)*1.46);
	float breaker = sin(28.0*pool - drift*18.0 + ripple*.76);
	float froth = (1.0-smoothstep(.18,.96,pool))*(.33+.42*step(.63,breaker)+.24*stroke);
	foam = min(1.,foam+froth);
	water += vec3(.018,.129,.094)*froth;
	float spark = smoothstep(1.45, 1.96, ripple + wave) * stroke;
	vec4 reflection = vec4(0.0);
	float gold = 0.0;
	float night = hd2d_weather.y;
	if (near_dock) {
		vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		vec2 wiggle = vec2(sin(grid.y * 24.0 + drift * 1.9) + wave * 0.5, ripple);
		uv += wiggle * vec2(2.4, 1.6) * (1.0 + hd2d_air.x) / VIEWPORT_SIZE;
		reflection = texture(bank_reflection, uv);
		// Wind breaks the real window reflections into vertical strings.
		// Only high-chroma warm areas in the mirror can light the water.
		if (night > .05 && hd2d_air.y > .45) {
			vec2 tail = vec2(0.0, .04 + .022 * ripple);
			vec4 up = texture(bank_reflection,uv + tail);
			vec4 down = texture(bank_reflection,uv - tail);
			vec3 lamp = max(reflection.rgb, max(up.rgb * up.a, down.rgb * down.a) * .72);
			gold = smoothstep(.19,.57,lamp.r - lamp.b * 1.24) * (.23 + .86 * stroke + .14 * wave);
		}
	}
	float drops = rain_splashes((floor(ground_xz * 62.0) + .5) / 62.0);
	float weight = reflection.a * (0.67 - foam * 0.36) * (1.0 - .38 * drops);
	vec3 sky = mix(vec3(0.95,0.75,0.36), vec3(.29,.49,.81), night);
	float shine = spark * (1.0 - .83 * hd2d_air.z);
	ALBEDO = (water + vec3(0.32, 0.49, 0.38) * foam) * (1.0 - weight)
			* sun_patch(vec3(grid.x,-.13,grid.y));
	EMISSION = water * (0.22 + 0.18 * night) * (1.0 - weight)
			+ reflection.rgb * vec3(0.69, 0.84, 0.83) * weight
			+ vec3(1.32,.52,.088) * gold * night
			+ sky * shine + foam * vec3(0.18, 0.28, 0.26) * (1.0 - night * .72)
			+ vec3(.21,.39,.48) * drops;
	ROUGHNESS = 0.37;
	SPECULAR = 0.48;
}
