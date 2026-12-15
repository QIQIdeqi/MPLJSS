shader_type canvas_item;
render_mode unshaded;

// A feathered reserve local to the letters. It inherits opacity from its
// native Label, so the two cue buffers and their reserves fade together.
uniform float width = 320.0;

void fragment() {
	vec2 p = floor(UV * vec2(width, 86.0));
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	float grain = fract((q.x + q.y) * q.z) - 0.5;
	float fibres = sin(p.y * 1.73) + sin(p.y * 3.8 + p.x * 0.05);
	float end = min(p.x, width - p.x);
	float taper = smoothstep(1.0, 42.0, end + grain * 8.0 + fibres * 2.0);
	float h = abs(p.y - 43.0) + grain * 4.0 + sin(p.x * 0.033);
	COLOR.a *= taper * (1.0 - smoothstep(9.0, 41.0, h)) * (0.98 + grain * 0.05);
}
