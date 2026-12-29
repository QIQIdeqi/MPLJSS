// A wet, mobile rim and two broken reflections wrap a single rounded film.
// Quantize in scene pixels so the accents match the native water sheet.
uniform vec4 film; // half extents, elapsed seconds, opacity
uniform bool veil;

vec4 water_film(vec2 uv) {
	vec2 size = max(vec2(2.0),film.xy);
	vec2 p = (floor((uv*2.0-1.0)*size*.72)+.5)/(.72*size);
	float t = film.z;
	float shiver = sin(p.x*7.0+t*5.0)*.028 + sin(p.x*12.0-t*3.5)*.017;
	float dx = p.x;
	float height = sqrt(max(0.0,1.0-dx*dx));
	if (veil) {
		p.y += (.12 + .20*cos(dx*3.2) + shiver*2.8)*height;
		p.y *= 1.33;
	} else {
		p.y += shiver*height;
	}
	float r = length(p);
	float rim = max(0.022,1.45/size.y);
	if (r>1.0) return vec4(0.);
	float light = clamp(.54-.40*p.y-.33*p.x,0.,1.);
	vec3 color = mix(vec3(.012,.23,.48),vec3(.055,.82,.95),light);
	float alpha = .18+.26*r+.13*sin(3.0*p.x + 3.0*p.y-t)*sin(4.0*p.y+t);
	float base = p.y + .14*sin(p.x*4.0+t*3.) + .12;
	if (base>.24) { color = vec3(.022,.34,.64); alpha = .57; }
	if (base>.46) { color = vec3(.02,.68,.87); alpha = .74; }
	if (r>1.-rim*2.) { color = vec3(.02,.55,.80); alpha = .84; }
	if (r>1.-rim) { color = vec3(.66,1.,1.); alpha = .97; }
	if (!veil && r<1.-rim*2.) {
		float crest = length((p+vec2(.17,.36))*vec2(1.44,2.62));
		if (crest < 1. && p.y<-.32) {
			color = mix(color,vec3(.50,.99,1.),.37);
			alpha += .09;
		}
		if (p.y>.12 && r>.61) color *= .73;
	}
	float arc = p.x+.09*sin(t*3.);
	if ((p.y<0.0 && r>.67 && r<.80 && ((arc>-.68 && arc<-.23) || (arc>-.16 && arc<-.08))) ||
		(p.y>0. && r>.76 && r<.84 && arc>.20 && arc<.66)) {
		color=vec3(.86,1.,1.); alpha=.95;
	}
	return vec4(color,alpha*film.w);
}
