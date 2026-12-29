shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix;
#include "res://shaders/distillery_acid.gdshaderinc"

void fragment() {
	vec4 wet = distillery_acid(UV);
	if (wet.a <= 0.0) { discard; }
	ALBEDO = wet.rgb;
	ALPHA = wet.a;
}
