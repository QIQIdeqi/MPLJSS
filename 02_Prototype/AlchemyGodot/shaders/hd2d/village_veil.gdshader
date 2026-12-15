shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform float card_opacity : hint_range(0.0, 1.0) = 1.0;
global uniform vec4 hd2d_weather;

float gate_rand(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1171, 0.1379));
	q += dot(q, q.yzx + 37.21);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 uv = (floor(UV * vec2(44.0, 66.0)) + 0.5) / vec2(44.0, 66.0);
	float border = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float t = TIME * 0.55;
	float contour = uv.x + 0.034 * sin(uv.y * 14.0 + 2.0 * t) + 0.052 * cos(uv.y * 6.0 + t);
	float stream = sin(contour * 24.0 + sin(uv.y * 4.0 + t) + t * 0.9);
	float mist = smoothstep(-0.95, 0.74, stream) * (0.4 + 0.6 * uv.y);
	float ribbon = smoothstep(0.86, 1.0, stream) * smoothstep(0.1, 0.9, uv.y);
	float glint = step(0.985, gate_rand(floor(uv * vec2(44.0, 66.0) + vec2(0.0, t * 6.0))));
	float rim = 1.0 - smoothstep(0.0, 0.19, border);
	vec3 tint = mix(vec3(0.016, 0.185, 0.219), vec3(0.19, 0.76, 0.69), mist);
	tint += vec3(0.24, 0.55, 0.46) * (rim + ribbon) + glint * vec3(0.58, 0.87, 0.75);
	ALBEDO = tint * (0.90 + hd2d_weather.y * 0.09);
	ALPHA = clamp(0.56 + mist * 0.30 + rim * 0.26 + ribbon * 0.14 + glint * 0.24, 0.0, 1.0) * card_opacity;
}
