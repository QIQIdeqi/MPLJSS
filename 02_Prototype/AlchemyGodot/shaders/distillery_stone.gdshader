shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix;
#include "res://shaders/distillery_stone.gdshaderinc"

void fragment() {
	vec4 stone = distillery_stone(UV);
	if (stone.a <= 0.0) { discard; }
	ALBEDO = stone.rgb;
	ALPHA = stone.a;
}
