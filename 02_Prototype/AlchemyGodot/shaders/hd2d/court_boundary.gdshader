shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

global uniform vec4 hd2d_sun;
uniform float perimeter = 1.0;

void fragment() {
	// y=0 is the exact movement limit. Inlay and scallops extend outward.
	float x = UV.x * perimeter;
	float y = UV.y;
	float t = hd2d_sun.w;
	float distance_to_pin = abs(fract(x*1.55+.5)-.5)*.28;
	float facet = distance_to_pin + abs(y-.024);
	float seam = 1.-smoothstep(.006,.015,abs(y));
	float gilt = 1.-smoothstep(.003,.011,abs(y-.047));
	float join = 1.-smoothstep(.035,.048,facet);
	float fire = pow(max(sin(UV.x*TAU*3.0-t*1.48),0.),16.);
	vec3 brass = vec3(.71,.38,.12);
	vec3 lead = vec3(.064,.022,.018);
	vec3 ruby = mix(vec3(.66,.139,.086),vec3(1.28,.50,.18),fire);
	ALBEDO = mix(mix(lead,brass,max(gilt,join)),ruby,max(step(facet,.023),seam));
	ALPHA = (.64+.18*fire)*max(max(join,gilt), 1.-smoothstep(.013,.034,abs(y)));
}
