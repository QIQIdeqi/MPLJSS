shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
global uniform vec4 hd2d_sun;
global uniform vec4 hd2d_weather;
global uniform vec4 hd2d_air;
uniform vec4 base : source_color = vec4(1.0,.83,.35,1.0);
uniform vec4 accent : source_color = vec4(1.0,.95,.67,1.0);
uniform float leaf_size = 1.;
varying vec4 pigment;

mat2 turn(float radians_value) {
	float c = cos(radians_value);
	float s = sin(radians_value);
	return mat2(vec2(c,s),vec2(-s,c));
}

void vertex() {
	// Each seed travels in world space, wrapping outside the visible side of
	// the camera. The clock pauses with the scene. No CPU particle simulation.
	float t = hd2d_sun.w;
	float phase = INSTANCE_CUSTOM.z;
	float seed = INSTANCE_CUSTOM.w;
	float cycle = fract(phase + t * (.06 + .067 * seed));
	float swing = t * (.85 + .85 * phase) + seed * 74.;
	float night = hd2d_weather.y;
	float glow = .5 + .5 * sin(t * 3.0 + seed * 71.);
	vec2 cell = vec2(16.,14.);
	vec2 wind = vec2(t * .18 + .28 * sin(swing), .25 * cos(swing * .71) + .046 * t);
	vec2 relative = mod(INSTANCE_CUSTOM.xy * cell - MODEL_MATRIX[3].xz + wind, cell) - cell * .5;
	float min_height = .07;
	float height = min_height + mix(2.74 * (1.0 - cycle), .76 + .49 * sin(swing), night);
	float edge = (1.0 - smoothstep(6.,7.9,abs(relative.x))) * (1. - smoothstep(5.,6.93,abs(relative.y)));
	float life = smoothstep(0.,.12,cycle) * (1. - smoothstep(.85,1.,cycle));
	float center = smoothstep(.62,1.84,length(relative));
	float size = mix(leaf_size, .78, night) * mix(.025, .052, phase);
	vec3 v = VERTEX * size;
	v.xy = turn(.7 * sin(swing) + .31) * v.xy;
	v.yz = turn(swing * 1.7) * v.yz;
	v.xz = turn(phase * TAU + t * .7) * v.xz;
	VERTEX = v + vec3(relative.x, height, relative.y);
	float depth = -(MODELVIEW_MATRIX * vec4(VERTEX,1.)).z;
	vec3 day_color = mix(base.rgb,accent.rgb,step(.35,seed)) * (.75 + hd2d_sun.z * .91);
	vec3 fly = vec3(2.6,2.05,.64) * (.83 + glow);
	float opacity = mix(.72, .32 + .65 * glow, night);
	// Follow continuous cloud and thaw values before the batch is culled.
	opacity *= 1.0 - smoothstep(0.0, .32, hd2d_air.z);
	opacity *= 1.0 - smoothstep(.08, .22, hd2d_weather.x);
	pigment = vec4(mix(day_color,fly,night),opacity * life * center * edge * smoothstep(1.82,3.9,depth));
}

void fragment() {
	ALBEDO = pigment.rgb;
	ALPHA = pigment.a;
}
