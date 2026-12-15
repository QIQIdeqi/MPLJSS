shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back;

global uniform vec4 hd2d_sun;
global uniform vec4 hd2d_weather;
global uniform vec4 hd2d_air;
instance uniform float card_opacity = 1.0;
varying vec4 vapour;

void vertex() {
	float phase = dot(MODEL_MATRIX[3].xz, vec2(.38,.57));
	float t = hd2d_sun.w;
	float age = fract(INSTANCE_CUSTOM.x + phase + t * .34);
	float pulse = sin(4.2 * age - t * 1.28 + phase);
	float expansion = (.065 + .144 * age) * (.57 + .67 * INSTANCE_CUSTOM.w);
	float breeze = .33 + .067 * sin(t * 1.8 + phase) + .25 * hd2d_air.z;
	vec3 offset = vec3(age * age * breeze, age * .91, .068 * age * pulse);
	offset.xz += (INSTANCE_CUSTOM.yz - .5) * (age * .27 + .06);
	// Rotate the drift back into the flue's basis. Wind is global even
	// when the house has been turned to follow an irregular street.
	VERTEX = VERTEX * expansion + transpose(mat3(MODEL_MATRIX)) * offset;
	float density = smoothstep(0.,.14,age) * (1. - smoothstep(.16,.98,age));
	float setting = smoothstep(.3,.75,hd2d_air.y);
	vec3 colour = mix(vec3(.81,.73,.62), vec3(.12,.17,.26), hd2d_weather.y);
	float near_fade = smoothstep(1.85,3.8,-(MODELVIEW_MATRIX * vec4(VERTEX,1.0)).z);
	vapour = vec4(colour, density * .146 * card_opacity * setting * hd2d_air.w * near_fade);
}

void fragment() {
	ALBEDO = vapour.rgb;
	ALPHA = vapour.a;
}
