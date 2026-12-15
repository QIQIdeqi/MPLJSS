shader_type canvas_item;
render_mode unshaded;

// Radii use the original chart coordinates. The housing and stars therefore
// meet the same index marks at any pointer-centred zoom.
uniform vec2 panel_size = vec2(880.0, 580.0);
uniform vec2 pivot = vec2(440.0, 290.0);
uniform float calibration = 0.5;

float grain(vec2 p) {
	vec3 z = fract(p.xyx * vec3(.1031,.11369,.13787));
	z += dot(z, z.yzx + 19.19);
	return fract((z.x + z.y) * z.z);
}

float scribe(float r, float mark, float width, float feather) {
	return 1.0 - smoothstep(width, width + feather, abs(r - mark));
}

float inset(float radius, float low, float high, float feather) {
	return smoothstep(low - feather, low, radius) * (1.0 - smoothstep(high, high + feather, radius));
}

void fragment() {
	vec2 paper = UV * panel_size;
	vec2 p = (paper - pivot) / calibration;
	float r = length(p);
	float px = 0.80 / calibration;
	vec2 axis = p / max(.001, r);
	float light = dot(axis, vec2(-.52, -.854));
	float angle = atan(p.y, p.x + 0.0001);
	float turn = angle / TAU;

	// Blue-black enamel, a rubbed centre and fine flecks suspended below it.
	float halo = 1.0 - smoothstep(40.0, 710.0, r);
	float sheen = .5 + .5 * cos(angle*3.0 + r*.004);
	vec3 ink = vec3(.024,.055,.091) + vec3(.036,.105,.123) * halo;
	ink += vec3(.013,.026,.031) * sheen * halo;
	ink += vec3(.017,.036,.046) * inset(r, 450.0, 512.0, 80.0);
	ink *= 1.0 - .175 * dot(UV-.5, UV-.5);
	float tooth = grain(floor(paper * .82));
	ink += (tooth - .5) * .017;
	vec2 cell = (paper - pivot*.09) / 27.0;
	vec2 tile = floor(cell);
	float seed = grain(tile);
	vec2 star = fract(cell) - vec2(.12) - .76 * vec2(grain(tile + .5), grain(tile - 2.12));
	float point = 1.0 - smoothstep(.004, .043 + .026 * step(.966, seed), length(star));
	float glint = .8 + .2 * sin(TIME * 1.1 + seed * 128.0);
	ink += vec3(.45,.66,.69) * point * step(.51, seed) * glint * (.26 + .47 * step(509.0, r));

	// Scribed construction arcs are deliberately thinner than every live link.
	float orbit = scribe(r, 152.0, .18, px) + scribe(r, 277.0, .25, px)
			+ scribe(r, 284.0, .18, px) + scribe(r, 478.0, .23, px);
	float fold = (fract(turn * 6.0) - .5) * TAU / 6.0;
	float petal = length(vec2(cos(fold), sin(fold)) * r - vec2(224.0, 0.0));
	orbit += scribe(petal, 186.0, .16, px);
	ink += vec3(.114,.097,.058) * orbit;
	float engraved = scribe(r, 303.0, .35, px) + scribe(r, 459.0, .35, px);
	ink += vec3(.165,.128,.071) * engraved * step(.67, fract(turn * 156.0));
	// Faint orbital guides remain outside the navigable links at full view.
	ink += vec3(.034,.054,.065) * (scribe(r, 605.0, .25, px) + scribe(r, 614.0, .15, px));

	// Turned bronze. Bright edges swap sides at the inner bevel, and tick
	// marks are cut through the dark recessed band between two polished lips.
	float glitter = pow(max(0.0, cos(2.0*angle - .92)), 12.0);
	float polish = pow(max(0.0, cos(2.0*angle - TIME * .23)), 43.0);
	vec3 metal = mix(vec3(.35,.20,.126), vec3(.83,.57,.31), .48 + .45*light);
	metal += vec3(.23,.26,.20) * (glitter + polish * .68) + .055 * (tooth - .5);
	vec3 edge = mix(vec3(.96,.76,.46), vec3(.68,.43,.25), .5-.5*light);
	ink *= 1.0 - .52 * inset(r, 504.0, 555.0, 10.0);
	ink = mix(ink, metal * .38, inset(r, 510.0, 546.0, px));
	ink = mix(ink, metal, inset(r, 512.0, 519.0, px));
	ink = mix(ink, edge, scribe(r, 514.0, .47, px));
	ink = mix(ink, vec3(.068,.121,.145), inset(r, 520.0, 540.0, px));
	float minor = abs(fract(turn * 180.0 + .5)-.5) * 18.5;
	float major = abs(fract(turn * 36.0 + .5)-.5) * 92.5;
	float mark = scribe(minor, 0.0, .25, px) * inset(r, 530.0, 539.0, px);
	mark = max(mark, scribe(major, 0.0, .61, px) * inset(r, 522.0, 539.0, px));
	ink = mix(ink, edge, mark * .88);
	ink = mix(ink, metal, inset(r, 541.0, 547.0, px));
	ink = mix(ink, edge, scribe(r, 544.0, .55, px));
	ink = mix(ink, metal*.65, scribe(r, 554.0, .3, px));
	ink = mix(ink, metal*.66, scribe(r, 502.0, .2, px));
	COLOR = vec4(ink, 1.0);
}
