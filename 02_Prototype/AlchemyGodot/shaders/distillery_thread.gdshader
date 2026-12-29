shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix;
#include "res://shaders/distillery_thread.gdshaderinc"
void fragment() {
	vec4 c = silk(UV);
	if(c.a<=0.0) discard;
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
