// distillery_acid.gd supplies the dimensions in combat pixels, including
// seven extra pixels around the film and one bead around the airborne path.
uniform vec4 shape;
uniform vec4 timing;
// shape.w selects the artwork. Pool numbers and zero use acid_film.
const int DROP = -1;
const int VENT = -2;
const int LANDING = -3;
const int JET = -4;

// Keep the palette consistent between the linear world and the canvas.
uniform vec4 ink : source_color = vec4(0.018, 0.124, 0.102, 1.0);
uniform vec4 body : source_color = vec4(0.13, 0.64, 0.33, 1.0);
uniform vec4 lime : source_color = vec4(0.745, 1.0, 0.19, 1.0);
uniform vec4 shine : source_color = vec4(0.965, 1.0, 0.675, 1.0);

// The head travels the entire arc in FLIGHT. The thin tail lifts off after
// launch, breaking into beads as it catches up with the falling head.
vec4 acid_jet(vec2 uv) {
	float span = shape.x;
	float height = shape.y;
	float bead = shape.z;
	float flight = timing.x;
	vec2 p = vec2(uv.x, 1.0 - uv.y) * (shape.xy + 2.0 * bead) - bead;
	p = floor(p / 1.5 + 0.5) * 1.5;
	float u = clamp(p.x / span, 0.0, flight);
	vec2 delta = p - vec2(span * u, 4.0 * height * u * (1.0 - u));
	// Compensate for slope so the sides of the arc stay as thick as the top.
	float slope = 4.0 * height * (1.0 - 2.0 * u) / span;
	u = clamp(u + dot(delta, vec2(1.0, slope)) / (span * (1.0 + slope * slope)), 0.0, flight);
	delta = p - vec2(span * u, 4.0 * height * u * (1.0 - u));
	float behind = (flight - u) / (0.65 - 0.40 * flight);
	float ripple = sin(behind * 14.0 + timing.z * 3.0);
	float head = 1.0 - smoothstep(0.0, 0.15, behind);
	float width = bead * mix(0.47 + 0.16 * ripple, 0.85, head) * (1.0 - smoothstep(0.30, 1.0, behind));
	float dist = length(delta);
	if (dist >= width) { return vec4(0.0); }
	float edge = width - dist;
	float reflection = dot(delta, normalize(vec2(-slope, 1.0))) / width;
	vec3 color = mix(body.rgb, lime.rgb, smoothstep(0.0, 2.0, edge));
	if (reflection > 0.12 && reflection < 0.74 && ripple > -0.72) { color = shine.rgb * 1.38; }
	return vec4(color, timing.y * 0.96);
}

// The fast splash and the slow erosion share one wet silhouette. Sample
// neighbouring lattice corners so patches break up without a scrolling tile.
float acid_noise(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 cell = floor(p);
	vec4 h = dot(cell, vec2(0.1031, 0.11369)) + vec4(0.0, 0.1031, 0.11369, 0.21679);
	h = fract(h);
	h *= h * 31.73 + 16.87;
	h = fract(h * (h + 7.13));
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

// Gas trapped under the film lifts a bright dome, leaving a dark pinhole
// and a broken ripple on collapse. No particle nodes per surface bubble.
vec3 acid_foam(vec2 p, float clock) {
	vec2 grid = p / 36.0;
	vec2 cell = floor(grid);
	vec2 seed = fract(sin(vec2(dot(cell, vec2(12.7, 37.1)), dot(cell, vec2(64.3, 11.7)))) * 421.7);
	float t = fract(clock * (0.59 + seed.x * 0.8) + seed.y);
	vec2 q = (fract(grid) - 0.5) * 36.0 - (seed - 0.5) * 12.0;
	if (t < 0.22 || dot(q,q) > 144.0) { return vec3(0.0); }
	float pop = smoothstep(0.69,1.0,t);
	float radius = (2.1 + 3.65 * seed.y) * smoothstep(0.22,0.65,t) + 4.0 * pop;
	q.y += 0.21 * radius * (1.0 - pop);
	float d = length(q) - radius;
	float light = step(q.y + q.x * 0.63, -0.19 * radius);
	float wall = (1.0 - smoothstep(0.34,1.52,abs(d))) * (0.28 + 0.72 * light);
	float glint = 1.0 - smoothstep(0.76,1.8,length(q + radius * vec2(0.3,0.37)));
	float dome = step(d,0.0) * (1.0 - smoothstep(0.68,0.77,t));
	return vec3(max(wall,glint*dome), dome, light*dome) * (1.0-pop) * smoothstep(0.22,0.35,t);
}

vec4 acid_film(vec2 uv) {
	float radius = shape.x;
	float lane = shape.y;
	float hole = shape.z;
	int style = int(shape.w);
	float age = timing.x;
	float seed = timing.w;
	vec2 p = (uv * 2.0 - 1.0) * vec2(radius + lane + 7.0, radius + 7.0);
	if (hole > 0.0 && dot(p,p) < hole*hole) { return vec4(0.0); }
	float pixel = 1.55;
	p = (floor(p/pixel) + 0.5)*pixel;
	float r = length(vec2(max(abs(p.x) - lane, 0.0),p.y));
	if (r > radius + 4.5 || r < hole) { return vec4(0.0); }

	float clock = floor(age * 22.0) / 22.0;
	float boil = style == 88 ? 1.0 : 0.0;
	float drain = style == 89 ? smoothstep(0.62, 0.97, timing.y) : 0.0;
	float dry = style == 0 ? 0.0 : 1.0 - timing.z;
	vec2 q = p + vec2(13.0,21.0)*seed;
	float creep = style == 86 ? 23.0 : 2.5;
	float wet = acid_noise(q * 0.041 + vec2(0.16,-0.25)*clock);
	float detail = acid_noise(q * 0.108 + wet * 0.91 + 0.08*clock);
	float variation = 0.66*wet + 0.34*detail;
	float depth = radius-r;
	float rag = min(radius*0.32,23.0);
	float bank = depth + clamp((variation-0.65)*rag*1.72,-rag,3.5);
	if (hole > 0.0) { bank = min(bank,r-hole-1.0-4.5*detail); }
	// An immediate translucent stain marks the full damage area while the
	// thicker fluid races across it. Do not paint over the centre of #84.
	float fill = 1.0 - pow(1.0-clamp(age/(lane > 0.0 ? 0.19 : 0.255),0.0,1.0),1.65);
	float front = (radius + lane - hole) * fill + hole - length(p);
	bank = min(bank,front + (variation-0.5)*rag*1.86 + 10.0*fill);
	float stain = smoothstep(-0.5,3.0,depth) * (hole > 0.0 ? smoothstep(0.0,3.0,r-hole) : 1.0);

	bank = min(bank, (variation + 0.18 - dry)*70.0);
	if (bank < -1.0) {
		float bead = smoothstep(0.57,0.82,acid_noise(q*0.13+0.13)) * step(-5.5,front) * step(-1.0,depth) * step(-16.0,bank);
		return vec4(mix(ink.rgb,lime.rgb,0.78*bead), timing.z*(0.29*stain+0.64*bead));
	}

	// A dark meniscus under a broken citrus-coloured lip, with only narrow
	// reflections inside. Keep the masonry legible under the clear centre.
	vec2 flow = q + vec2(clock*creep,-clock*2.4);
	float body_wave = acid_noise(flow*0.026 + vec2(wet,detail*0.18)*0.68);
	float glint = smoothstep(0.31,0.69,detail + (body_wave-0.5)*0.52);
	float lip = (1.0-smoothstep(0.66,2.5,abs(bank-3.1))) * (0.14+0.86*glint);
	float path = body_wave + wet*0.28 + detail*0.085;
	float braid = (1.0-smoothstep(0.006,0.034,abs(path-0.68))) * smoothstep(0.26,0.65,wet);
	float edge = 1.0 - smoothstep(1.0,10.0,bank);
	float froth = smoothstep(0.51,0.91,wet + 0.27*detail) * (1.0-smoothstep(4.0,28.0,bank));
	float rush = edge * (1.0-smoothstep(0.06,0.27,age));
	vec3 foam = acid_foam(q+vec2(5.0,12.0),clock*(1.18+boil*1.72+drain));
	float crest = max(max(lip,foam.x),max(braid*0.66,rush*glint));
	float shade = 0.37 + 0.47*body_wave + 0.14*step(0.55,wet);
	vec3 color = mix(ink.rgb,body.rgb,shade);
	color = mix(color,lime.rgb,0.08*boil+0.15*drain+0.28*rush+0.15*edge+0.38*froth+0.13*smoothstep(0.64,0.78,body_wave));
	color = mix(color,ink.rgb,foam.y*0.55);
	color = mix(color,lime.rgb,foam.z*0.67);
	color = mix(ink.rgb,color,smoothstep(-0.51,1.5,bank));
	color = mix(color,lime.rgb,smoothstep(0.09,0.76,crest));
	color = mix(color,shine.rgb*1.15,smoothstep(0.78,1.0,crest));
	float opacity = 0.50 + 0.10*wet + 0.17*edge + 0.11*boil;
	opacity = mix(opacity,0.97,max(crest,foam.y));
	return vec4(color,timing.z * opacity * smoothstep(-1.0,0.0,bank));
}

// The droplets turn with their velocity, stretching on descent.
// A single silhouette replaces the clipped square at the tail of #87.
vec4 acid_drop(vec2 uv) {
	vec2 p = (floor(uv*14.0)+0.5)/7.0-1.0;
	p.x *= 1.0 - min(p.y,0.0) * 1.2;
	float d = length(p);
	if (d > 0.93) { return vec4(0.0); }
	vec3 c = mix(ink.rgb,body.rgb,step(d,0.79));
	c = mix(c,lime.rgb,step(d+p.x*0.26+p.y*0.18,0.59));
	if (length(p+vec2(0.28,0.25)) < 0.23) { c = shine.rgb*1.4; }
	return vec4(c,timing.z);
}

// Upright, camera-facing vents. The bubble breaks first, then two small
// wisps curl up and dissolve. Their feet stay at the same world position.
vec4 acid_vent(vec2 uv) {
	float t = timing.x;
	float seed = timing.w;
	vec2 p = floor(vec2(uv.x-0.5,0.85-uv.y)*vec2(24.0,32.0))+0.5;
	float release = smoothstep(0.28,0.39,t);
	float lift = clamp((t-0.30)*1.6,0.0,1.0);
	float altitude = 24.0*lift;
	float tip = p.y/24.0;
	float dx = p.x - 3.2*tip - sin(tip*9.0 - lift*4.0 + seed)*(1.0+2.4*tip);
	float cloud = 1.0-smoothstep(0.0,4.3+1.5*lift,abs(dx));
	float plume = 1.0-smoothstep(0.18,1.35,abs(dx));
	float flick = 1.0-smoothstep(0.2,1.2,abs(p.x+3.2+1.6*sin(tip*11.0+lift*3.0+seed)));
	float haze = (plume*0.74 + cloud*0.35) * (1.0-smoothstep(1.3,7.0,abs(p.y-altitude+4.5)));
	haze += flick*0.57*(1.0-smoothstep(0.0,4.0,abs(p.y-altitude*0.73+2.0)));
	haze *= release*(1.0-smoothstep(0.51,0.96,t))*smoothstep(-1.0,2.0,p.y);
	vec3 c = mix(lime.rgb,shine.rgb,0.33+0.6*lift);
	float size = 4.2*smoothstep(0.0,0.24,t);
	float pop = max(0.0,t-0.29)*4.3;
	vec2 q = p-vec2(0.0,size*0.56);
	float d = length(q);
	if (t < 0.48 && p.y < 0.0) {
		float ring = length(vec2(p.x,p.y*2.0)) - size*(1.2+pop*1.7);
		if (abs(ring)<0.81) { return vec4(lime.rgb,timing.z*0.66*(1.0-smoothstep(0.3,0.48,t))); }
	}
	if (d < size && t < 0.32) {
		c = mix(ink.rgb,body.rgb,step(d,size-0.74));
		c = mix(c,lime.rgb,step(d+q.x*0.27-q.y*0.42,size*0.54));
		if (length(q-vec2(-0.3,0.38)*size)<1.34) { c = shine.rgb*1.5; }
		return vec4(c,timing.z*0.94);
	}
	float spread = 2.5 + 8.0*pop;
	if (pop > 0.0 && pop < 1.0) {
		vec2 drop = vec2(abs(p.x)-spread, p.y-2.0-21.0*pop*(1.0-pop));
		if (dot(drop,drop)<2.8*(1.0-pop)) { return vec4(lime.rgb,timing.z); }
	}
	return vec4(c,timing.z*haze);
}

// The flying bead gives up its sprite to a small, ground-aligned splash.
vec4 acid_landing(vec2 uv) {
	vec2 p = floor((uv-0.5)*20.0)+0.5;
	float d = length(p);
	float t = timing.x;
	float r = 2.0+7.0*t*(2.0-t);
	float crest = 1.0-smoothstep(0.35,1.7,abs(d-r));
	float glint = smoothstep(-0.3,0.4,sin(0.6*p.x+0.45*p.y+timing.w));
	vec3 c = mix(body.rgb,shine.rgb,glint*0.89);
	float fade = 1.0-smoothstep(0.14,1.0,t);
	return vec4(c, timing.z*fade*max(crest,0.72*step(d,r)*(1.0-smoothstep(0.0,0.4,t))));
}

vec4 distillery_acid(vec2 uv) {
	int part = int(shape.w);
	if (part == JET) { return acid_jet(uv); }
	if (part == LANDING) { return acid_landing(uv); }
	if (part == VENT) { return acid_vent(uv); }
	if (part == DROP) { return acid_drop(uv); }
	return acid_film(uv);
}
