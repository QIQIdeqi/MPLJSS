shader_type canvas_item;
render_mode unshaded;

uniform float clock = 0.0;
uniform float swing = 0.0;
uniform float focus = 0.0;
uniform float filled = 1.0;
uniform float available = 1.0;

void fragment() {
	vec4 glass = texture(TEXTURE, UV);
	float y = UV.y;
	// Keep both sloping walls and the bronze foot in place while the meniscus travels.
	float wall = max(0.105, 0.107 + (y - 0.32) * 0.62);
	float across = (UV.x - 0.5) / wall;
	float interior = 1.0 - smoothstep(0.78, 0.93, abs(across));
	float liquid = smoothstep(0.38,0.49,y) * (1.0 - smoothstep(0.58,0.92,y)) * interior;
	float wave = sin(clock*2.15 + across*2.4) * (0.009 + 0.013*focus);
	wave += across*(cos(clock*2.15)*0.012 - swing*0.40);
	vec4 fluid = texture(TEXTURE, vec2(UV.x, y - liquid*wave));
	vec3 tint = mix(glass.rgb, fluid.rgb, interior);
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		float t = fract(clock*(0.25+0.06*n) + n*0.36);
		vec2 p = vec2(0.39+n*0.105+0.016*sin(t*5.0+n), 0.86-0.29*t);
		float ring = abs(length((UV-p)*vec2(0.75,1.0))-0.011);
		tint += vec3(0.39,0.34,0.23)*(1.0-smoothstep(0.001,0.006,ring))*sin(t*3.14159)*filled;
	}
	float grey = dot(tint,vec3(0.3,0.59,0.11));
	tint = mix(vec3(grey*0.74),tint,available);
	float alpha = glass.a*(1.0-0.67*(1.0-filled)*interior*smoothstep(0.38,0.50,y));
	COLOR = vec4(tint,alpha);
}
