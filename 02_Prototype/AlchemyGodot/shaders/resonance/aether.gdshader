shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/resonance/field.gdshaderinc"

// Spiral flow in Cartesian coordinates avoids a polar UV seam. As the
// arms retract their winding accelerates into a small pearl of light.
void fragment(){
	float t = max(beat,0.0);
	float rise = smoothstep(-1.0,0.0,beat);
	float open = 1.0 - pow(1.0-sat(t*4.7),3.0);
	float close = smoothstep(0.16,0.78,t);
	vec2 p = turn(0.19)*plane(UV);
	p.y *= 1.29;
	float r = length(p);
	float radius = (0.26*rise+1.4*extent()*open)*(1.0-close);
	float wave = 1.0-smoothstep(0.78*radius,0.015+radius,r);
	float veil = (0.41*rise+0.21*wave)*(1.0-smoothstep(0.25,0.80,t));
	float spin = 0.41*beat+0.64*rise+1.51*t+1.53*close;
	float ribbon = 2.42*log(r+0.14)+spin;
	vec2 q = turn(ribbon)*p;
	vec2 d = q/max(0.012,r);
	float flow = plume(3.7*d+4.9*q+1.3);
	float silk = mist(14.0*d+q*5.2+3.67);
	vec2 curl = turn(0.67*flow+0.16*silk)*d;
	float petal = 0.5+0.5*(curl.x*(4.0*curl.x*curl.x-3.0));
	float band = sat(0.85*petal + 0.71*flow - 0.51+0.25*silk);
	float veins = mist(d*47.0+12.0*q);
	float ink = steps(band+0.18*veins,8.0);
	float edge = smoothstep(0.68,1.0,band)*smoothstep(0.48,0.77,veins+0.11*silk);
	float open_center = smoothstep(0.025,0.24,r);
	float disk = wave*open_center*(1.0-close*0.43);
	float cloud = plume(q*9.0+vec2(3.0*t,0)) * mist(d*11.0+q*6.0);
	float cluster = smoothstep(0.22,0.6,cloud)*disk;
	vec3 paint_color = mix(vec3(0.058,0.018,0.14),vec3(0.35,0.14,0.79),ink);
	paint_color = mix(paint_color,vec3(0.91,0.49,0.97),smoothstep(0.69,1.0,ink));
	float ambient = (0.54+0.46*open)*rise*(1.0-close);
	float stars = fleck(turn(0.3*spin-r*0.9)*p*(12.0+22.0*close),1.6*t);
	float flash = exp(-13.0*t)*smoothstep(-0.08,0.0,beat);
	float pearl = bell((t-0.68)*14.0)*open;
	float heart = bell(r/(0.015+0.025*pearl+0.065*flash))*rise;
	float beam = bell(p.y*132.0)*bell(p.x*2.6)*(flash+pearl);
	vec3 light = vec3(0.67,0.31,1.0)*(0.047*wave+0.12*flash+0.29*cluster+0.12*ambient*flow);
	light += vec3(0.90,0.82,1.0)*(edge*disk*0.76+stars*ambient*1.34+0.32*beam+heart*(0.12+0.39*flash+0.39*pearl));
	light += vec3(0.50,0.68,1.0)*fleck(p*39.0*(1.0+t),2.0*t)*disk*band;
	light += potency*vec3(1.0,0.67,0.90)*(0.58*edge*disk + 0.46*beam*pearl + 0.27*band*cluster);
	COLOR = paint(mix(vec3(0.07,0.018,0.155),paint_color,disk),mix(veil*(0.47+0.53*open_center),0.50,disk*band),light);
}
