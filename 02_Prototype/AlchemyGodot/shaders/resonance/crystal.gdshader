shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/resonance/field.gdshaderinc"

// Cold light refracts outwards ahead of the breaking facets.
void fragment() {
	vec2 p = plane(UV);
	float r = length(p);
	vec2 dir = p / max(r,0.005);
	float t = max(0.0,beat);
	float build = smoothstep(-1.0,0.0,beat);
	float advance = (0.08*build + (1.0-pow(1.0-sat(t*3.0),3.0))*1.16)*extent();
	float front = bell((r-advance)*7.0)*smoothstep(-0.06,0.0,beat);
	float flash = exp(-13.0*t)*smoothstep(-0.07,0.0,beat);
	float fade = build*(1.0-smoothstep(0.14,0.68,t));
	float rays = sq(mist(dir*44.0))*mist(dir*6.0);
	float streak = (0.14+front*1.24)*rays*fade*smoothstep(0.01,0.19,r);
	float scatter = fleck(vec2(p.x,p.y-0.67*t*t)/(0.74+t)*13.25,2.4*t);
	float core = bell(r*9.0)*(0.41*flash+0.09*fade);
	vec3 light = vec3(0.38,0.78,1.0)*((0.24*front+0.032)*fade+streak+0.12*flash);
	light += vec3(0.89,0.97,1.0)*(scatter*fade*0.69+core);
	light += potency*vec3(0.78,0.90,1.0)*fade*(0.76*streak + 0.39*scatter);
	COLOR = paint(vec3(0.04,0.09,0.24),0.4*fade,light);
}
