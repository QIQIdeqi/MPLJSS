// .xy projects local heights to a fixed ground plane along the key light.
// .z is direct irradiance (with weather, moon and quality already applied).
// .w advances in game time, so cloud cover also pauses with the world.
global uniform vec4 hd2d_sun;

float sky_gap(vec3 position) {
	vec2 p = position.xz - position.y * hd2d_sun.xy;
	p += hd2d_sun.w * vec2(.109, -.052);
	float cover = sin(dot(p, vec2(.81,.42)) + 1.37 * sin(p.y * .53))
			+ .61 * sin(dot(p, vec2(.25,-.91)) + .66 * sin(p.x * .78))
			+ .26 * sin(dot(p, vec2(2.1, .83))) * cos(p.y * 1.72);
	return smoothstep(-.47, .97, cover);
}

vec3 sun_patch(vec3 position) {
	if (hd2d_sun.z <= 0.001) {
		return vec3(1.0);
	}
	// Cloud cover filters the key. A gap should not relight a sunlit face.
	vec3 light = mix(vec3(.74,.81,.91), vec3(1.0), sky_gap(position));
	return mix(vec3(1.0), light, hd2d_sun.z);
}
