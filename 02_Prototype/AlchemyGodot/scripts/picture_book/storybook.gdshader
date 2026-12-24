shader_type canvas_item;
render_mode unshaded;

// Book coordinates match the illustration, even in a window wider than the page.
uniform bool paper = false;
uniform vec2 paper_scale = vec2(1.0);
uniform float turn : hint_range(0.0, 1.0) = 0.0;
const vec2 SIZE = vec2(1280., 720.);
const float EDGE = 1238.;

vec3 stock(float grain, vec2 p) {
	float r = clamp((length(p - vec2(635., 375.)) - 85.) / 705., 0., 1.);
	vec3 base = mix(vec3(1., .902, .733), vec3(.886, .729, .537), min(1., r / .68));
	base = mix(base, vec3(.553, .384, .251), max(0., (r - .68) / .32));
	// Keep the paper's grain still while the illustration fades.
	base += (grain - .9) * .4;
	if (p.x >= EDGE) {
		float edge = mod(p.x - EDGE - sin(p.y * .009), 7.5);
		base *= .35 + .65 * smoothstep(.4, 3., edge);
	}
	return base;
}

vec3 paper_turn(float grain, vec2 p) {
	vec3 base = stock(grain, p);
	if (turn <= 0. || turn >= 1.) {
		return base;
	}
	// Lift the lower right corner. Only the reverse of the blank sheet is reflected.
	float slope = .038 + .62 * (1. - turn) * (1. - turn);
	vec2 hinge = vec2(EDGE * (1. - turn) - slope * SIZE.y * turn, SIZE.y);
	vec2 normal = normalize(vec2(1., slope));
	float d = dot(p - hinge, normal);
	float width = 28. + 125. * sin(PI * turn);
	if (d >= 0.) {
		return mix(base, vec3(.21, .10, .03), .55 * (1. - smoothstep(0., width, d)) * (1. - .5 * smoothstep(0., .23 * width, d)));
	}
	vec2 back = p - 2. * d * normal;
	float beyond = max(back.x - EDGE, back.y - SIZE.y);
	if (beyond > 0.) {
		return mix(base, vec3(.18, .09, .03), .44 * (1. - smoothstep(0., 30., beyond)));
	}
	vec3 folded = stock(grain, back);
	float curl = 1. + d / (1.7 * width);
	folded = mix(folded, vec3(.57, .31, .12), .18 * smoothstep(0., .54, curl));
	folded = mix(folded, vec3(1., .96, .86), .85 * smoothstep(.54, .98, curl));
	return mix(folded, vec3(.66, .43, .24), .65 * smoothstep(.98, 1., curl));
}

void fragment() {
	vec2 uv = paper ? (UV - .5) * paper_scale + .5 : UV;
	vec3 c = COLOR.rgb;
	if (paper) {
		c = paper_turn(c.r, uv * SIZE);
	} else {
		c = .99 * mix(vec3(dot(c, vec3(.2126, .7152, .0722))), c, .78);
	}
	float radius = length((uv - vec2(.5, .53)) / vec2(.68, .76));
	c = mix(c, vec3(1., .918, .71), .08 * (1. - smoothstep(.18, .48, radius)));
	float vignette = .18 * smoothstep(.36, .69, radius) + .80 * smoothstep(.65, 1.11, radius);
	float side = .73 * (1. - smoothstep(-.012, .066, uv.x)) + .44 * smoothstep(.92, 1.015, uv.x);
	c = mix(c, vec3(.10, .043, .017), 1. - (1. - vignette) * (1. - side));
	if (paper && (any(lessThan(uv, vec2(0.))) || any(greaterThan(uv, vec2(1.))))) {
		c = vec3(.055, .027, .012);
	}
	COLOR = vec4(c, COLOR.a);
}
