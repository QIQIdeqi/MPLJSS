shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/resonance/field.gdshaderinc"

// A compression front turns inside out. The luminous edge, fire, then sparse
// rising cinders travel at different speeds along the same turbulent flow.
void fragment() {
	vec2 p = plane(UV);
	float t = max(0.0, beat);
	float charge = smoothstep(-1.0,0.0,beat);
	float r = length(p);
	vec2 d = p / max(r,0.0001);
	float horizon = extent();
	float flight = 1.0 - pow(1.0 - min(t*2.0,1.0), 3.0);
	float edge = 0.012+flight*(horizon*1.14);
	float heat = 1.0 - smoothstep(0.23,0.65,t);
	float warble = plume(d*5.0+p*3.0+vec2(1.2, 4.0*t));
	vec2 stream = d*(r-0.66*edge) + d*0.08*warble;
	float cloud = plume(stream*8.0 + d*3.0 + vec2(7.0, 4.5*t));
	float n = 0.43*cloud + 0.45*warble + 0.12*mist(stream*27.0+d*11.0);
	float depth = edge*(0.61+0.78*n)-r;
	float burn = sat(3.1*(n-0.29)+0.20-abs(depth-0.075)/max(0.01,edge*0.5));
	float front = smoothstep(-0.015,0.018,depth)*heat*smoothstep(0.0,0.055,edge);
	float flames = steps(burn,7.0);
	vec3 hot = mix(vec3(0.52,0.052,0.026), vec3(1.0,0.29,0.035), smoothstep(0.0,0.38,flames));
	hot = mix(hot, vec3(1.0,0.65,0.105), smoothstep(0.39,0.75,flames));
	hot = mix(hot, vec3(1.0,0.97,0.67), smoothstep(0.79,1.0,flames));
	float ember = front*smoothstep(0.025,0.24,burn)*smoothstep(0.0,0.11,r);
	float veil = (0.19+0.29*smoothstep(0.16,0.9,r))*charge*(1.0-smoothstep(0.04,0.45,t));
	float rays = pow(mist(d*68.0 + vec2(-4,3)), 6.0);
	float rush = max(0.0,-beat);
	float inhale = r+0.055-1.1*sq(rush);
	float flash = bell((r-0.66*edge)*5.0) * exp(-9.5*t);
	float spike = rays*(0.22*charge+1.35*bell(inhale*12.0)+0.75*flight)*smoothstep(0.04,0.18,r)*(1.0-smoothstep(0.01,0.24,t));
	float shock = bell(depth*46.0)*smoothstep(0.02,0.1,edge)*heat;
	float core = (0.20*charge+0.36*smoothstep(-0.10,0.0,beat))*flash*charge*smoothstep(0.0,0.05,r);
	float live = smoothstep(0.01,0.15,t)*(1.0-smoothstep(0.24,0.84,t))*smoothstep(0.0,0.23,r);
	vec2 ash = (p + vec2(0.045*sin(6.0*p.y+3.0*t),0.54*t))/(0.84+0.87*t);
	float cinders = fleck(ash*vec2(19.0,13.0),1.75*t)*live;
	float coals = smoothstep(0.85,0.99,mist(ash*vec2(91.0,62.0)))*live;
	vec3 glow = vec3(1.0,0.32,0.06)*(core+0.16*charge*heat*bell(depth*8.0)+spike+coals*0.84);
	glow += vec3(1.0,0.79,0.36)*(shock*0.43+cinders+sq(core)*0.89);
	// White heat travels with the existing leading edge, without a second flash.
	glow += potency*vec3(1.0,0.82,0.54)*(0.62*shock + 0.53*coals + 0.24*ember*burn);
	vec3 ink = mix(vec3(0.15,0.024,0.036),hot,sat(ember*2.0));
	COLOR = paint(ink, mix(veil,0.84,ember),glow);
}
