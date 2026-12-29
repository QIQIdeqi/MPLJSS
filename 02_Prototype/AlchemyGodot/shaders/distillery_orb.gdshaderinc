// Billboards for the core, moons, droplet and meteors. A shared coarse grid
// keeps the silhouettes crisp in both the canvas and world renderers.
uniform vec4 ink; // form, phase, opacity, pixel width
uniform vec4 plum : source_color = vec4(.19,.09,.36,1.);
uniform vec4 violet : source_color = vec4(.56,.36,.98,1.);
uniform vec4 pink : source_color = vec4(1.,.63,.93,1.);
uniform vec4 frost : source_color = vec4(.56,.94,1.,1.);
uniform vec4 gold : source_color = vec4(1.,.87,.56,1.);

vec4 ether(vec2 uv) {
	float grid = clamp(floor(ink.w*.68),12.,110.);
	vec2 p = 2.*((floor(uv*grid)+.5)/grid)-1.;
	float t = ink.y;
	float d = length(p);
	float a = atan(p.y,p.x+.00001);
	vec3 c = violet.rgb;
	float opacity = 1.;
	int shape = int(ink.x+.5);
	if (shape==1 || shape==2 || shape==3) {
		// The hole and the gap between fragments are genuinely transparent.
		float rim = d-.72;
		float edge = abs(rim)-.124;
		if (shape==2) edge=max(d-.85,.71-length(p+vec2(.39,0.)));
		if (shape==3) edge=max(edge,abs(a)-.32);
		opacity = edge<0. ? 1. : .50*(1.-smoothstep(.0,.15,edge));
		c = rim<0. ? violet.rgb : pink.rgb;
		if (shape==2) c=p.y>0. ? pink.rgb : frost.rgb;
		if (edge>.0) c=plum.rgb;
		if (edge<-.054) c = p.y>.0 ? gold.rgb : frost.rgb;
		if (edge<-.10 || (edge<0. && abs(cos(3.*a+5.*t))>.95)) c=vec3(1.42);
	} else if (shape==4) {
		// The narrow tip points in the direction of flight.
		float x = p.x+.31;
		float span = x<0. ? sqrt(max(.0,1.-x*x*3.65)) : 1.-x*.814;
		float edge = abs(p.y)-.82*span;
		if (x<-.53 || x>1.22) edge=1.;
		opacity=edge>0. ? .54*(1.-smoothstep(0.,.10,edge)) : 1.;
		if (edge>-.10) c=plum.rgb;
		else if (edge>-.22) c=frost.rgb;
		else if (p.y>.0) c=pink.rgb;
		if ((edge<-.13 && abs(p.y+.09)<.093) || length(vec2(x*1.43,p.y)+vec2(.19,.14))<.33) c=vec3(1.52);
	} else if (shape==7) {
		float f = uv.x;
		float mid = .30*sin(7.*f-18.*t)*(1.-f);
		float edge = abs(p.y-mid);
		opacity = f*.89*(1.-smoothstep(.05,.18+.79*f,edge));
		if (edge<.36*f) c=pink.rgb;
		if (edge<.14*f) c=frost.rgb;
		if (abs(edge-.57*f)<.07 && sin(t*31.+p.x*5.)>-.1) {
			c=pink.rgb;
			opacity=.79;
		}
	} else if (shape==5) {
		vec2 v = sqrt(abs(p));
		float edge = v.x+v.y;
		opacity=edge<1. ? 1. : .73*(1.-smoothstep(.97,1.44,edge));
		c = edge<.72 ? vec3(1.37) : (edge<1. ? gold.rgb : pink.rgb);
	} else {
		opacity = d<.72 ? 1. : .59*(1.-smoothstep(.72,.99,d));
		if (d>.72) c=plum.rgb;
		else if (d>.62) c=p.y>.0 ? pink.rgb : frost.rgb;
		else if (d>.52) c=plum.rgb;
		else if (d>.37) c=violet.rgb;
		else c=pink.rgb;
		float ray = abs(p.x)+abs(p.y)+abs(p.x*p.y)*5.;
		if (ray<.43 || length(p+vec2(.25,.32))<.13) c=vec3(1.46);
		if (shape==6 && d<.6) c=d<.4 ? vec3(1.42) : gold.rgb;
	}
	return vec4(c,opacity*ink.z);
}
