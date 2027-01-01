// Original workshop plates, 432 units per quadrant of seals.svg.
// Whole turns at Godot's 3600 s TIME wrap. Only the imprints rotate.
uniform sampler2D seals : source_color, filter_linear, repeat_disable;

vec3 imprint(vec3 base, vec2 pos, vec2 center, float radius, vec2 cell, float angle, float amount) {
	vec2 q = (pos - center) * (199.0 / radius);
	if (dot(q, q) > 205.0 * 205.0) {
		return base;
	}
	float c = cos(angle), s = sin(angle);
	q = mat2(vec2(c, -s), vec2(s, c)) * q;
	vec4 ink = texture(seals, (cell + 0.5 + q / 432.0) * 0.5);
	float d = length(q - vec2(57.0, -29.0)) / 288.0;
	float wear = 0.36 + 0.63 * smoothstep(0.0, 0.35, d)
		- 0.27 * smoothstep(0.35, 0.53, d) - 0.48 * smoothstep(0.53, 0.62, d)
		+ 0.68 * smoothstep(0.62, 0.83, d) - 0.76 * smoothstep(0.83, 1.0, d);
	return mix(base, ink.rgb, amount * wear * ink.a);
}

// Use screen space on every surface so clipped panels and stacked menus
// sample the same rotating stamp. Preserve the circles on ultrawide displays.
vec3 workshop_seals(vec3 base, vec2 uv, vec2 pixel_size) {
	vec2 screen = 1.0 / pixel_size;
	vec2 extent = vec2(1440.0, 810.0);
	vec2 scale = screen / extent;
	vec2 canvas = screen / min(scale.x, scale.y);
	vec2 pos = uv * canvas;
	float phase = TIME * TAU / 3600.0;
	base = imprint(base, pos, vec2(156.0,-66.0), 263.0, vec2(0.0), -0.39 + 24.0*phase, 0.088);
	base = imprint(base, pos, vec2(-34.0,194.0), 112.0, vec2(1.0,0.0), 0.19 - 40.0*phase, 0.054);
	base = imprint(base, pos - vec2(0.0,canvas.y), vec2(318.0,47.0), 139.0, vec2(0.0,1.0), 0.68 + 30.0*phase, 0.071);
	base = imprint(base, pos - canvas, vec2(29.0,-247.0), 297.0, vec2(1.0), 0.49 - 20.0*phase, 0.077);
	return base;
}
