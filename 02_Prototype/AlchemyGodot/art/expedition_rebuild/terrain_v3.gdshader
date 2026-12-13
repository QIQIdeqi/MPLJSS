shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
uniform sampler2D cartography : filter_linear, repeat_disable;
uniform sampler2D meadow : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stones : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D planks : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 field_size = vec2(30.0,30.0);
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 f = fract(p);
	vec2 u = f*f*(3.0-2.0*f);
	vec2 a = floor(p);
	return mix(mix(hash(a),hash(a+vec2(1,0)),u.x),mix(hash(a+vec2(0,1)),hash(a+vec2(1,1)),u.x),u.y);
}
vec3 mute(vec3 value, float amount) {
	return mix(value, vec3(dot(value,vec3(.2126,.7152,.0722))),amount);
}
void fragment() {
	vec4 mask = texture(cartography, clamp(world_xz/field_size, vec2(0.0), vec2(1.0)));
	float clod = noise(world_xz * 4.9) - 0.5;
	float shadewarp = 0.16 * (noise(world_xz * 1.95) - 0.5) + 0.14 * clod;
	float walk = smoothstep(.41, .56, mask.r + shadewarp * 0.15);
	float hall = smoothstep(.22, .64, mask.g);
	float board = smoothstep(.46,.84,mask.a) * walk;
	float ripple = sin(world_xz.y * 12.0 + world_xz.x*1.5 + sin(world_xz.x*3.0-TIME*.47)*2.0-TIME*.8);
	vec3 grass = mute(texture(meadow, world_xz/2.4).rgb,.28);
	vec3 grit = mute(texture(dirt, world_xz/2.9).rgb,.47);
	vec3 stone = mute(texture(stones, world_xz/1.8).rgb,.64);
	vec3 wood = mute(texture(planks, world_xz/.8).rgb,.44);
	vec3 turf = mix(grass * vec3(.67,.76,.64),grit * vec3(.76,.72,.63),
		smoothstep(.12,.74,mask.b + shadewarp*.30) * .81 + .08);
	float wet = smoothstep(.18,.50,mask.a) * (1.0 - walk);
	vec3 outside = mix(grass * vec3(.28,.40,.37), vec3(.052,.115,.112) * (1.0+ .48*max(ripple,0.0)*noise(world_xz*4.0)),wet);
	outside = mix(outside, vec3(.011,.018,.023) * (0.63 + .26*noise(world_xz*1.4)),hall);
	vec3 inside = mix(turf, stone * vec3(.37,.41,.51),hall * .95);
	inside = mix(inside,wood*vec3(.70,.64,.58),board*.90);
	vec3 base = mix(outside, inside,walk);
	base *= 0.89 + .20 * noise(world_xz * .55) + .11 * clod;
	ALBEDO = base;
	EMISSION = base * vec3(.38,.43,.44) * mix(1.0,.50,hall);
	SPECULAR = .13;
	ROUGHNESS = 1.0;
}
