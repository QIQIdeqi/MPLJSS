shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/resonance/field.gdshaderinc"

// The barrel folds over a travelling wall of water. Curl the *material*
// coordinates so froth, spray and dark channels bend around a single lip.
void fragment() {
	vec2 p = plane(UV);
	float t = max(0.0,beat);
	float charge = beat+1.0;
	float h = min(1.0, charge);
	float rise = smoothstep(-1.0, 0.0, beat);
	float surge = 1.0-pow(1.0-min(t*1.55,1.0), 3.0);
	float ahead = (1.0-pivot.x)*aspect+0.74;
	float travel = mix(-pivot.x*aspect-0.45, -0.09, h*h) + ahead*surge;
	float size = (0.54+0.46*rise-0.63*smoothstep(0.08,0.53,t))*(1.0+potency*0.21*rise);
	vec2 st = turn(0.35)*p;
	vec2 q = (st-vec2(travel,-0.065+0.15*t))/size;
	float r = length(q);
	float fold = (2.32+1.67*h+1.39*surge)*exp(-3.8*r);
	vec2 surf = turn(-fold)*q;
	float impact = exp(-12.0*t)*smoothstep(-0.06,0.0,beat);
	float wet = rise*(1.0-smoothstep(0.15,0.76,t));
	float x = surf.x+0.061*sin(11.0*surf.y+0.33)+0.045*cos(6.7*surf.y-0.6)+0.104 - 0.88*min(surf.y*surf.y,0.52);
	float drift = 0.38*h+0.29*surge;
	float billow = plume(surf*7.3 + vec2(drift, 1.3*drift));
	float small = mist(surf*vec2(33.0, 56.0)+vec2(3.7,0.0)*charge);
	float surf_x = x+(billow-0.5)*0.23+(small-0.5)*0.063;
	float front = 1.0 - smoothstep(0.05,0.056,surf_x);
	float shelf = 1.0 - smoothstep(0.045,0.24,abs(surf_x));
	float crown = 1.0-smoothstep(0.007,0.026,abs(surf_x-0.04));
	// Stretched ripples flatten in the wake. Drop the level until the
	// last slivers of white water are carried through the right edge.
	vec2 stream = vec2(surf.x*4.4+drift*1.7,surf.y*27.0+billow*2.3);
	float lace = plume(stream);
	float depth = sat(-surf_x*1.25);
	float wake = max(0.0,1.0-depth*0.95);
	float ribbon = smoothstep(0.55,0.69,lace);
	float white = sat(crown+smoothstep(0.52,0.68,billow+small*0.18)*shelf+0.58*ribbon*wake);
	float tone = steps(sat(0.18+lace*0.49+0.30*shelf-0.26*depth-0.12*billow),7.0);
	vec3 blue = mix(vec3(0.017,0.15,0.26),vec3(0.035,0.75,0.77),tone);
	blue = mix(blue,vec3(0.48,0.97,0.89),steps(white,4.0));
	blue = mix(blue,vec3(0.95,1.0,0.99),smoothstep(0.68,0.98,white));
	float foam = front*(0.21+0.63*wake+0.09*white);
	float finish = 1.0-smoothstep(0.13,0.69,t);
	float spray = smoothstep(0.63,0.77,plume(q*vec2(33,42)+vec2(3.0,-2.9)*charge))
	             *smoothstep(0.0,0.07,surf_x)*(1.0-smoothstep(0.11,0.34,surf_x));
	float bubbles = fleck(p*vec2(10.0,13.0)+vec2(-8.2*t,5.6*t),t*1.2);
	vec3 glow = vec3(0.25,0.96,0.91)*((0.12*shelf+0.14*crown+spray)*finish+
			0.34*impact*bell(4.2*length(p))+0.77*wet*bubbles);
	float trails = smoothstep(0.59,0.82,plume(vec2((st.x-t*1.6)*4.5,st.y*61.0)));
	glow += vec3(0.27,0.92,0.81)*trails*(0.16+0.33*surge)*wet;
	glow += potency*vec3(0.71,0.98,1.0)*(0.36*crown+0.28*shelf*ribbon+0.49*spray)*finish;
	COLOR = paint(mix(vec3(0.01,0.095,0.19),blue,front),max(0.20*wet,foam*finish)*(0.47+0.53*smoothstep(0.02,0.22,length(p))),glow);
}
