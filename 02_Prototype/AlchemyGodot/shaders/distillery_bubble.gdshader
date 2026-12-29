shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix;
#include "res://shaders/distillery_bubble.gdshaderinc"

void fragment() {
	vec4 wet = water_film(UV);
	ALBEDO = wet.rgb;
	ALPHA = wet.a;
}
