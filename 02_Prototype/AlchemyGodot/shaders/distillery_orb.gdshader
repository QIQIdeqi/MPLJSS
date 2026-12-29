shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix;
#include "res://shaders/distillery_orb.gdshaderinc"

void fragment() {
	vec4 color = ether(UV);
	if(color.a<=0.) discard;
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
