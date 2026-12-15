shader_type canvas_item;
render_mode unshaded;

// Composited illustration and paper only. The player's original ink wash,
// per-page exposure, olive accent, and independent opacity stay upstream.
uniform sampler2D leaf : hint_screen_texture, repeat_disable, filter_linear;

float fleck(vec2 p) {
	vec3 f = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	f += dot(f, f.yzx + 33.33);
	return fract((f.x + f.y) * f.z) - 0.5;
}

void fragment() {
	vec2 p = UV * vec2(1280.0, 720.0);
	vec2 units = max(fwidth(p), vec2(0.001));
	vec3 src = textureLod(leaf, SCREEN_UV, 0.0).rgb;
	// A two-unit ink cell with the continuous original kept for hairlines.
	// Both the cell and the laid fibres are fixed to the physical page.
	vec2 cell = floor(p * 0.5);
	vec2 delta = (cell * 2.0 + 1.0 - p) / units;
	vec3 sample_ink = textureLod(leaf, SCREEN_UV + delta * SCREEN_PIXEL_SIZE, 0.0).rgb;
	float tone = dot(src, vec3(0.2126, 0.7152, 0.0722));
	float pigment = 1.0 - smoothstep(0.44, 0.90, tone);
	float line = smoothstep(0.18, 0.48, tone);
	vec3 printed = mix(src, sample_ink, (0.14 + 0.31 * line) * (0.55 + pigment * 0.45));
	// Build up the dark ink in irregular, stepped deposits. A scalar offset
	// leaves the fifth leaf's tiny green herb as the sole colour accent.
	float dot_ink = fleck(cell);
	float stepped = floor(tone * 9.0 + 0.5 + dot_ink * 0.7) / 9.0;
	printed += (stepped - tone) * 0.32 * pigment;
	printed -= vec3(0.040, 0.041, 0.037) * pigment * line;
	float fibre = fleck(floor(p / vec2(5.0, 1.0)));
	float stock = fleck(floor(p / vec2(2.0, 3.0)) + 19.0);
	printed += (0.019 * fibre + 0.014 * stock) * (1.0 - 0.67 * pigment);
	COLOR = vec4(printed, 1.0);
}
