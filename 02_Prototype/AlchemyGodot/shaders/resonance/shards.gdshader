shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/resonance/field.gdshaderinc"

uniform vec2 viewport_size;
varying vec2 ray;
varying vec3 face;

// One radial fracture mesh. A facet separates at its own distance, flips
// about its centroid and falls. No texture swap at the moment of impact.
void vertex() {
	vec2 axis = COLOR.rg*4.0-2.0;
	float k = COLOR.b;
	float spread = extent();
	float dist = length(axis);
	float age = max(0.0,beat - 0.07*dist-0.04*k);
	float flip = age * (3.0+9.0*k);
	vec2 delta = VERTEX-axis;
	vec2 path = axis + axis/max(0.035,dist)*age*(0.41+1.04*k);
	path.y += age*(1.88*age-0.28-0.51*k);
	vec2 local = turn(k*4.5)*delta;
	local.x *= cos(flip);
	local = turn(-k*4.5+age*(k-0.5)*6.0)*local*(1.0 - smoothstep(0.04,0.62,age));
	ray = VERTEX;
	face = vec3(k,cos(flip),age);
	VERTEX = (pivot + (path+local)*spread / vec2(aspect,1.0))*viewport_size;
}
void fragment() {
	float k = face.x;
	float d = length(ray);
	float arrival = smoothstep(-0.178,0.0,beat - d*0.54+0.53 + k*0.04);
	float fade = (1.0-smoothstep(0.15,0.59,face.z))*arrival;
	float edge = min(min(UV.x,UV.y),1.0-UV.x-UV.y);
	float relief = mix(1.0,0.21,(1.0-smoothstep(0.0,0.14,face.z)) * step(UV.x,edge));
	float rim = 1.0-smoothstep(0.002,0.019,edge);
	float bevel = 1.0-smoothstep(0.008,0.079,edge);
	float fire = bell((beat-0.1*d)*13.0);
	float light = smoothstep(0.15,0.84,abs(sin(7.1*k+4.0*face.z+ray.x*2.0)));
	float facet = step(UV.y*1.45,UV.x)*0.24;
	float flash = 1.0-smoothstep(0.0,0.33,abs(face.y));
	vec3 ice = mix(vec3(0.07,0.23,0.54),vec3(0.46,0.88,1.0),sat(0.81*light+facet));
	float opacity = 0.068+0.17*k+0.20*fire+0.26*smoothstep(0.01,0.16,face.z);
	float shape = smoothstep(0.025,0.41,d)+0.10;
	vec3 glint = vec3(0.62,0.89,1.0)*(relief*(0.32*bevel+rim)+flash*0.55)*(0.16+light*0.26+fire*0.78);
	// Strong doses catch a second colour along the bevel as the shard turns.
	glint += potency*vec3(0.97,0.74,0.38)*rim*light*smoothstep(0.02,0.17,face.z)*0.68;
	COLOR = vec4(ice*opacity+glint*emission,opacity)*fade*min(1.0,shape)*mix(0.62,1.0,emission);
}
