// Shared by the field and the flat test view. Projected planes keep their
// own pixel grid so the facets do not crawl with the world's camera.
uniform vec4 paint; // progress, opacity, plane length, plane height
uniform int shape;
uniform vec4 ink : source_color = vec4(.09,.075,.23,1.);
uniform vec4 night : source_color = vec4(.24,.23,.54,1.);
uniform vec4 iris : source_color = vec4(.48,.48,.91,1.);
uniform vec4 blue : source_color = vec4(.34,.7,1.,1.);
uniform vec4 sky : source_color = vec4(.64,.92,1.,1.);
uniform vec4 pink : source_color = vec4(.98,.62,.82,1.);
uniform vec4 sun : source_color = vec4(1.,.84,.51,1.);

// The cutting edge runs almost the whole length. Keep a single pixel at
// the tip even on the smaller secondary spines.
vec4 needle(vec2 uv) {
	float v = uv.y;
	float x = uv.x*2.-1.;
	float half_px = 1.42 / max(10.,paint.z);
	float width = min(.94, .97*v+.18*max(0.,v-.62)+half_px);
	float border = width - abs(x);
	float foot = .986-.105*abs(x+.10);
	if(border < 0. || v > foot) return vec4(0.);
	float facet = x+.22*v;
	vec3 c = facet<0. ? blue.rgb : night.rgb;
	if(x>.46*v) c = iris.rgb;
	if(v<.38+.57*x) c = facet<0. ? vec3(1.22) : sky.rgb;
	if(v>.70+.21*x) c = facet<0. ? iris.rgb : ink.rgb;
	if(abs(facet)<half_px && v<.82) c = sky.rgb;
	if(border<2.5*half_px) c = x<0. ? sky.rgb : pink.rgb;
	if(border<half_px || v>foot-.035) c = ink.rgb;
	if(v<.14 || abs(v+.38*x-.94+paint.x*1.58)<.038) c = vec3(1.32);
	return vec4(c,1.);
}

// A pointed geode. Offset spine, translucent bevels and dark broken foot.
vec4 spire(vec2 uv) {
	float t = paint.x;
	float v = uv.y;
	float x = 2.0*uv.x-1.0;
	float ridge = .08-.29*v;
	float breadth = min(.90,min(2.7*v,1.4-.61*v));
	float edge = min(x+breadth,breadth*.92-x);
	float root = .98-abs(x-.07)*.13;
	if(edge<0.0 || v>root) return vec4(0.);
	float cap = .51 - abs(x-ridge)*.23;
	vec3 c = x<ridge ? blue.rgb : night.rgb;
	if(x<-.56+.12*v) c = iris.rgb;
	if(x>.44+.28*v) c = iris.rgb;
	if(v<cap) c = x<ridge ? vec3(1.0) : sky.rgb;
	else if(v<cap+.053) c = x<ridge ? sky.rgb : iris.rgb;
	if(v>.71+.15*x && x<ridge) c = iris.rgb;
	if(v>.81-.28*abs(x-ridge)) c *= .40;
	if(abs(x-ridge)<.047 && v<.83) c = sky.rgb;
	if(abs(v+.22*x-.93+1.85*t)<.055 && v<.77) c = vec3(1.);
	if(edge<.125) c = (x<0.0 || v<.5) ? sky.rgb : pink.rgb;
	if(edge<.054 || v>root-.045) c = ink.rgb;
	if(v<.16 || (v<.56 && t<.11)) c = vec3(1.22);
	return vec4(c,1.);
}

// Moving refraction through three faces; only the thin seam is white.
vec4 glass_ray(vec2 uv) {
	float t = paint.x;
	float x = uv.x;
	float y = uv.y*2.-1.;
	float band = abs(y);
	float taper = min(1.,min(.4+x*13.,(1.-x)*20.));
	float glint = abs(x-.036*y-(t*1.7-.16));
	float shard = fract(x*paint.z/81.+y*.21-t*.45);
	float rim = .52*taper;
	float dist = abs(band-rim);
	vec3 c = y<0. ? blue.rgb : iris.rgb;
	float a = .52;
	if(shard<.40) c = mix(c,sky.rgb,.5);
	if(shard<.08 || glint<.035) { c = sky.rgb; a = .94; }
	if(band<.105*taper) { c = vec3(1.32); a = .95; }
	if(band>rim) { c = iris.rgb; a = .36*(1.-smoothstep(.48,.92,band)); }
	if(dist<.072 && taper>.16) { c = y<0. ? sky.rgb : pink.rgb; a = .96; }
	if(y<0. && dist<.035) c = vec3(1.30);
	if(abs(dist-.18)<.036 && shard<.44 && band>rim) { c = y<0. ? sun.rgb : blue.rgb; a = .83; }
	if(glint<.013 && band<.77) { c = vec3(1.42); a = 1.; }
	return vec4(c,a);
}

vec4 shock(vec2 uv) {
	vec2 p = uv*2.-1.;
	float d = length(p);
	float theta = atan(p.y,p.x+.0001);
	float warp = sin(theta*9.+.3)*.016+cos(theta*16.)*.018;
	float arc = shape==3 ? .808 : .826+warp;
	float edge = abs(d-arc);
	vec3 c = iris.rgb;
	float a = .38*(1.-smoothstep(.03,.23,edge));
	if(edge<.072) { c = d<arc ? blue.rgb : iris.rgb; a=.85; }
	if(edge<.032) { c = vec3(1.25); a=1.; }
	if(abs(d-arc+.15)<.019 && cos(theta*5.-paint.x*8.)>-.25) { c = sky.rgb; a=.94; }
	if(abs(d-arc-.097)<.019 && sin(theta*7.+paint.x*5.)>.13) { c = pink.rgb; a=.95; }
	if(shape==3){
		float slit = abs(sin(theta*5.+paint.x*.85));
		if(abs(d-arc)*4.0+slit<.52) { c = sun.rgb; a=1.; }
		if(abs(d-arc)*4.0+slit<.29) c = vec3(1.32);
	}
	return vec4(c,a);
}

// A fissure follows the shot axis. Switch to two separating fronts for the echo.
vec4 fault(vec2 uv) {
	float x = uv.x*paint.z;
	float y = (uv.y-.5)*paint.w;
	float z = sin(x*.114)*2.4+sin(x*.25)*1.6+sin(x*.49);
	float side = abs(y-z);
	if(shape==5){
		// Round both ends of the same moving front, including on very short paths.
		float cap = max(abs(x-.5*paint.z)-.5*(paint.z-paint.w),0.);
		float rim = length(vec2(cap,side))-max(0.,paint.x)*paint.w*.435;
		if(abs(rim)<1.7) return vec4(vec3(1.3),1.);
		if(abs(rim)<5.) return vec4(rim<0.0 ? blue.rgb : iris.rgb,.95);
		if(rim<0.) return vec4(sky.rgb, .37*(1.-smoothstep(0.,19.,abs(rim))));
		return vec4(0.);
	}
	float vein = abs(mod(x+y*1.1,37.)-17.);
	if(side<1.5 || (vein<1.2 && side<10.0)) return vec4(sky.rgb,1.);
	if(side<4.5 || (vein<3.0 && side<11.0)) return vec4(ink.rgb,.92);
	return vec4(iris.rgb,.46*(1.-smoothstep(0.,17.,side)));
}

vec4 crystal(vec2 uv) {
	vec2 pixels = max(floor(paint.zw/1.35),vec2(10.));
	vec2 p = (floor(uv*pixels)+.5)/pixels;
	vec4 col;
	if(shape==0) col=spire(p);
	else if(shape==1) col=glass_ray(p);
	else if(shape<4) col=shock(p);
	else if(shape==6) col=needle(p);
	else col=fault(p);
	col.a *= paint.y;
	return col;
}
