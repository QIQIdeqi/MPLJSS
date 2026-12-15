shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
global uniform vec4 hd2d_weather;
varying flat vec2 style;

void vertex() {
	style = INSTANCE_CUSTOM.xy;
}

void fragment() {
	float kind = style.x;
	float t = style.y;
	vec2 uv = UV * 2.0 - 1.0;
	vec3 dye = COLOR.rgb;
	float opacity = COLOR.a;
	if (kind < 0.5) {
		// A short faceted chip. The dark lower plane survives bright meadows.
		vec2 q = abs(floor(uv * vec2(6.0,3.0)) + 0.5) / vec2(6.0,3.0);
		float d = q.x + q.y * 0.92;
		if (d > 1.0) { discard; }
		dye *= uv.y > 0.0 && d > 0.57 ? vec3(0.26,0.28,0.39) : vec3(1.38);
		opacity *= 1.0-smoothstep(0.48,1.0,t);
	} else if (kind < 1.5) {
		// A patch of reflected light. No bright ring,
		// bloom pass, extra point lights or screen-space flash.
		vec2 q = (floor(uv*16.0)+0.5)/16.0;
		float falloff = max(0.0,1.0-dot(q,q)/(0.44 + 0.56*smoothstep(0.0,.64,t)));
		float wet = hd2d_weather.z;
		dye *= mix(1.64,1.12,hd2d_weather.y);
		opacity *= falloff*falloff * (0.54+0.10*wet) * (1.0 - smoothstep(.13,1.0,t));
	} else if (kind < 2.5) {
		// Disconnected gilded chevrons sit at the feet of an elite or boss.
		// They never close to imply a circular attack or a collision radius.
		vec2 q = abs((floor(uv*28.0)+0.5)/28.0);
		float x = max(q.x,q.y);
		float y = min(q.x,q.y);
		float d = abs(x+y*0.74-0.88);
		if (y > 0.24 || x < 0.58 || d > 0.109) { discard; }
		dye = d > 0.058 ? vec3(0.061,0.026,0.037) : mix(dye,vec3(1.0,0.91,0.58),step(y,0.069));
		opacity *= 0.91;
	} else {
		vec2 q = (floor(uv * vec2(12.0,6.0))+0.5)/vec2(12.0,6.0);
		float d = abs(q.x-0.35) * (q.x < 0.35 ? 0.65 : 1.49) + abs(q.y);
		if (d > 0.98) { discard; }
		dye = d > 0.72 ? vec3(0.028,0.086,0.16) : (d < 0.36 ? vec3(0.87,1.10,1.20) : dye);
	}
	ALBEDO = dye;
	ALPHA = opacity;
}
